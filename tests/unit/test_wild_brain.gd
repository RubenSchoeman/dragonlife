extends GutTest
## WildBrain: rests at its lair, flies a round of its territory a few times
## a day, comes back and lands; hungry, it hunts an animal down and eats
## it, or eats a corpse it finds; thirsty, it goes to the water and drinks.
## Flown here by an NpcPilot over flat ground.
## See docs/design/npc_dragons.md, "Wild dragons" and "Hunting and eating".

const DT := 1.0 / 60.0
const LAIR := Vector3(300.0, 0.0, -120.0)
## In-game hours a real second (a day of 1200 s).
const HOURS := 24.0 / 1200.0

var _brain: WildBrain
var _pilot: NpcPilot
var _s: WildSenses
var _furthest := 0.0
var _nearest := INF
var _highest := 0.0
var _swept := 0.0


func before_each() -> void:
	_start(true)


func _start(can_fly: bool) -> void:
	_brain = WildBrain.new(LAIR, 11, can_fly)
	_pilot = NpcPilot.new(DragonDef.load_by_id(&"fire"), CreatureTerrain.new())
	_pilot.place(LAIR, 0.0, false)
	_s = WildSenses.new()
	# Fed and watered unless a test says otherwise.
	_brain.hunger = 0.0
	_brain.thirst = 0.0
	_furthest = 0.0
	_nearest = INF
	_highest = 0.0
	_swept = 0.0


## Runs brain and pilot until `done` returns true or `seconds` pass;
## returns the seconds taken. While it patrols, measures how far out and
## how high it goes and the angle it sweeps round the lair.
func _run(seconds: float, done: Callable = Callable(), hours_per_second: float = HOURS) -> float:
	var t := 0.0
	var last_angle := NAN
	while t < seconds:
		_s.position = _pilot.position
		_s.yaw = _pilot.yaw
		_s.on_ground = _pilot.on_ground()
		_brain.step(_s, DT, DT * hours_per_second)
		_pilot.step(_brain.target, _brain.fly, _brain.run, DT, _brain.face_yaw)
		var out := _pilot.distance_to(LAIR)
		_furthest = maxf(_furthest, out)
		_highest = maxf(_highest, _pilot.position.y - LAIR.y)
		if _brain.state == WildBrain.State.PATROL and (out > _brain.patrol_radius() * 0.9 or not is_nan(last_angle)):
			# On the circle (after the leg out to it).
			_nearest = minf(_nearest, out)
			var angle := atan2(_pilot.position.z - LAIR.z, _pilot.position.x - LAIR.x)
			if not is_nan(last_angle):
				_swept += angle_difference(last_angle, angle)
			last_angle = angle
		t += DT
		if done.is_valid() and done.call():
			break
	return t


func _is(state: int) -> Callable:
	return func() -> bool: return _brain.state == state


func test_rests_at_the_lair_looking_about() -> void:
	_brain.hours_to_patrol = 5.0
	var looks := {}
	_run(30.0, func() -> bool:
		looks[_brain.look_yaw] = true
		return false)
	assert_eq(_brain.state, WildBrain.State.REST)
	assert_eq(_brain.target, Vector3.INF, "no order to move")
	assert_lt(_furthest, 0.1, "it stays put (%.2f m)" % _furthest)
	assert_gt(looks.size(), 2, "its head turns now and then")
	assert_almost_eq(_brain.hours_to_patrol, 5.0 - 30.0 * HOURS, 0.01, "the rest runs down in in-game hours")


func test_first_round_comes_within_a_rest() -> void:
	var seen := {}
	for i in 20:
		var b := WildBrain.new(LAIR, i)
		assert_between(b.hours_to_patrol, 0.0, WildBrain.REST_HOURS_MAX)
		seen[snappedf(b.hours_to_patrol, 0.1)] = true
	assert_gt(seen.size(), 10, "not all at the same time")
	assert_eq(WildBrain.new(LAIR, 3).hours_to_patrol, WildBrain.new(LAIR, 3).hours_to_patrol, "the same seed, the same dragon")


func test_patrol_is_a_flown_circle_and_ends_at_the_lair() -> void:
	_brain.patrol_now()
	_run(1.0)
	assert_eq(_brain.state, WildBrain.State.PATROL)
	assert_true(_brain.fly, "it flies")
	assert_eq(_pilot.mode, DragonMode.AIR, "it has taken off")
	var out := _run(300.0, _is(WildBrain.State.RETURN))
	assert_eq(_brain.state, WildBrain.State.RETURN, "the round ends")
	gut.p("round flown in %.0f s: %.0f..%.0f m out, %.0f m up, %.0f degrees round" % [out, _nearest, _furthest, _highest, rad_to_deg(_swept)])
	assert_between(_furthest, WildBrain.PATROL_RADIUS - 25.0, WildBrain.PATROL_RADIUS + 40.0, "about the patrol radius out")
	assert_gt(_nearest, WildBrain.PATROL_RADIUS * 0.7, "it keeps to the circle")
	assert_between(_highest, WildBrain.PATROL_HEIGHT - 5.0, WildBrain.PATROL_HEIGHT + 10.0, "at the patrol height")
	assert_gt(absf(_swept), TAU * 0.9, "all the way round")
	var back := _run(120.0, _is(WildBrain.State.REST))
	gut.p("back and landed in %.0f s" % back)
	assert_eq(_brain.state, WildBrain.State.REST, "it comes back")
	assert_true(_pilot.on_ground(), "and has landed")
	assert_lt(_pilot.distance_to(LAIR), WildBrain.LAIR_ARRIVE, "at its lair (%.1f m)" % _pilot.distance_to(LAIR))
	assert_eq(_brain.patrols, 1)
	assert_between(_brain.hours_to_patrol, WildBrain.REST_HOURS_MIN, WildBrain.REST_HOURS_MAX, "then it rests for hours")


func test_patrols_a_few_times_a_day() -> void:
	_run(2.0 * 1200.0)
	gut.p("%d rounds in two in-game days" % _brain.patrols)
	assert_between(_brain.patrols, 4, 10)


func test_rounds_differ() -> void:
	var starts := {}
	for i in 6:
		_brain.patrol_now()
		_brain.state = WildBrain.State.REST
		_s.position = LAIR
		_brain.step(_s, DT, 0.0)
		starts[_brain.patrol_point(0)] = true
		assert_almost_eq(Territories.flat(_brain.patrol_point(0), LAIR), WildBrain.PATROL_RADIUS, 0.01)
		assert_eq(_brain.patrol_point(0), _brain.patrol_point(WildBrain.PATROL_POINTS), "the last leg closes the circle")
	assert_gt(starts.size(), 4, "each round starts somewhere else")


func test_one_that_cannot_fly_walks_a_small_round() -> void:
	_start(false)
	_brain.patrol_now()
	var t := _run(400.0, func() -> bool: return _brain.patrols == 1)
	gut.p("walked round in %.0f s, %.0f m out" % [t, _furthest])
	assert_eq(_brain.patrols, 1, "it gets round and home")
	assert_eq(_highest, 0.0, "on foot all the way")
	assert_between(_furthest, WildBrain.WALK_RADIUS - 3.0, WildBrain.WALK_RADIUS + 3.0)


func test_shoved_away_while_resting_it_walks_home() -> void:
	_brain.hours_to_patrol = 5.0
	_pilot.place(LAIR + Vector3(15.0, 0.0, 0.0), 0.0, false)
	_run(20.0, func() -> bool: return _pilot.distance_to(LAIR) < 1.0)
	assert_lt(_pilot.distance_to(LAIR), 1.0)
	assert_eq(_brain.state, WildBrain.State.REST)
	assert_eq(_highest, 0.0, "on foot")


# --- Hunting, eating, drinking ------------------------------------------------

## One tick of brain and pilot.
func _tick() -> void:
	_s.position = _pilot.position
	_s.yaw = _pilot.yaw
	_s.on_ground = _pilot.on_ground()
	_brain.step(_s, DT, DT * HOURS)
	_pilot.step(_brain.target, _brain.fly, _brain.run, DT, _brain.face_yaw)
	_highest = maxf(_highest, _pilot.position.y - LAIR.y)


## Whether the pilot's lowered mouth reaches food at `at` (the players' rule).
func _mouth_reaches(at: Vector3) -> bool:
	return FeedRules.food_in_reach(FeedRules.mouth(_pilot.def, _pilot.position, _pilot.yaw), at)


## Lets it eat a corpse of `food` points at `at` (item 7) for up to
## `seconds`; returns the food points eaten.
func _serve(at: Vector3, food: float, seconds: float) -> float:
	var left := food
	var t := 0.0
	while t < seconds and _brain.state == WildBrain.State.EAT:
		_s.food_id = 7 if left > 0.0 else 0
		_s.food_pos = at if left > 0.0 else Vector3.INF
		_s.food_stand = _pilot.def.body_length * 0.5 + _pilot.def.neck_length * 0.8
		_s.food_in_reach = left > 0.0 and _mouth_reaches(at)
		_tick()
		if _brain.eat:
			var bite := minf(_pilot.def.eat_rate * DT, left)
			left -= bite
			_brain.fed(bite / 100.0)
		t += DT
	_s.food_id = 0
	return food - left


func test_hunger_and_thirst_come_by_the_clock() -> void:
	_brain.hours_to_patrol = 1000.0
	assert_false(_brain.is_hungry())
	_run(100.0, Callable(), WildBrain.HUNGER_HOURS * WildBrain.HUNGRY_AT / 100.0 * 0.9)
	assert_false(_brain.is_hungry(), "not hungry yet after %.0f h" % (WildBrain.HUNGER_HOURS * WildBrain.HUNGRY_AT * 0.9))
	assert_true(_brain.is_thirsty(), "but thirsty (thirst %.2f)" % _brain.thirst)
	_run(100.0, Callable(), WildBrain.HUNGER_HOURS * WildBrain.HUNGRY_AT / 100.0 * 0.2)
	assert_true(_brain.is_hungry(), "hungry after %.0f h" % (WildBrain.HUNGER_HOURS * WildBrain.HUNGRY_AT * 1.1))
	assert_eq(_brain.state, WildBrain.State.REST, "with nothing to eat or drink in sight it stays at home")
	_run(100.0, Callable(), 10.0)
	assert_eq(_brain.hunger, 1.0, "hunger stops at an empty stomach (it never starves)")
	var fresh := {}
	for i in 20:
		var b := WildBrain.new(LAIR, i)
		assert_between(b.hunger, 0.0, 0.7)
		assert_between(b.thirst, 0.0, 0.7)
		fresh[b.is_hungry()] = true
	assert_eq(fresh.size(), 2, "met for the first time some are hungry and some are not")


func test_fed_it_takes_no_notice_of_animals_or_corpses() -> void:
	_brain.hours_to_patrol = 1000.0
	_s.prey_id = 3
	_s.prey_pos = LAIR + Vector3(30.0, 0.0, 0.0)
	_s.food_id = 7
	_s.food_pos = LAIR + Vector3(0.0, 0.0, 20.0)
	_s.water = LAIR + Vector3(100.0, 0.0, 0.0)
	_run(20.0)
	assert_eq(_brain.state, WildBrain.State.REST)
	assert_false(_brain.wants_food())
	assert_lt(_furthest, 0.1)


func test_hungry_it_runs_an_animal_down_and_eats_it() -> void:
	_brain.hours_to_patrol = 1000.0
	_brain.hungry_now()
	assert_true(_brain.wants_food())
	# A deer 150 m off: it runs when the dragon is within 45 m, 11 m/s for
	# 12 s, then walks 6 s (tired); three strikes kill it.
	var deer := LAIR + Vector3(150.0, 0.0, 40.0)
	var health := 3
	var fleeing := 0.0
	var claw_wait := 0.0
	var bite_wait := 0.0
	var strikes := 0
	var t := 0.0
	while t < WildBrain.HUNT_SECONDS and health > 0:
		var gap := Vector3(deer.x - _pilot.position.x, 0.0, deer.z - _pilot.position.z)
		if gap.length() < 45.0:
			fleeing = fmod(fleeing + DT, 18.0)
			deer += gap.normalized() * (11.0 if fleeing < 12.0 else 2.1) * DT
		var facing := absf(angle_difference(_pilot.yaw, atan2(-gap.x, -gap.z))) < 1.0
		_s.prey_id = 3
		_s.prey_pos = deer
		_s.prey_in_claw = facing and _pilot.position.distance_to(deer) < 4.5
		_s.prey_in_bite = facing and absf(_pilot.position.distance_to(deer) - 3.0) < 2.5
		claw_wait -= DT
		bite_wait -= DT
		_s.claw_ready = claw_wait <= 0.0
		_s.bite_ready = bite_wait <= 0.0
		_tick()
		if t < 0.1:
			assert_eq(_brain.state, WildBrain.State.HUNT, "it goes for the animal at once")
		if _brain.claw or _brain.bite:
			assert_true(_s.claw_ready if _brain.claw else _s.bite_ready, "only when the claw or the teeth are ready")
			assert_false(_brain.claw and _brain.bite, "one strike at a time")
			strikes += 1
			health -= 1
			if _brain.claw:
				claw_wait = 0.6
			else:
				bite_wait = 0.4
		t += DT
	gut.p("deer killed after %.0f s and %d strikes, %.0f m from the lair; flew up to %.0f m" % [t, strikes, _pilot.distance_to(LAIR), _highest])
	assert_eq(health, 0, "it kills the deer within a hunt's time")
	assert_gt(_highest, 5.0, "it flew there")
	assert_true(_pilot.on_ground() or _highest > 0.0)
	assert_eq(_brain.hunts, 1)
	# The body lies where it fell.
	_s.prey_id = 0
	_s.prey_pos = Vector3.INF
	_s.food_id = 7
	_s.food_pos = deer
	_tick()
	assert_eq(_brain.state, WildBrain.State.EAT, "the kill is the meal")
	var ate := _serve(deer, 60.0, 30.0)
	assert_almost_eq(ate, 60.0, 0.01, "it eats the whole deer")
	assert_almost_eq(_brain.hunger, 0.4, 0.01, "and is that much less hungry")
	assert_eq(_brain.meals, 1)
	assert_ne(_brain.state, WildBrain.State.EAT)
	_run(120.0, _is(WildBrain.State.REST))
	assert_eq(_brain.state, WildBrain.State.REST, "then it goes home")
	assert_lt(_pilot.distance_to(LAIR), WildBrain.LAIR_ARRIVE)
	assert_eq(_brain.patrols, 0, "a hunt is not a round of the territory")


func test_it_stops_eating_when_full() -> void:
	_brain.hours_to_patrol = 1000.0
	_brain.hunger = 0.6
	var body := LAIR + Vector3(25.0, 0.0, -10.0)
	_s.food_id = 7
	_s.food_pos = body
	_tick()
	assert_eq(_brain.state, WildBrain.State.EAT, "hungry, it goes to a corpse it knows of")
	var ate := _serve(body, 360.0, 60.0)
	assert_almost_eq(ate, 60.0, 3.0, "it eats its fill of a dead dragon (%.0f of 360)" % ate)
	assert_lt(_brain.hunger, WildBrain.ENOUGH + 0.01)
	assert_eq(_brain.meals, 1)
	assert_eq(_highest, 0.0, "25 m is walked")


func test_standing_on_the_food_it_steps_back_to_eat() -> void:
	_brain.hours_to_patrol = 1000.0
	_brain.hunger = 0.6
	_s.food_id = 7
	_s.food_pos = LAIR
	assert_false(_mouth_reaches(LAIR), "the mouth is ahead of the body")
	_tick()
	var ate := _serve(LAIR, 30.0, 20.0)
	assert_almost_eq(ate, 30.0, 0.01, "it gets its mouth to it")


func test_food_it_cannot_reach_from_one_side_is_tried_from_another() -> void:
	_brain.hours_to_patrol = 1000.0
	_brain.hunger = 0.6
	# A body on a steep slope: the mouth reaches it only from the south.
	var body := LAIR + Vector3(-30.0, 0.0, 0.0)
	_s.food_id = 7
	_s.food_pos = body
	_s.food_stand = _pilot.def.body_length * 0.5 + _pilot.def.neck_length * 0.8
	var t := 0.0
	var ate := 0.0
	var from_east := false
	while t < WildBrain.EAT_GIVE_UP_SECONDS and ate < 1.0:
		_s.food_in_reach = _mouth_reaches(body) and _pilot.position.z > body.z + 2.0
		from_east = from_east or (_mouth_reaches(body) and _pilot.position.x > body.x + 2.0)
		_tick()
		if _brain.eat:
			ate += DT
		t += DT
	gut.p("eating after %.1f s" % t)
	assert_true(from_east, "it first stands on the side it came from")
	assert_gte(ate, 1.0, "then goes round and eats (%s)" % _brain.state_name())


func test_food_carried_off_before_it_ate_it_waits_an_hour() -> void:
	_brain.hours_to_patrol = 1000.0
	_brain.hungry_now()
	_s.food_id = 7
	_s.food_pos = LAIR + Vector3(40.0, 0.0, 0.0)
	_tick()
	assert_eq(_brain.state, WildBrain.State.EAT)
	_s.food_id = 0
	_s.food_pos = Vector3.INF
	_tick()
	assert_ne(_brain.state, WildBrain.State.EAT)
	assert_false(_brain.is_hungry(), "it does not try again at once")
	assert_eq(_brain.meals, 0)
	_run(WildBrain.RETRY_HOURS * 1.1 / HOURS, _is(WildBrain.State.HUNT))
	assert_true(_brain.is_hungry(), "some in-game hours later it does")


func test_a_hunt_that_fails_is_given_up() -> void:
	_brain.hours_to_patrol = 1000.0
	_brain.hungry_now()
	_s.prey_id = 3
	var t := 0.0
	while t < WildBrain.HUNT_SECONDS + 5.0 and _brain.state != WildBrain.State.RETURN:
		# Always 60 m ahead of it.
		_s.prey_pos = _pilot.position + Vector3(60.0, 0.0, 0.0)
		_tick()
		t += DT
	assert_almost_eq(t, WildBrain.HUNT_SECONDS, 1.0, "after a hunt's time")
	assert_eq(_brain.state, WildBrain.State.RETURN, "it goes home")
	assert_false(_brain.is_hungry(), "and does not hunt again at once")
	_s.prey_pos = _pilot.position + Vector3(60.0, 0.0, 0.0)
	_run(WildBrain.RETRY_HOURS * 0.9 / HOURS)
	assert_eq(_brain.state, WildBrain.State.REST, "with the animal still in sight it goes home and rests (%s)" % _brain.state_name())
	assert_lt(_pilot.distance_to(LAIR), WildBrain.LAIR_ARRIVE)
	_run(WildBrain.RETRY_HOURS * 0.2 / HOURS)
	assert_eq(_brain.state, WildBrain.State.HUNT, "and tries again some hours later")
	assert_eq(_brain.hunts, 2)


func test_thirsty_it_goes_to_the_water_drinks_and_comes_home() -> void:
	_brain.hours_to_patrol = 1000.0
	var water := LAIR + Vector3(-260.0, 0.0, 150.0)
	_brain.thirsty_now()
	_tick()
	assert_eq(_brain.state, WildBrain.State.REST, "no water known: it stays")
	_s.water = water
	var t := 0.0
	var drank := 0.0
	var drank_at := INF
	while t < 200.0 and (_brain.state != WildBrain.State.RETURN or drank == 0.0):
		_s.can_drink = _brain.state == WildBrain.State.DRINK and absf(angle_difference(_pilot.yaw, atan2(260.0, -150.0))) < 0.5
		_tick()
		if _brain.drink:
			assert_true(_brain.head_down)
			drank += DT
			drank_at = minf(drank_at, _pilot.distance_to(water))
			_brain.watered(_pilot.def.drink_rate * DT / 100.0)
		t += DT
	gut.p("at the water and done in %.0f s; drank %.1f s, %.1f m from the place" % [t, drank, drank_at])
	assert_gt(_highest, 10.0, "it flew there")
	assert_lt(drank_at, WildBrain.WATER_ARRIVE, "it drinks at its drinking place")
	assert_lt(_brain.thirst, WildBrain.ENOUGH + 0.01, "until it has had enough")
	assert_almost_eq(drank, 100.0 / _pilot.def.drink_rate, 0.2, "at a dragon's drinking speed")
	assert_eq(_brain.drinks, 1)
	_s.can_drink = false
	_run(200.0, _is(WildBrain.State.REST))
	assert_eq(_brain.state, WildBrain.State.REST, "then home")
	assert_lt(_pilot.distance_to(LAIR), WildBrain.LAIR_ARRIVE)


func test_water_it_cannot_drink_at_is_given_up() -> void:
	_brain.hours_to_patrol = 1000.0
	_brain.thirsty_now()
	_s.water = LAIR + Vector3(20.0, 0.0, 0.0)
	_run(60.0, _is(WildBrain.State.DRINK))
	assert_eq(_brain.state, WildBrain.State.DRINK)
	var t := _run(60.0, _is(WildBrain.State.RETURN))
	assert_almost_eq(t, WildBrain.WATER_GIVE_UP_SECONDS, 0.5)
	assert_false(_brain.is_thirsty(), "it tries again later")
	assert_eq(_brain.drinks, 0)

