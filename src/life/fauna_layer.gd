class_name FaunaLayer
extends Node3D
## Draws the animals this machine knows about (only where there is a
## screen): a CreatureView per animal, fed states by FaunaService.

static var _material: StandardMaterial3D

## Net id -> Dragon, to hang held animals from a mouth (set by the Session).
var find_dragon: Callable
## id -> CreatureView
var views := {}


static func shared_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 0.9
	return _material


func show_creature(id: int, def: FaunaDef, creature_scale: float) -> void:
	if views.has(id) or def == null:
		return
	var v := CreatureView.new(def, creature_scale)
	v.name = "Creature%d" % id
	add_child(v)
	views[id] = v


func hide_creature(id: int) -> void:
	var v: Node = views.get(id)
	if v != null:
		v.queue_free()
		views.erase(id)


func push_state(s: CreatureState, now: float) -> void:
	var v: CreatureView = views.get(s.id)
	if v != null:
		v.push(s, now)


func clear() -> void:
	for id: int in views.keys():
		hide_creature(id)


func _process(_delta: float) -> void:
	for v: CreatureView in views.values():
		var s := v.latest()
		v.held_point = Vector3.INF
		if s != null and s.held_by != 0 and find_dragon.is_valid():
			var d: Dragon = find_dragon.call(s.held_by)
			if d != null:
				v.held_point = d.carry_point()
