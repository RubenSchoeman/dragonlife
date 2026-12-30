extends "res://tests/perf/heavy.gd"
## What the game can take (owner request 2026-12-30: "lots of trees, clouds,
## dragons, humans and other game entities so that we can know what the game
## is capable of", in stages): one kind of thing at a time in growing steps,
## then all together, at the highest video options. docs/PERFORMANCE.md.
##
## Each step is measured for MEASURE seconds, then the game idles at 10
## frames a second for REST. A stage ends when its average frame passes
## STOP_MS; tools/perf_usage.py stops the game when the computer gets hot or
## short of memory. Run with PERF_SCENARIO=stress tools/perf_heavy.sh.
##   --stages=<name,...>   these only (default all)

const STAGES := {
	"dragons": [5, 10, 20, 40, 80],
	"animals": [25, 50, 100, 200, 400],
	"humans": [10, 25, 50, 100, 200],
	"clouds": [100, 200, 400, 800],
	"trees": [1, 2, 3, 4],
	"fires": [25, 50, 100, 200, 300],
	"together": [1, 2, 3, 4, 6, 8],
}
const STOP_MS := 33.0
const MEASURE := 5.0
const REST := 6.0
const HERD: Array[String] = ["deer", "boar", "horse", "cow", "sheep"]
const TROOP: Array[String] = ["footman", "archer", "knight"]
const KINDS: Array[String] = ["fire", "water", "ice", "earth"]

## Extra copies of the far trees (freed after the stage).
var _copies: Array[Node] = []
var _here := Vector3.ZERO


func wants_fauna() -> bool:
	return false


func wants_farms() -> bool:
	return false


func wants_wild() -> bool:
	return false


func run() -> void:
	_args = Cmdline.user_args()
	_off = str(_args.get("off", "")).split(",", false)
	add_child(probe)
	probe.terrain = world().terrain
	_use_options()
	DebugConsole.execute("creative on")
	check(await wait_for_landing(), "The dragon lands after spawning")
	main().session.teleport_local(Vector3(ROUTE.x, _ground(ROUTE.x, ROUTE.y) + 3.0, ROUTE.y))
	_calm()
	await wait_seconds(2.0)
	_here = Vector3(ROUTE.x, _ground(ROUTE.x, ROUTE.y), ROUTE.y)
	var cam := camera()
	cam.global_position = _here + Vector3(0.0, 30.0, 0.0) - ROUTE_DIR * 30.0
	cam.aim_at(_here + ROUTE_DIR * 90.0)
	await _settle()
	# The standing dragons live through the archers and the fires.
	_each_frame = func(_dt: float) -> void:
		for npc: NpcDragon in main().session.npcs.values():
			npc.dragon.vitals.health.value = npc.dragon.vitals.health.max_value
	await _step("nothing", 0)
	for stage: String in str(_args.get("stages", ",".join(STAGES.keys()))).split(",", false):
		var had := 0
		for n: int in STAGES[stage]:
			_add(stage, had, n)
			had = n
			await wait_seconds(4.0 if stage != "clouds" and stage != "together" else 4.0 + n * (0.01 if stage == "clouds" else 1.0))
			var avg := await _step(stage, n)
			if avg > STOP_MS:
				print("[perf] %s: stopped at %d (%.1f ms)" % [stage, n, avg])
				break
		_clear()
		await wait_seconds(REST)
	check(true, "measured")


## Measures one step, then rests. Returns the average frame (ms).
func _step(stage: String, n: int) -> float:
	Engine.max_fps = 0
	var label := "%s_%d" % [stage, n]
	await _measure(label, MEASURE, func(_dt: float) -> void: pass, false)
	var avg: float = notes[label]["avg_ms"]
	notes[label]["fires"] = main().session.fires.field.fires.size()
	Engine.max_fps = 10
	await wait_seconds(REST)
	Engine.max_fps = 0
	return avg


## Brings a stage from `had` things to `n`.
func _add(stage: String, had: int, n: int) -> void:
	match stage:
		"dragons":
			for i in range(had, n):
				NpcCommands.spawn_still(main().session, DragonDef.load_by_id(StringName(KINDS[i % 4])),
						GrowthRules.adult(GrowthRules.stages()), _spot(i, 9.0), i * 1.3)
		"animals":
			_creatures(HERD, "fauna", had, n, 3.0)
		"humans":
			_creatures(TROOP, "humans", had, n, 3.0)
		"clouds":
			world().cloud_layer.spawn(n - had, &"cumulus", _here + ROUTE_DIR * 2000.0, 3000.0)
		"trees":
			for i in range(maxi(had, 1), n):
				_copy_trees(Vector3(17.0 * i, 0.0, 23.0 * i))
		"fires":
			for i in range(had, n):
				main().session.fires.light_at(_spot(i, 4.0), false)
		"together":
			# One step: 5 dragons, 25 animals, 12 humans, 50 clouds, 15 fires.
			_add("dragons", had * 5, n * 5)
			_add("animals", had * 25, n * 25)
			_add("humans", had * 12, n * 12)
			_add("clouds", had * 50, n * 50)
			_add("fires", had * 15, n * 15)


func _creatures(ids: Array[String], folder: String, had: int, n: int, gap: float) -> void:
	var fauna := main().session.fauna
	var group := fauna.sim.new_group()
	for i in range(had, n):
		fauna.spawn(ContentRegistry.get_def(folder, StringName(ids[i % ids.size()])) as FaunaDef, 1.0, _spot(i, gap), group, i * 0.7)


## The `i`th place in front of the camera, `gap` m apart, on the ground.
func _spot(i: int, gap: float) -> Vector3:
	var a := i * 2.4
	var p := _here + ROUTE_DIR * 70.0 + Vector3(cos(a), 0.0, sin(a)) * gap * sqrt(float(i))
	p.y = _ground(p.x, p.z)
	return p


## Draws every tree once more, `by` further on: twice the trees and draw calls.
func _copy_trees(by: Vector3) -> void:
	var holder := Node3D.new()
	holder.position = by
	for node in world().flora_layer.get_children():
		if node is MultiMeshInstance3D:
			holder.add_child(node.duplicate())
	world().add_child(holder)
	_copies.append(holder)


func _clear() -> void:
	DebugConsole.execute("npc clear")
	DebugConsole.execute("killall")
	DebugConsole.execute("clouds clear")
	DebugConsole.execute("fire clear")
	for c in _copies:
		c.queue_free()
	_copies.clear()
