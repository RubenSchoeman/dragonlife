extends AbilityScenario
## Shots and breath go where the crosshair (the screen centre) points. The
## real dragon camera is turned so its centre lies on a spot on the ground;
## the spot the camera's centre ray meets is what the player sees under the
## crosshair. A rock spat there must land on it, near and far, to the side,
## zoomed in and out, from the air (looking steeply down) and in first
## person; a breath's cone must run through it. Owner play-test 2026-12-27:
## "the dragons do not always fire their abilities where the crosshair is
## aiming". See docs/design/abilities.md, "Aiming".

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const DRAGON_TYPE := &"earth"
## A rock may land this far (m) from the crosshair's spot.
const TOLERANCE := 1.5


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(DebugConsole.execute("ability rock_spit").contains("rock_spit"), "Switch to rock spit")
	session().fauna.paused = true
	_home = d.global_position
	_home_yaw = d.motion.yaw
	var cam := main().dragon_camera
	var worst := 0.0
	# [distance m, preferred side angle rad, zoom m]
	var cases := [[8.0, 0.0, 14.0], [15.0, 0.0, 14.0], [30.0, 0.0, 14.0], [50.0, 0.0, 14.0], [80.0, 0.0, 14.0],
			[20.0, 0.9, 14.0], [20.0, -1.6, 14.0], [25.0, 0.0, 6.0], [25.0, 0.0, 40.0], [8.0, 0.4, 40.0]]
	for c: Array in cases:
		worst = maxf(worst, await _shot_case(cam, c[0], c[1], c[2], false))
	# First person: the view from the head.
	worst = maxf(worst, await _shot_case(cam, 25.0, 0.2, 6.0, true))
	cam.first_person = false
	# From the air, looking steeply down.
	worst = maxf(worst, await _air_case(cam))
	note("worst_miss", worst)

	# Breath: the cone's middle runs through the crosshair's spot.
	check(DebugConsole.execute("ability fire_breath").contains("fire_breath"), "Switch to fire breath")
	for c: Array in [[6.0, 0.0, 14.0], [11.0, 0.5, 30.0], [8.0, -0.3, 6.0], [10.0, 0.0, 6.0]]:
		await _go_home()
		cam.distance = c[2]
		cam.first_person = c[2] == 6.0 and c[0] == 10.0
		var side := _clear_side(d, c[0], c[1])
		if is_nan(side):
			note("breath_%d" % int(c[0]), "no clear line")
			continue
		var seen := await _point_camera(cam, _ground(_around(d, c[0], side)), cam.first_person)
		var aim: Array[Vector3] = session().abilities.aim_of(d)
		var off := _line_gap(aim[0], aim[1], seen)
		var label := "breath_%s%.0fm_%.1frad_zoom%.0f" % ["fp_" if cam.first_person else "", c[0], side, c[2]]
		note(label, "%.2f m off" % off)
		check(off < 0.5, "%s: the breath runs through the crosshair's spot (%.2f m off)" % [label, off])
	cam.first_person = false


var _home := Vector3.ZERO
var _home_yaw := 0.0


func _go_home() -> void:
	var d := dragon()
	d.input.clear()
	d.teleport(_home, _home_yaw)
	await wait_physics_frames(2)
	await wait_for_landing(10.0)


## Points the camera at a ground spot `dist` m away, about `side` rad off
## the dragon's heading (the nearest side with a clear line, see
## _clear_side), with the camera `zoom` m back; shoots; returns how far
## the rock landed from the crosshair's spot.
func _shot_case(cam: DragonCamera, dist: float, side: float, zoom: float, first_person: bool) -> float:
	var d := dragon()
	await _go_home()
	await wait_seconds(d.ability.cooldown + 0.1)
	d.vitals.energy.fill()
	cam.distance = zoom
	cam.first_person = first_person
	var label := "%s%.0fm_%.1frad_zoom%.0f" % ["fp_" if first_person else "", dist, side, zoom]
	var clear := _clear_side(d, dist, side)
	if is_nan(clear):
		note(label, "no clear line from here")
		return 0.0
	var seen := await _point_camera(cam, _ground(_around(d, dist, clear)), first_person)
	if seen == Vector3.INF:
		check(false, "%s: the crosshair should be on the ground" % label)
		return 0.0
	var landed := await _shoot(d)
	var err := landed.distance_to(seen) if landed != Vector3.INF else INF
	note(label, "%.2f m off at side %.2f (crosshair %s, landed %s)" % [err, clear, seen, landed])
	check(err < TOLERANCE, "%s: the rock lands on the crosshair's spot (%.2f m off)" % [label, err])
	return err


## Climbing 25 m up, a rock at the ground ahead lands where the crosshair is
## (the dragon's own speed allowed for).
func _air_case(cam: DragonCamera) -> float:
	var d := dragon()
	await _go_home()
	await wait_seconds(d.ability.cooldown + 0.1)
	d.vitals.energy.fill()
	d.vitals.stamina.fill()
	cam.distance = 14.0
	d.teleport(_home + Vector3.UP * 25.0, _home_yaw)
	d.input.flap = true
	await wait_seconds(0.5)
	var spot := _ground(_around(d, 14.0, 0.3))
	var seen := await _point_camera(cam, spot, false)
	var speed := d.motion.velocity.length()
	var landed := await _shoot(d)
	d.input.flap = false
	var err := landed.distance_to(seen) if landed != Vector3.INF and seen != Vector3.INF else INF
	note("air", "%.2f m off (crosshair %s, landed %s, height %.1f, speed %.1f)" % [err, seen, landed, d.global_position.y - spot.y, speed])
	check(err < TOLERANCE, "From the air the rock lands on the crosshair's spot (%.2f m off)" % err)
	return err


## The side angle nearest `prefer` at which a ground spot `dist` m away is
## in plain view both of the camera's orbit point and of the mouth (a hill
## the camera sees over but the mouth does not can't be hit straight); NAN
## if none.
func _clear_side(d: Dragon, dist: float, prefer: float) -> float:
	var pivot: Vector3 = CombatRules.aim_ray(d.global_position, d.size(), 0.0, 0.0)[0]
	var mouth := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
	for k in 40:
		var side := prefer + (0.08 * ceili(k / 2.0) * (1.0 if k % 2 == 0 else -1.0))
		var spot := _ground(_around(d, dist, side))
		if _clear(d, pivot, spot) and _clear(d, mouth, spot):
			return side
	return NAN


func _clear(d: Dragon, from: Vector3, spot: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, spot + (spot - from).normalized() * 2.0, 1 << (Dragon.LAYER_TERRAIN - 1))
	var hit := d.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and (hit["position"] as Vector3).distance_to(spot) < 1.0


## Turns the camera (as the mouse would) so the screen centre is on `spot`,
## feeds the look to the dragon as the player controller does, and returns
## the ground point the camera's centre ray meets.
func _point_camera(cam: DragonCamera, spot: Vector3, first_person: bool) -> Vector3:
	var d := dragon()
	for i in 3:  # the eye moves a little as the head turns: settle
		var ray := d.aim_ray() if first_person else CombatRules.aim_ray(d.global_position, d.size(), 0.0, 0.0)
		var dir := (spot - ray[0]).normalized()
		cam.yaw = atan2(-dir.x, -dir.z)
		# Third person the centre ray is pitched as the camera; first person
		# the view is level at rest pitch (DragonCamera._first_person).
		cam.pitch = asin(clampf(dir.y, -1.0, 1.0)) + (DragonCamera.REST_PITCH if first_person else 0.0)
		d.input.look_yaw = cam.yaw
		d.input.look_pitch = cam.pitch - DragonCamera.REST_PITCH
		d.input.first_person = cam.is_first_person()
		await wait_frames(2)
	var from := cam.global_position
	var to := from - cam.global_basis.z * 400.0
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 << (Dragon.LAYER_TERRAIN - 1))
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(query)
	var seen: Vector3 = hit["position"] if not hit.is_empty() else Vector3.INF
	# The server rebuilds the same spot from the look alone.
	var rebuilt: Vector3 = session().abilities.crosshair_spot(d)[0]
	var gap := rebuilt.distance_to(seen) if seen != Vector3.INF else INF
	note("spot_%.0f_%.0f" % [spot.x, spot.z], "camera %s, server %s, camera at %s" % [seen, rebuilt, from])
	check(gap < 0.3, "The server finds the crosshair's spot from the look (%.2f m apart)" % gap)
	return seen


## Presses the ability key once and waits for the rock to land; returns
## where (INF if it did not).
func _shoot(d: Dragon) -> Vector3:
	var abilities := session().abilities
	var landings := abilities.landings
	d.input.ability = true
	await wait_physics_frames(2)
	d.input.ability = false
	var waited := 0.0
	while abilities.landings == landings and waited < 8.0:
		await wait_physics_frames(6)
		waited += 0.1
	await wait_physics_frames(2)
	return abilities.last_landing if abilities.landings > landings else Vector3.INF


func _around(d: Dragon, dist: float, side: float) -> Vector3:
	var y := d.motion.yaw + side
	return d.global_position + Vector3(-sin(y), 0.0, -cos(y)) * dist


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)


## Distance (m) from point `p` to the half-line from `origin` along unit `dir`.
static func _line_gap(origin: Vector3, dir: Vector3, p: Vector3) -> float:
	var t := maxf((p - origin).dot(dir), 0.0)
	return (origin + dir * t).distance_to(p)
