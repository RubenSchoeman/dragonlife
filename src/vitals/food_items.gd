class_name FoodItems
extends Node3D
## The food items (and corpses) in a world: records by id, and (where there
## is a screen) a flat-shaded shape for each that shrinks as it is eaten and
## follows the dragon carrying it. The server decides what exists; a client
## holds copies of the items near it. See docs/design/fauna.md.

## id -> FoodItem
var items := {}
## Net id -> Dragon, to place carried items at the carrier's mouth (set by
## the Session); returns null for unknown ids.
var find_dragon: Callable
var _meshes := {}
## id -> middle of the item's drawn shape in its own frame at scale 1 (the
## point held between the jaws when carried).
var _middles := {}
var _materials := {}
## id -> look drawn (FoodItem.shown)
var _looks := {}
## id of a dead dragon -> its parts as drawn (hash of FoodItem.parts)
var _parts_drawn := {}
static var _corpse_tints := {}


func _ready() -> void:
	# After the dragons are posed, so a carried item follows this frame's jaw.
	process_priority = 10


## Adds an item, or replaces the record with the same id.
func put(item: FoodItem) -> void:
	var had: Node3D = _meshes.get(item.id)
	items[item.id] = item
	if not World.has_visuals():
		return
	if had == null:
		var fdef := FaunaDef.find(item.fauna) if item.fauna != &"" else null
		var node: Node3D
		if item.dragon_type != &"":
			node = DragonModel.new(DragonDef.load_by_id(item.dragon_type))
			(node as DragonModel).animator.pose_dead_now()
		elif item.is_part():
			var part_mesh := MeshInstance3D.new()
			part_mesh.mesh = PartMesh.build(PartDef.load_by_id(item.part), DragonDef.load_by_id(item.part_of))
			node = part_mesh
		elif item.is_thing():
			var thing_mesh := MeshInstance3D.new()
			thing_mesh.mesh = ThingMesh.build(ThingDef.load_by_id(item.thing))
			node = thing_mesh
		elif fdef != null:
			node = corpse_node(fdef)
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = _lump_mesh(item.def)
			node = mi
		node.name = "Food%d" % item.id
		node.rotation.y = item.facing()
		add_child(node)
		if node is DragonModel:
			# Posed once: a dead dragon does not move.
			(node as DragonModel).apply_pose()
			node.set_process(false)
		_meshes[item.id] = node
	_place(item)


func add(item: FoodItem) -> void:
	put(item)


func remove(id: int) -> void:
	items.erase(id)
	_looks.erase(id)
	_parts_drawn.erase(id)
	_middles.erase(id)
	var mi: Node = _meshes.get(id)
	if mi != null:
		mi.queue_free()
		_meshes.erase(id)


func clear() -> void:
	for id: int in items.keys():
		remove(id)


## The item nearest `point` within `reach` that nobody carries, or null.
## `kind`: ANY, FOOD (what can be eaten: no dragon parts or things) or
## PARTS (loose dragon parts and plain things: what is not food).
enum { ANY, FOOD, PARTS }


func nearest(point: Vector3, reach: float, kind: int = ANY) -> FoodItem:
	var best: FoodItem = null
	var best_d := reach
	for item: FoodItem in items.values():
		if item.carried_by != 0 or (kind == FOOD and not item.is_food()) or (kind == PARTS and item.is_food()):
			continue
		var d := item.position.distance_to(point) - item.reach_extra()
		if d <= best_d:
			best = item
			best_d = d
	return best


## The item the dragon with this net id carries, or null.
func carried_by(net_id: int) -> FoodItem:
	for item: FoodItem in items.values():
		if item.carried_by == net_id:
			return item
	return null


func _process(_delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(_delta)
	PerfStats.since(&"items", t)


func _do_process(_delta: float) -> void:
	for item: FoodItem in items.values():
		_place(item)


func _place(item: FoodItem) -> void:
	var mi: Node3D = _meshes.get(item.id)
	if mi == null:
		return
	var size := Basis.from_scale(Vector3.ONE * draw_scale(item))
	var d: Dragon = null
	if item.carried_by != 0 and find_dragon.is_valid():
		d = find_dragon.call(item.carried_by)
	if d != null:
		# Held across the jaws by its middle; turns with the head.
		var held := d.carry_transform()
		var b := held.basis.orthonormalized() * Basis(Vector3.UP, PI * 0.5) * size
		mi.global_transform = Transform3D(b, held.origin - b * _middle_of(item.id, mi))
	else:
		mi.global_transform = Transform3D(Basis(Vector3.UP, item.facing()) * size, item.drawn_position(Time.get_ticks_msec()))
	if item.dragon_type != &"" and int(_parts_drawn.get(item.id, 0)) != item.parts.hash():
		# The body shows what was torn off it.
		_parts_drawn[item.id] = item.parts.hash()
		var model := mi as DragonModel
		model.show_missing(PartRules.missing(model.def, item.parts))
	if item.is_corpse() and int(_looks.get(item.id, -1)) != item.shown:
		_looks[item.id] = item.shown
		var m := dragon_corpse_material(item.shown) if item.dragon_type != &"" else corpse_material(item.shown)
		for part in mi.find_children("*", "MeshInstance3D", true, false):
			(part as MeshInstance3D).material_override = m


## The middle of a drawn item's bounds in its own frame at scale 1 (cached).
func _middle_of(id: int, node: Node3D) -> Vector3:
	if _middles.has(id):
		return _middles[id]
	var bounds := AABB()
	var first := true
	var meshes: Array[Node] = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for m: MeshInstance3D in meshes:
		if m.mesh == null:
			continue
		# m's frame relative to the item's own (no item turn or scale).
		var rel := Transform3D.IDENTITY
		var n: Node3D = m
		while n != node and n != null:
			rel = n.transform * rel
			n = n.get_parent() as Node3D
		var box := rel * m.mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	var middle := bounds.get_center() if not first else Vector3.ZERO
	_middles[id] = middle
	return middle


## The corpse material for a look (FoodItem.look: 1 cooked, 2 frozen).
static func corpse_material(look: int) -> StandardMaterial3D:
	if look == 0:
		return FaunaLayer.shared_material()
	if not _corpse_tints.has(look):
		var m := FaunaLayer.shared_material().duplicate() as StandardMaterial3D
		m.albedo_color = Color(0.5, 0.32, 0.22) if look == 1 else Color(0.72, 0.86, 1.0)
		_corpse_tints[look] = m
	return _corpse_tints[look]


## A dead dragon's material for a look (vertex colours, tinted when cooked
## or frozen).
static func dragon_corpse_material(look: int) -> StandardMaterial3D:
	var key := 10 + look
	if not _corpse_tints.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.85
		m.albedo_color = [Color(0.8, 0.78, 0.76), Color(0.55, 0.38, 0.3), Color(0.75, 0.88, 1.0)][clampi(look, 0, 2)]
		_corpse_tints[key] = m
	return _corpse_tints[key]


## How big an item is drawn: it shrinks as it is eaten (to a third of its
## size when almost gone). A lump grows with its portions; a corpse is drawn
## at its animal's size.
static func draw_scale(item: FoodItem) -> float:
	var eaten := pow(maxf(item.left, 0.04), 1.0 / 3.0)
	if item.is_part():
		return item.scale
	if item.is_thing():
		return 1.0
	if item.is_corpse():
		return item.scale * eaten
	return pow(maxf(item.portions, 0.05), 1.0 / 3.0) * eaten


## The animal `def` lying dead on its right side, legs out, at scale 1: the
## origin is on the ground under its middle (as CreatureView's).
static func corpse_node(def: FaunaDef) -> Node3D:
	var meshes := CreatureMeshBuilder.build(def)
	var material := FaunaLayer.shared_material()
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = CreatureMeshBuilder.half_width(def)
	body.rotation.z = PI * 0.5
	root.add_child(body)
	var centre_y := 0.0
	if def.body != FaunaDef.FISH_BODY:
		centre_y = def.leg_length + maxf(def.height - def.leg_length, 0.2) * 0.5
	var mi := MeshInstance3D.new()
	mi.position.y = -centre_y
	mi.mesh = meshes["body"]
	mi.material_override = material
	body.add_child(mi)
	if meshes.has("hips"):
		var i := 0
		for hip: Vector3 in meshes["hips"]:
			var leg := MeshInstance3D.new()
			leg.mesh = meshes["leg"]
			leg.material_override = material
			leg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			leg.position = hip - Vector3(0.0, centre_y, 0.0)
			leg.rotation.x = 0.35 if i < 2 else -0.3  # stiff: fore legs forward, hind legs back
			body.add_child(leg)
			i += 1
		if meshes.has("tail_base"):
			# A big cat's tail (its own meshes), held straight.
			var tail := MeshInstance3D.new()
			tail.mesh = meshes["tail_base"]
			tail.material_override = material
			tail.position = (meshes["tail_root"] as Vector3) - Vector3(0.0, centre_y, 0.0)
			body.add_child(tail)
			var tip := MeshInstance3D.new()
			tip.mesh = meshes["tail_tip"]
			tip.material_override = material
			tip.position = meshes["tail_joint"]
			tail.add_child(tip)
	else:
		var tail := MeshInstance3D.new()
		tail.mesh = meshes["tail"]
		tail.material_override = material
		tail.position = meshes["tail_at"]
		body.add_child(tail)
	return root


func _lump_mesh(def: FoodDef) -> Mesh:
	var m := SphereMesh.new()
	m.radius = def.size * 0.5
	m.height = def.size * 0.6
	m.radial_segments = 7
	m.rings = 3
	if not _materials.has(def.id):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = def.color
		mat.roughness = 0.9
		_materials[def.id] = mat
	m.material = _materials[def.id]
	return m
