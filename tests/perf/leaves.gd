extends "res://tests/perf/heavy.gd"
## What the leafy trees cost at the highest options (leaves on every tree), in
## one session that says where the time goes, so that it need not be run again
## to find out (docs/PERFORMANCE.md, "Leafy trees"):
##   PERF_SCENARIO=leaves tools/perf_heavy.sh <label>
## Standing over woods and in the redwoods, whole and with one part of the
## trees taken away each time (a level of detail, their shadows, all of them);
## then flight at 40 and 75 m/s, with every part of the main thread's work.

const VIEW := Vector3(-60.0, 75.0, 60.0)
const LOOK := Vector3(-260.0, 25.0, -60.0)
const LEVEL_NAMES: Array[String] = ["close", "full", "thin", "sparse", "bare"]


func run() -> void:
	_args = Cmdline.user_args()
	if is_headless():
		check(false, "This measures drawing: it needs a renderer (tools/perf_heavy.sh)")
		return
	add_child(probe)
	probe.terrain = world().terrain
	_use_options()
	DebugConsole.execute("creative on")
	check(await wait_for_landing(), "The dragon lands after spawning")
	_calm()
	var cam := camera()
	cam.global_position = VIEW
	cam.look_at(LOOK)
	await _measure("woods_all", 6.0, _stand)
	note("triangles_by_level", _triangles())
	await screenshot("woods")
	await _without("woods_no_trees", func(_l: int) -> bool: return true)
	for level in LEVEL_NAMES.size() - 1:
		await _without("woods_no_" + LEVEL_NAMES[level], func(l: int) -> bool: return l == level)
	await _without("woods_no_tree_shadows", func(_l: int) -> bool: return true, true)
	if _to_biome("redwood", 5.0):
		await _measure("redwoods_all", 6.0, _stand)
		await screenshot("redwoods")
		await _without("redwoods_no_trees", func(_l: int) -> bool: return true)
		await _without("redwoods_no_tree_shadows", func(_l: int) -> bool: return true, true)
	_to_route()
	await _measure("flight", 25.0, _fly.bind(40.0))
	_to_route()
	await _measure("flight_fast", 20.0, _fly.bind(75.0))
	check(true, "measured")


func _stand(_dt: float) -> void:
	pass


## Measures with the trees whose level `which` picks hidden, or only their
## shadows taken away, then puts them back.
func _without(label: String, which: Callable, only_shadows: bool = false) -> void:
	var changed: Array[MultiMeshInstance3D] = []
	var levels := _levels()
	for node in world().flora_layer.get_children():
		var mmi := node as MultiMeshInstance3D
		if mmi.is_queued_for_deletion() or not levels.has(mmi.multimesh.mesh) or not which.call(levels[mmi.multimesh.mesh]):
			continue
		changed.append(mmi)
		if only_shadows:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mmi.visible = false
	await wait_seconds(0.5)
	await _measure(label, 5.0, _stand, false)
	for mmi in changed:
		if is_instance_valid(mmi):
			mmi.visible = true
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Mesh -> level, of every tree.
func _levels() -> Dictionary:
	var out := {}
	var meshes: Dictionary = world().flora_layer._tree_meshes
	for id: StringName in meshes:
		for level in FloraLeaves.LEVELS:
			out[meshes[id][level]] = level
	return out


## Level -> [trees, triangles] within reach, in view or not.
func _triangles() -> Dictionary:
	var out := {}
	var levels := _levels()
	for node in world().flora_layer.get_children():
		var mm := (node as MultiMeshInstance3D).multimesh
		if node.is_queued_for_deletion() or not levels.has(mm.mesh):
			continue
		var name := LEVEL_NAMES[levels[mm.mesh]]
		var sum: Array = out.get(name, [0, 0])
		sum[0] += mm.instance_count
		sum[1] += mm.instance_count * (mm.mesh as ArrayMesh).surface_get_array_len(0) / 3
		out[name] = sum
	return out
