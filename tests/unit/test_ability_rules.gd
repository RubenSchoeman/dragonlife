extends GutTest
## AbilityRules and the ability content: aim, cone, costs, projectile arc.

const ABILITIES: Array[StringName] = [&"fire_breath", &"water_jet", &"frost_breath", &"rock_spit"]


func _ab(id: StringName) -> AbilityDef:
	return AbilityDef.load_by_id(id)


func test_every_species_has_a_known_ability() -> void:
	assert_eq(ContentRegistry.problems().size(), 0, "\n".join(ContentRegistry.problems()))
	for id in ABILITIES:
		assert_not_null(_ab(id), "%s is content" % id)
	assert_eq(DragonDef.load_by_id(&"fire").ability, &"fire_breath")
	assert_eq(DragonDef.load_by_id(&"water").ability, &"water_jet")
	assert_eq(DragonDef.load_by_id(&"ice").ability, &"frost_breath")
	assert_eq(DragonDef.load_by_id(&"earth").ability, &"rock_spit")
	assert_false(_ab(&"rock_spit").is_breath())
	assert_true(_ab(&"fire_breath").is_breath())
	var d := Dragon.new(DragonDef.load_by_id(&"water"))
	assert_eq(d.ability.id, &"water_jet", "a dragon gets its species' ability")
	assert_eq(d.ability.damage_per_second, _ab(&"water_jet").damage_per_second, "an adult's is unchanged")
	d.free()


func test_bar_refills_slowly_by_itself() -> void:
	var def := DragonDef.load_by_id(&"fire")
	var v := Vitals.new(def)
	v.energy.set_value(0.0)
	for i in 600:
		v.step(VitalsActivity.REST, WorldSettings.new(), 0.1)
	assert_almost_eq(v.energy.value, 12.0, 0.01, "0.2 a second: 12 in a minute")


func test_aim_follows_the_look_within_the_neck() -> void:
	var ahead := AbilityRules.aim(0.0, 0.0, 0.0)
	assert_almost_eq(ahead.distance_to(Vector3.FORWARD), 0.0, 0.001, "yaw 0 looks along -Z")
	var up := AbilityRules.aim(0.0, 0.0, 0.5)
	assert_almost_eq(up.y, sin(0.5), 0.001)
	assert_almost_eq(up.length(), 1.0, 0.001)
	var behind := AbilityRules.aim(0.0, PI, 0.0)
	assert_lt(behind.dot(Vector3.FORWARD), 0.3, "cannot breathe straight behind")
	assert_gt(behind.dot(Vector3.FORWARD), -0.01, "turned as far as the neck allows")
	var steep := AbilityRules.aim(0.0, 0.0, 1.5)
	assert_almost_eq(steep.y, sin(AbilityRules.AIM_PITCH_MAX), 0.001)


func test_mouth_is_up_and_in_front() -> void:
	var def := DragonDef.load_by_id(&"fire")
	var m := AbilityRules.mouth(def, Vector3.ZERO, 0.0)
	assert_lt(m.z, -def.body_length, "in front")
	assert_gt(m.y, def.leg_length, "above the back")
	var turned := AbilityRules.mouth(def, Vector3(10, 0, 0), PI * 0.5)
	assert_lt(turned.x, 10.0 - def.body_length, "turned left: the mouth is on -X")


func test_cone() -> void:
	var fire := _ab(&"fire_breath")
	var o := Vector3.ZERO
	var dir := Vector3.FORWARD
	assert_true(AbilityRules.in_cone(fire, o, dir, Vector3(0, 0, -10)))
	assert_false(AbilityRules.in_cone(fire, o, dir, Vector3(0, 0, -fire.reach - 1.0)), "out of reach")
	assert_true(AbilityRules.in_cone(fire, o, dir, Vector3(0, 0, -fire.reach - 0.5), 1.0), "a big body reaches in")
	assert_false(AbilityRules.in_cone(fire, o, dir, Vector3(0, 0, 5)), "not behind")
	var off := Vector3(sin(fire.cone_angle + 0.1), 0, -cos(fire.cone_angle + 0.1)) * 8.0
	assert_false(AbilityRules.in_cone(fire, o, dir, off), "outside the angle")
	assert_true(AbilityRules.in_cone(fire, o, dir, off, 1.5), "unless the body is wide enough")
	assert_true(AbilityRules.in_cone(fire, o, dir, Vector3(0.3, 0, 0), 0.5), "touching the mouth")
	var jet := _ab(&"water_jet")
	var side := Vector3(sin(0.25), 0, -cos(0.25)) * 10.0
	assert_true(AbilityRules.in_cone(fire, o, dir, side), "fire is wide")
	assert_false(AbilityRules.in_cone(jet, o, dir, side), "the water jet is narrow")


func test_costs_and_ratio() -> void:
	var fire := _ab(&"fire_breath")
	assert_almost_eq(AbilityRules.breath_cost(fire, 1.0, 1.0), 12.0, 0.001)
	assert_almost_eq(100.0 / AbilityRules.breath_cost(fire, 1.0, 1.0), 8.33, 0.01, "about 8 s from full")
	assert_eq(AbilityRules.breath_cost(fire, 1.0, 0.0), 0.0, "creative costs nothing")
	var spit := _ab(&"rock_spit")
	assert_true(AbilityRules.can_shoot(spit, 15.0, 1.0))
	assert_false(AbilityRules.can_shoot(spit, 14.9, 1.0))
	assert_true(AbilityRules.can_shoot(spit, 0.0, 0.0))
	assert_eq(AbilityRules.cooldown_ticks(spit, 60), 48)
	var shots := 0
	var energy := 100.0
	while AbilityRules.can_shoot(spit, energy, 1.0):
		energy -= spit.energy_per_use
		shots += 1
	assert_eq(shots, 6, "six shots from a full bar")


func test_projectile_arc() -> void:
	var spit := _ab(&"rock_spit")
	var dir := Vector3(0, sin(0.2), -cos(0.2))
	var pos := Vector3(0, 5, 0)
	var vel := AbilityRules.launch_velocity(spit, dir, Vector3(0, 0, -3))
	assert_almost_eq(vel.z, -spit.speed * cos(0.2) - 3.0, 0.001, "the dragon's own speed is added")
	var top := pos.y
	var dt := 1.0 / 60.0
	var t := 0.0
	while pos.y > 0.0 and t < 10.0:
		var s := AbilityRules.projectile_step(spit, pos, vel, dt)
		pos = s[0]
		vel = s[1]
		top = maxf(top, pos.y)
		t += dt
	# Ballistic: vertical speed v0 sin, gravity g, from 5 m up.
	var vy := spit.speed * sin(0.2)
	var flight := (vy + sqrt(vy * vy + 2.0 * spit.gravity * 5.0)) / spit.gravity
	assert_almost_eq(t, flight, 0.03, "lands when the formula says")
	assert_almost_eq(top, 5.0 + vy * vy / (2.0 * spit.gravity), 0.05, "and rises as high")
	assert_lt(pos.z, -60.0, "far enough to be useful")


func test_landing_point_on_flat_ground() -> void:
	var sdf := func(p: Vector3) -> float: return p.y - 2.0
	var hit := AbilityRules.landing_point(Vector3(0, 3, 0), Vector3(1, 1, 0), sdf, 10)
	assert_almost_eq(hit.y, 2.0, 0.01)
	assert_almost_eq(hit.x, 0.5, 0.01)


func test_creative_zeroes_ability_cost() -> void:
	var s := WorldSettings.new()
	assert_eq(s.effective().ability_cost, 1.0)
	s.creative = true
	assert_eq(s.effective().ability_cost, 0.0)
	assert_eq(s.set_text("ability_cost", "2"), "")
	s.creative = false
	assert_eq(s.effective().ability_cost, 2.0)


func test_lob_pitch_brings_a_shot_down_on_the_point() -> void:
	var rock := AbilityDef.new()
	rock.kind = &"projectile"
	rock.speed = 35.0
	rock.gravity = 12.0
	for to: Vector3 in [Vector3(0.0, 0.0, -20.0), Vector3(15.0, -2.0, -20.0), Vector3(-8.0, 3.0, 6.0)]:
		var pitch := AbilityRules.lob_pitch(rock, to)
		var flat := Vector2(to.x, to.z).length()
		var dir := Vector3(to.x / flat * cos(pitch), sin(pitch), to.z / flat * cos(pitch))
		var pos := Vector3.ZERO
		var vel := AbilityRules.launch_velocity(rock, dir, Vector3.ZERO)
		var nearest := INF
		for i in 240:
			var step := AbilityRules.projectile_step(rock, pos, vel, 1.0 / 60.0)
			pos = step[0]
			vel = step[1]
			nearest = minf(nearest, pos.distance_to(to))
		assert_lt(nearest, 1.2, "a shot at %s passes within %.2f m" % [to, nearest])


## A rapid ability (the splinter dragon's spike volley): the key held shoots
## again every cooldown; another ability only on the press.
func test_a_rapid_ability_repeats_while_held() -> void:
	var volley := _ab(&"spike_volley")
	assert_not_null(volley)
	assert_true(volley.rapid)
	assert_false(volley.is_breath())
	assert_eq(DragonDef.load_by_id(&"splinter").ability, &"spike_volley")
	var every := AbilityRules.cooldown_ticks(volley, 60)
	var shots := 0
	for held in 60:
		if AbilityRules.shot_due(volley, held, 60):
			shots += 1
	assert_eq(shots, ceili(60.0 / every), "a second held: one shot every %d ticks" % every)
	assert_gt(shots, 4, "rapid")
	var rock := _ab(&"rock_spit")
	shots = 0
	for held in 120:
		if AbilityRules.shot_due(rock, held, 60):
			shots += 1
	assert_eq(shots, 1, "rock spit: one shot per press")
	# A volley does about the damage of the other shot over the same time,
	# and a full bar lasts some seconds.
	var per_second := volley.damage / volley.cooldown
	assert_between(per_second, 30.0, 70.0, "damage a second")
	assert_between(100.0 / volley.energy_per_use * volley.cooldown, 3.0, 8.0, "seconds a full bar lasts")


## The server lets a rapid shot come a few ticks early (a client's repeats
## arrive unevenly) but the next is due that much later: the rate holds.
func test_the_server_keeps_a_volley_to_its_rate() -> void:
	var volley := _ab(&"spike_volley")
	var every := AbilityRules.cooldown_ticks(volley, 60)
	var ready := 0
	var shots := 0
	for tick in 600:
		# A cheating client asks every tick.
		if AbilityRules.shot_ready(volley, tick, ready):
			ready = AbilityRules.next_ready(volley, tick, ready, 60)
			shots += 1
	assert_almost_eq(float(shots), 600.0 / every, 2.0, "asking every tick gets no more than the rate")
	assert_true(AbilityRules.shot_ready(volley, 100, 100 + AbilityRules.RAPID_SLACK))
	assert_false(AbilityRules.shot_ready(volley, 100, 101 + AbilityRules.RAPID_SLACK))
	var rock := _ab(&"rock_spit")
	assert_false(AbilityRules.shot_ready(rock, 100, 101), "no slack for a single shot")
	assert_eq(AbilityRules.next_ready(rock, 100, 90, 60), 100 + AbilityRules.cooldown_ticks(rock, 60))


func test_spread_scatters_shots_inside_its_cone() -> void:
	var volley := _ab(&"spike_volley")
	var dir := Vector3(0.3, 0.2, -1.0).normalized()
	var widest := 0.0
	var seen := {}
	for shot in 200:
		var out := AbilityRules.spread_dir(volley, dir, shot)
		assert_almost_eq(out.length(), 1.0, 0.001)
		widest = maxf(widest, out.angle_to(dir))
		seen[out.snappedf(0.001)] = true
		if out.angle_to(dir) > volley.spread + 0.001:
			fail_test("shot %d strays %.3f rad" % [shot, out.angle_to(dir)])
			break
	assert_gt(widest, volley.spread * 0.7, "the cone is used")
	assert_gt(seen.size(), 100, "shots differ")
	assert_eq(AbilityRules.spread_dir(volley, dir, 7), AbilityRules.spread_dir(volley, dir, 7), "the same shot, the same aim")
	assert_eq(AbilityRules.spread_dir(_ab(&"rock_spit"), dir, 7), dir, "no spread: dead straight")
	assert_eq(AbilityRules.spread_dir(volley, Vector3.UP, 3).length(), 1.0, "straight up works")
