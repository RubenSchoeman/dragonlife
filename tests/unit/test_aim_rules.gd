extends GutTest
## AimRules: a player's breath and shots go from the mouth to the spot the
## crosshair shows; the first-person ray; the drop and the dragon's speed.


func _rock() -> AbilityDef:
	return AbilityDef.load_by_id(&"rock_spit")


## Where a shot launched from `from` at `vel` is when it comes back down to
## the height of `target` (or after 6 s), stepped as the server flies it.
func _fly_to(ab: AbilityDef, from: Vector3, vel: Vector3, target: Vector3) -> Vector3:
	var pos := from
	var v := vel
	var dt := 1.0 / 60.0
	for i in 360:
		var step := AbilityRules.projectile_step(ab, pos, v, dt)
		if step[1].y < 0.0 and step[0].y <= target.y:
			return step[0]
		pos = step[0]
		v = step[1]
	return pos


func test_ball_hit_is_the_near_side() -> void:
	var ray: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -1)]
	assert_almost_eq(AimRules.ball_hit(ray, Vector3(0, 0, -10), 2.0), 8.0, 0.0001, "met 2 m before the centre")
	assert_eq(AimRules.ball_hit(ray, Vector3(3, 0, -10), 2.0), INF, "passes beside it")
	assert_eq(AimRules.ball_hit(ray, Vector3(0, 0, 10), 2.0), INF, "behind")
	assert_eq(AimRules.ball_hit(ray, Vector3(0, 0, -1), 2.0), 0.0, "starting inside")


func test_the_sea_stops_the_ray() -> void:
	var down: Array[Vector3] = [Vector3(0, 10, 0), Vector3(0, -0.6, -0.8)]
	assert_almost_eq(AimRules.water_hit(down, 0.0), 10.0 / 0.6, 0.0001)
	var up: Array[Vector3] = [Vector3(0, 10, 0), Vector3(0, 0.6, -0.8)]
	assert_eq(AimRules.water_hit(up, 0.0), INF, "looking up")
	var under: Array[Vector3] = [Vector3(0, -2, 0), Vector3(0, -0.6, -0.8)]
	assert_eq(AimRules.water_hit(under, 0.0), INF, "swimming: through the water")


func test_point_is_far_along_an_open_ray() -> void:
	var ray: Array[Vector3] = [Vector3(1, 2, 3), Vector3(0, 0, -1)]
	assert_eq(AimRules.point(ray, 10.0), Vector3(1, 2, -7))
	assert_eq(AimRules.point(ray, INF), Vector3(1, 2, 3 - AimRules.FAR), "nothing met: FAR along it")


func test_toward_aims_from_the_mouth_not_the_camera() -> void:
	# The crosshair's ray from above and behind meets the ground at a spot;
	# the shot from the mouth goes to that spot, not parallel to the ray.
	var mouth := Vector3(0, 2, -3)
	var spot := Vector3(0, 0, -13)
	var dir := AimRules.toward(0.0, mouth, spot)
	assert_almost_eq(dir.dot((spot - mouth).normalized()), 1.0, 0.0001)


func test_toward_is_held_to_the_head() -> void:
	var dir := AimRules.toward(0.0, Vector3.ZERO, Vector3(0, 0, 10))
	assert_almost_eq(absf(atan2(-dir.x, -dir.z)), AimRules.YAW_MAX, 0.0001, "straight behind: as far round as the head goes")
	var down := AimRules.toward(0.0, Vector3.ZERO, Vector3(0, -10, -0.1))
	assert_almost_eq(asin(down.y), -AimRules.PITCH_MAX, 0.0001, "straight down: as low as the head goes")
	var side := AimRules.toward(0.0, Vector3.ZERO, Vector3(-10, 0, 0))
	assert_almost_eq(side.x, -1.0, 0.0001, "90 degrees to the side is in reach")


func test_heavy_shot_comes_down_on_the_spot() -> void:
	var ab := _rock()
	var mouth := Vector3(0, 3, 0)
	for target: Vector3 in [Vector3(0, 0, -8), Vector3(5, 0, -30), Vector3(-20, 6, -60), Vector3(0, -15, -10)]:
		var dir := AimRules.shot_direction(ab, 0.0, mouth, target, Vector3.ZERO)
		var at := _fly_to(ab, mouth, AbilityRules.launch_velocity(ab, dir, Vector3.ZERO), target)
		assert_lt(at.distance_to(target), 0.5, "lands on %s (at %s)" % [target, at])


func test_shot_allows_for_the_dragons_speed() -> void:
	var ab := _rock()
	var mouth := Vector3(0, 20, 0)
	var target := Vector3(4, 0, -15)
	var speed := Vector3(0, 0, -12)
	var dir := AimRules.shot_direction(ab, 0.0, mouth, target, speed)
	var at := _fly_to(ab, mouth, AbilityRules.launch_velocity(ab, dir, speed), target)
	assert_lt(at.distance_to(target), 0.6, "flying forward at 12 m/s it still lands on the spot (at %s)" % at)


func test_out_of_reach_throws_farthest() -> void:
	var ab := _rock()
	var far := Vector3(0, 0, -1000)
	assert_almost_eq(AimRules.arc_pitch(ab, far), PI / 4.0, 0.0001, "level: 45 degrees")
	var dir := AimRules.shot_direction(ab, 0.0, Vector3.ZERO, far, Vector3.ZERO, false)
	assert_almost_eq(dir.y, 0.0, 0.0001, "the sky (not exact): straight along the line")


func test_first_person_ray_starts_at_the_eye_and_is_level_at_rest() -> void:
	var def := DragonDef.load_by_id(&"fire")
	var eye := AimRules.eye(def, Vector3.ZERO, 0.0)
	var mouth := AbilityRules.mouth(def, Vector3.ZERO, 0.0)
	assert_lt(eye.distance_to(mouth), def.body_radius, "the eye is at the head")
	var ray := CombatRules.aim_ray(Vector3.ZERO, 1.0, 0.0, 0.0, eye)
	assert_eq(ray[0], eye)
	assert_almost_eq(ray[1].y, 0.0, 0.0001, "level at pitch 0, as the first-person view")
	var third := CombatRules.aim_ray(Vector3.ZERO, 1.0, 0.0, 0.0)
	assert_almost_eq(third[1].y, sin(DragonCamera.REST_PITCH), 0.0001, "third person: the camera's rest pitch")


func test_trunk_hit_meets_the_near_side() -> void:
	var ray: Array[Vector3] = [Vector3(0, 2, 0), Vector3(0, 0, -1)]
	assert_almost_eq(AimRules.trunk_hit(ray, Vector3(0, 0, -10), 0.5, 6.0), 9.5, 0.0001, "met 0.5 m before the axis")
	assert_eq(AimRules.trunk_hit(ray, Vector3(1, 0, -10), 0.5, 6.0), INF, "passes beside it")
	assert_eq(AimRules.trunk_hit(ray, Vector3(0, 0, 10), 0.5, 6.0), INF, "behind")
	assert_eq(AimRules.trunk_hit(ray, Vector3(0, 3, -10), 0.5, 6.0), INF, "under its foot")
	assert_eq(AimRules.trunk_hit(ray, Vector3(0, -5, -10), 0.5, 6.0), INF, "over its top")


func test_trunk_hit_sloping_ray_and_inside() -> void:
	var down: Array[Vector3] = [Vector3(0, 10, 0), Vector3(0, -1, -1).normalized()]
	var t := AimRules.trunk_hit(down, Vector3(0, 0, -8), 0.5, 6.0)
	assert_almost_eq(t, 7.5 * sqrt(2.0), 0.001, "a ray coming down meets the trunk's side")
	var inside: Array[Vector3] = [Vector3(0.1, 1, 0), Vector3(1, 0, 0)]
	assert_eq(AimRules.trunk_hit(inside, Vector3.ZERO, 0.5, 6.0), 0.0, "starting inside it")


func test_the_crosshair_finds_far_terrain_by_its_shape() -> void:
	# Ground at y = 0; from 20 m up looking 30° down it meets it at 40 m.
	var sdf := func(p: Vector3) -> float: return p.y
	var dir := Vector3(0.0, -sin(deg_to_rad(30.0)), -cos(deg_to_rad(30.0)))
	var ray: Array[Vector3] = [Vector3(0.0, 20.0, 0.0), dir]
	assert_almost_eq(AimRules.terrain_hit(ray, AimRules.FAR, sdf), 40.0, 0.1)
	var up: Array[Vector3] = [Vector3(0.0, 20.0, 0.0), Vector3(0.0, 0.2, -1.0).normalized()]
	assert_eq(AimRules.terrain_hit(up, AimRules.FAR, sdf), INF, "into the sky: nothing")
	var short: Array[Vector3] = [Vector3(0.0, 200.0, 0.0), dir]
	assert_eq(AimRules.terrain_hit(short, AimRules.FAR, sdf), INF, "the ground is further than FAR")
