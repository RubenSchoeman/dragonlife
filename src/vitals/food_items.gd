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
var _materials := {}


## Adds an item, or replaces the record with the same id.
func put(item: FoodItem) -> void:
	var had: Node3D = _meshes.get(item.id)
	items[item.id] = item
	if not World.has_visuals():
		return
	if had == null:
		var mi := MeshInstance3D.new()
		mi.name = "Food%d" % item.id
		mi.mesh = _lump_mesh(item.def)
		mi.rotation.y = float(item.id) * 2.39
		add_child(mi)
		_meshes[item.id] = mi
	_place(item)


func add(item: FoodItem) -> void:
	put(item)


func remove(id: int) -> void:
	items.erase(id)
	var mi: Node = _meshes.get(id)
	if mi != null:
		mi.queue_free()
		_meshes.erase(id)


func clear() -> void:
	for id: int in items.keys():
		remove(id)


## The item nearest `point` within `reach` that nobody carries, or null.
func nearest(point: Vector3, reach: float) -> FoodItem:
	var best: FoodItem = null
	var best_d := reach
	for item: FoodItem in items.values():
		if item.carried_by != 0:
			continue
		var d := item.position.distance_to(point)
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
	for item: FoodItem in items.values():
		_place(item)


func _place(item: FoodItem) -> void:
	var mi: MeshInstance3D = _meshes.get(item.id)
	if mi == null:
		return
	var pos := item.position
	if item.carried_by != 0 and find_dragon.is_valid():
		var d: Dragon = find_dragon.call(item.carried_by)
		if d != null:
			pos = d.carry_point()
	mi.position = pos
	# Shrinks as it is eaten; bigger the more portions it holds.
	mi.scale = Vector3.ONE * pow(maxf(item.left * item.portions, 0.05), 1.0 / 3.0)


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
