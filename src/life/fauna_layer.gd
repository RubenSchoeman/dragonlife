class_name FaunaLayer
extends Node3D
## Draws the animals this machine knows about (only where there is a
## screen): a CreatureView per animal, fed states by FaunaService.

static var _material: StandardMaterial3D
## StatusEffects flags -> tinted copy of the shared material.
static var _tinted := {}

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


## The shared material tinted for StatusEffects `flags` (burning: scorched
## orange, slowed: frosted blue; 0 = the shared one).
static func tinted_material(flags: int) -> StandardMaterial3D:
	if flags == 0:
		return shared_material()
	if not _tinted.has(flags):
		var m := shared_material().duplicate() as StandardMaterial3D
		m.albedo_color = Color(1.0, 0.5, 0.3) if flags & StatusEffects.BURNING else Color(0.7, 0.85, 1.0)
		if flags & StatusEffects.BURNING:
			m.emission_enabled = true
			m.emission = Color(0.5, 0.15, 0.0)
		_tinted[flags] = m
	return _tinted[flags]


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
	var t := Time.get_ticks_usec()
	_do_process(_delta)
	PerfStats.since(&"animal_views", t)


func _do_process(_delta: float) -> void:
	for v: CreatureView in views.values():
		var s := v.latest()
		v.held_point = Vector3.INF
		v.holder = null
		if s != null and s.held_by != 0 and find_dragon.is_valid():
			var d: Dragon = find_dragon.call(s.held_by)
			if d != null:
				v.held_point = d.carry_point()
				v.holder = d
