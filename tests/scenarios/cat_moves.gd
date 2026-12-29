extends Scenario
## Owner request 2026-11-26: big cats with legs and tails joined to the
## body, moving like cats (CatPose). A leopard view on a treadmill (states
## pushed by hand, standing in one place) walks, gallops and climbs; checks
## its parts and that its legs move with the gait. With a renderer,
## photographs it from the side: `stand`, `walk_0..3`, `run_0..3`, `climb`.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const SHOTS := 4


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var d := dragon()
	var def: FaunaDef = ContentRegistry.get_def("fauna", &"leopard")
	var fwd := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	var at := d.global_position + fwd * 8.0
	at.y = world().loaded_ground_height(at.x, at.z)
	var view := CreatureView.new(def, 1.0)
	main().add_child(view)
	var state := CreatureState.new()
	state.position = at
	state.yaw = d.motion.yaw + PI * 0.5
	view.push(state, Time.get_ticks_msec() / 1000.0)
	view.push(state, Time.get_ticks_msec() / 1000.0)
	await wait_frames(2)
	var meshes := view.find_children("*", "MeshInstance3D", true, false)
	check(meshes.size() == 1 + 4 * 2 + 2, "Body, two parts a leg, two tail parts (%d meshes)" % meshes.size())
	if not is_headless():
		var cam := camera()
		var side := fwd.cross(Vector3.UP)
		cam.global_position = at - fwd * 2.6 + Vector3.UP * 0.6 + side * 0.4
		cam.look_at(at + Vector3.UP * 0.45)
	await _treadmill(view, state, 0.0, 1.0)
	await screenshot("stand")
	var walk := await _treadmill(view, state, def.walk_speed, 1.0)
	check(walk > 0.3, "Walking, the legs swing (%.2f rad)" % walk)
	await _photograph(view, state, def.walk_speed, "walk")
	var gallop := await _treadmill(view, state, def.run_speed, 1.0)
	check(gallop > walk, "Galloping, they swing further (%.2f rad)" % gallop)
	await _photograph(view, state, def.run_speed, "run")
	# Climbing: it rises in place; the body tips nose up.
	var t := 0.0
	while t < 1.5:
		state.speed = 0.0
		state.position += Vector3.UP * 2.5 / 60.0
		view.push(state, Time.get_ticks_msec() / 1000.0)
		await wait_frames(1)
		t += 1.0 / 60.0
	if not is_headless():
		var cam := camera()
		cam.global_position += Vector3.UP * 2.5 * 1.5
		await wait_frames(2)
	var body := view.get_node("Body") as Node3D
	check(body.rotation.x > 0.8, "Climbing, the body points up the trunk (%.2f rad)" % body.rotation.x)
	await screenshot("climb")
	view.queue_free()


## Runs the view at `speed` for `seconds`; returns the most a leg swung.
func _treadmill(view: CreatureView, state: CreatureState, speed: float, seconds: float) -> float:
	var most := 0.0
	var t := 0.0
	while t < seconds:
		state.speed = speed
		view.push(state, Time.get_ticks_msec() / 1000.0)
		await wait_frames(1)
		t += 1.0 / 60.0
		for leg: float in view.pose_now()["legs"]:
			most = maxf(most, absf(leg))
	return most


func _photograph(view: CreatureView, state: CreatureState, speed: float, label: String) -> void:
	if is_headless():
		return
	var leg := def_leg(view)
	var rate := DragonGait.stride_rate(speed, leg, DragonGait.run_amount(speed, view.def.walk_speed, view.def.run_speed))
	for i in SHOTS:
		await screenshot("%s_%d" % [label, i])
		await _treadmill(view, state, speed, 1.0 / maxf(rate, 0.1) / SHOTS)


func def_leg(view: CreatureView) -> float:
	return CreatureMeshBuilder.build(view.def)["hips"][0].y
