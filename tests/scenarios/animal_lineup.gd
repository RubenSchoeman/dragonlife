extends Scenario
## Every animal (and a human) drawn alone, close up from the side, standing
## and mid-stride, to see that legs and tails are joined to the body (owner
## request 2026-11-26). Checks each view builds; with a renderer, one
## screenshot per kind: `<id>`.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const KINDS: Array[StringName] = [&"deer", &"horse", &"cow", &"goat", &"boar", &"pig", &"sheep", &"wolf",
	&"rabbit", &"lizard", &"chicken", &"leopard", &"footman"]


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var d := dragon()
	var fwd := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	var at := d.global_position + fwd * 10.0
	at.y = world().loaded_ground_height(at.x, at.z)
	var side := fwd.cross(Vector3.UP)
	for id in KINDS:
		var def := ContentRegistry.get_def("fauna", id) as FaunaDef
		if def == null:
			def = ContentRegistry.get_def("humans", id) as FaunaDef
		check(def != null, "%s is known" % id)
		if def == null:
			continue
		var view := CreatureView.new(def, 1.0)
		main().add_child(view)
		var state := CreatureState.new()
		state.position = at
		state.yaw = d.motion.yaw + PI * 0.5
		state.speed = def.walk_speed
		view.push(state, Time.get_ticks_msec() / 1000.0)
		view.push(state, Time.get_ticks_msec() / 1000.0)
		check(not view.find_children("*", "MeshInstance3D", true, false).is_empty(), "%s is drawn" % id)
		if not is_headless():
			var size := maxf(def.length, def.height)
			var cam := camera()
			cam.global_position = at - fwd * (1.4 * size + 0.6) + Vector3.UP * def.height * 0.45 + side * 0.2 * size
			cam.look_at(at + Vector3.UP * def.height * 0.45)
		for i in 20:
			view.push(state, Time.get_ticks_msec() / 1000.0)
			await wait_frames(1)
		await screenshot(String(id))
		view.queue_free()
		await wait_frames(1)
