extends Scenario
## Phase 18 task 3: mounted humans. A footman and an archer sit their
## horses (screenshots); riders spot a dragon on open ground (the test
## level), gallop at it and strike down from the saddle; a rider killed
## sends its horse off wild; a horse killed leaves its rider fighting on
## foot.
## See docs/design/horses.md, "Mounted humans".
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func _pair(fauna: FaunaService, role: StringName, at: Vector3, yaw: float, group: int) -> Creature:
	var horse := fauna.spawn(FaunaDef.find(&"horse"), 1.0, at, 0, yaw)
	var rider := fauna.spawn(HumanDef.by_id(role), 1.0, at, group, yaw)
	fauna.sim.mount(rider, horse)
	return rider


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var w := world()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	# Open flat ground on the test level, well clear of its blocks.
	var open := Vector2(150.0, 150.0)
	session.teleport_local(Vector3(open.x, w.shape.height_at(open.x, open.y) + 2.0, open.y))
	d.motion.mode = DragonMode.AIR
	check(await wait_for_landing(60.0), "The dragon lands on open ground")
	DebugConsole.execute("grow adult")
	DebugConsole.execute("fauna off")
	DebugConsole.execute("garrison off")
	DebugConsole.execute("killall")
	await wait_seconds(0.5)

	# The look: a footman and an archer on their horses, side on.
	fauna.paused = true
	var origin := d.global_position
	var spot := w.shape.find_land(Vector2(origin.x + 120.0, origin.z))
	var at := Vector3(spot.x, w.shape.height_at(spot.x, spot.y), spot.y)
	var g := fauna.sim.new_group()
	var footman := _pair(fauna, &"footman", at, -PI * 0.5, g)
	var archer := _pair(fauna, &"archer", at + Vector3(0.0, 0.0, -3.5), -PI * 0.5, g)
	check(absf(footman.position.y - (at.y + 1.75 * MountRules.SADDLE)) < 0.6, "The footman sits in the saddle (%.2f m up)" % (footman.position.y - at.y))
	var cam := camera()
	cam.global_position = at + Vector3(0.5, 2.0, 7.0)
	cam.look_at(at + Vector3(0.0, 1.4, -1.5))
	cam.sync_look()
	await wait_seconds(1.5)
	if w.fauna_layer != null:
		var view: CreatureView = w.fauna_layer.views.get(footman.id)
		check(view != null, "The rider is drawn")
		if view != null:
			var pose := view.pose_now()
			note("pose", pose)
			check(pose["riding"] and absf(float(pose["hips"])) < 0.01, "drawn seated, the hips at the saddle")
	await screenshot("seated")
	cam.global_position = at + Vector3(-4.0, 2.4, 3.0)
	cam.look_at(at + Vector3(0.0, 1.5, -1.5))
	cam.sync_look()
	await wait_seconds(0.5)
	await screenshot("seated_front")
	DebugConsole.execute("killall")
	main().set_freecam(false)
	fauna.paused = false

	# A charge: three riders 80 m off on open ground see the dragon and come.
	var fwd := _open_direction(w, d.global_position)
	check(fwd != Vector3.ZERO, "There is open dry ground round the dragon")
	if fwd == Vector3.ZERO:
		return
	d.motion.yaw = atan2(-fwd.x, -fwd.z)
	main().dragon_camera.yaw = d.motion.yaw
	var group := fauna.sim.new_group()
	var riders: Array[Creature] = []
	var side := fwd.cross(Vector3.UP)
	for i in 3:
		riders.append(_pair(fauna, &"footman", d.global_position + fwd * 80.0 + side * (float(i) - 1.0) * 5.0, d.motion.yaw + PI, group))
	var full := d.vitals.health.value
	var top := 0.0
	var waited := 0.0
	var screenshot_taken := false
	while waited < 25.0 and d.vitals.health.value > full - 1.0:
		await wait_seconds(0.2)
		waited += 0.2
		for c in riders:
			var horse: Creature = fauna.sim.creatures.get(c.mount_id)
			if horse != null:
				top = maxf(top, horse.speed)
		if not screenshot_taken and riders[0].position.distance_to(d.global_position) < 35.0:
			screenshot_taken = true
			await screenshot("charge")
	note("charge", {"seconds": waited, "top_speed": top, "riders": riders.map(func(c: Creature) -> String: return c.describe())})
	check(top > HumanDef.by_id(&"footman").run_speed * 1.5, "The riders gallop (%.1f m/s)" % top)
	check(d.vitals.health.value < full - 1.0, "They strike the dragon from the saddle (%.0f s)" % waited)
	for c in riders:
		check(c.mount_id != 0, "%s is still mounted" % c.describe())
	d.vitals.health.set_value(d.vitals.health.max_value)

	# Kill the first rider: its horse runs off, wild.
	var horse0: Creature = fauna.sim.creatures.get(riders[0].mount_id)
	fauna.damage(riders[0].id, 1.0e6, -d.net_id)
	check(horse0 != null and horse0.mount_id == 0 and horse0.castle == &"", "Its rider dead, the horse is wild")
	if horse0 != null:
		var start := horse0.position.distance_to(d.global_position)
		await wait_seconds(3.0)
		var now := horse0.position.distance_to(d.global_position)
		note("riderless", {"from": start, "to": now, "state": horse0.state_name()})
		check(now > start + 15.0, "and runs off (%.0f m to %.0f m)" % [start, now])
		await screenshot("riderless")

	# Kill the second's horse: it fights on foot.
	var rider1 := riders[1]
	var horse1: Creature = fauna.sim.creatures.get(rider1.mount_id)
	if horse1 != null:
		fauna.damage(horse1.id, 1.0e6, -d.net_id)
	check(rider1.is_alive() and rider1.mount_id == 0, "Its horse dead, the rider is on foot")
	var ground := w.shape.height_at(rider1.position.x, rider1.position.z)
	check(absf(rider1.position.y - ground) < 0.6, "on the ground (%.2f m over it)" % (rider1.position.y - ground))
	d.vitals.health.set_value(d.vitals.health.max_value)
	await wait_seconds(3.0)
	note("on_foot", rider1.describe())
	check(rider1.state in [Creature.State.CHASE, Creature.State.ATTACK, Creature.State.ALERT], "and fights on (%s)" % rider1.state_name())
	check(rider1.speed <= rider1.def.run_speed * 1.31, "at a man's pace")
	d.vitals.health.set_value(d.vitals.health.max_value)
	DebugConsole.execute("killall")


## A heading along which the ground is dry and gentle for 260 m (ZERO = none).
func _open_direction(w: World, from: Vector3) -> Vector3:
	for i in 16:
		var a := TAU * i / 16.0
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var ok := true
		var last := w.shape.height_at(from.x, from.z)
		for k in range(1, 27):
			var p := from + dir * 10.0 * k
			var h := w.shape.height_at(p.x, p.z)
			if w.shape.water_depth_at(p.x, p.z) > 0.0 or absf(h - last) > 4.0:
				ok = false
				break
			last = h
		if ok:
			return dir
	return Vector3.ZERO
