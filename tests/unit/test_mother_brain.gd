extends GutTest
## MotherBrain: comes home, guards, drives animals off, fetches food on a
## schedule, leaves when nobody needs her, fights a dragon her service
## names as a foe. Flown here by an NpcPilot over
## flat ground. See docs/design/life_cycle.md, "Mother".

const DT := 1.0 / 60.0
const NEST := Vector3(100.0, 0.0, -50.0)

var _brain: MotherBrain
var _pilot: NpcPilot
var _s: MotherSenses
var _deliveries := 0
var _furthest := 0.0


func before_each() -> void:
	_brain = MotherBrain.new(NEST, 5)
	_pilot = NpcPilot.new(DragonDef.load_by_id(&"fire"), CreatureTerrain.new())
	_pilot.place(_brain.away, 0.0, true)
	_s = MotherSenses.new()
	_s.young = 1
	_deliveries = 0
	_furthest = 0.0


## Runs brain and pilot until `done` returns true or `seconds` pass (at
## `hours_per_second` in-game hours a second); returns the seconds taken.
func _run(seconds: float, done: Callable = Callable(), hours_per_second: float = 24.0 / 1200.0) -> float:
	var t := 0.0
	while t < seconds:
		_s.position = _pilot.position
		_s.yaw = _pilot.yaw
		_s.on_ground = _pilot.on_ground()
		_brain.step(_s, DT, DT * hours_per_second)
		_pilot.step(_brain.target, _brain.fly, _brain.run, DT, _brain.face_yaw)
		if _brain.deliver:
			_deliveries += 1
		_furthest = maxf(_furthest, _pilot.distance_to(NEST))
		t += DT
		if done.is_valid() and done.call():
			break
	return t


func _is(state: int) -> Callable:
	return func() -> bool: return _brain.state == state


func test_post_and_far_point() -> void:
	assert_almost_eq(Vector2(_brain.post.x - NEST.x, _brain.post.z - NEST.z).length(), MotherBrain.POST_DISTANCE, 0.01)
	assert_almost_eq(Vector2(_brain.away.x - NEST.x, _brain.away.z - NEST.z).length(), MotherBrain.FORAGE_DISTANCE, 0.01)
	assert_almost_eq(_brain.away.y - NEST.y, MotherBrain.CRUISE_HEIGHT, 0.01)
	assert_eq(MotherBrain.new(NEST, 5).post, _brain.post, "the same seed gives the same post")


func test_flies_in_and_guards_eggs_without_foraging() -> void:
	assert_eq(_brain.state, MotherBrain.State.COME_HOME)
	var t := _run(90.0, _is(MotherBrain.State.GUARD))
	gut.p("home in %.1f s" % t)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "she lands and guards")
	assert_true(_pilot.on_ground())
	assert_lt(_pilot.distance_to(_brain.post), MotherBrain.POST_ARRIVE, "at her post")
	# Only eggs: nothing to feed, however long it takes.
	_run(30.0, Callable(), 1.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "eggs do not eat: she stays")
	assert_eq(_deliveries, 0)
	assert_false(is_nan(_brain.look_yaw), "she looks about")


func test_fetches_food_when_a_young_one_eats() -> void:
	_run(90.0, _is(MotherBrain.State.GUARD))
	_s.eaters = 1
	_run(1.0)
	assert_eq(_brain.state, MotherBrain.State.FORAGE_OUT, "the first trip is due at once")
	assert_true(_brain.fly)
	_run(60.0, _is(MotherBrain.State.FORAGE_WAIT))
	assert_eq(_brain.state, MotherBrain.State.FORAGE_WAIT)
	assert_false(_brain.carrying, "nothing yet")
	_run(MotherBrain.FORAGE_SECONDS + 1.0, _is(MotherBrain.State.COME_HOME))
	assert_true(_brain.carrying, "she has food")
	_run(90.0, _is(MotherBrain.State.DELIVER))
	assert_eq(_brain.state, MotherBrain.State.DELIVER)
	assert_eq(_deliveries, 0, "not put down before she faces the nest")
	_run(10.0, _is(MotherBrain.State.GUARD))
	assert_eq(_deliveries, 1, "the food goes down once")
	assert_false(_brain.carrying)
	assert_gt(_furthest, MotherBrain.FORAGE_DISTANCE - MotherBrain.FAR_ARRIVE - 1.0, "she went out of sight (%.0f m)" % _furthest)
	var to_nest := atan2(-(NEST.x - _pilot.position.x), -(NEST.z - _pilot.position.z))
	assert_lt(absf(angle_difference(_pilot.yaw, to_nest)), MotherBrain.FACE_TOLERANCE + 0.05, "facing the nest")
	assert_almost_eq(_brain.hours_until_feed(), MotherBrain.FEED_INTERVAL_HOURS, 0.1, "the next trip is an interval away")


func test_next_trip_after_the_interval_unless_food_is_left() -> void:
	_s.eaters = 1
	_s.hungry = 1
	_brain.carrying = true  # she came with food
	_run(90.0, _is(MotherBrain.State.GUARD))
	assert_eq(_deliveries, 1, "food she arrived with is delivered")
	# Two in-game hours: not yet.
	_run(2.0, Callable(), 1.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD)
	# Past three hours, but the last food still lies there.
	_s.food_waiting = true
	_run(2.0, Callable(), 1.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "she waits while food is left")
	_s.food_waiting = false
	_run(0.1)
	assert_eq(_brain.state, MotherBrain.State.FORAGE_OUT)
	_brain.state = MotherBrain.State.GUARD
	_brain.hours_since_feed = 0.0
	_brain.feed_now()
	_run(0.1)
	assert_eq(_brain.state, MotherBrain.State.FORAGE_OUT, "feed_now makes a trip due")


func test_after_the_first_meal_she_waits_for_hunger() -> void:
	_s.eaters = 1
	_s.hungry = 0
	_brain.carrying = true  # she came with food
	_run(90.0, _is(MotherBrain.State.GUARD))
	assert_eq(_deliveries, 1, "the first meal comes, hungry or not")
	_run(4.0, Callable(), 1.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "past the interval a full young one gets nothing more")
	_s.hungry = 1
	_run(0.1)
	assert_eq(_brain.state, MotherBrain.State.FORAGE_OUT, "a hungry one gets its next share")


func test_a_new_hatch_gets_its_first_meal_at_once() -> void:
	_s.eaters = 1
	_brain.carrying = true
	_run(90.0, _is(MotherBrain.State.GUARD))
	_run(4.0, Callable(), 1.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD)
	_s.eaters = 2  # a second egg hatched
	_run(0.1)
	assert_eq(_brain.state, MotherBrain.State.FORAGE_OUT, "a new mouth is fed at once")


func test_hungry_means_room_for_half_a_share() -> void:
	assert_false(MotherBrain.is_hungry(9.0, 20.0))
	assert_true(MotherBrain.is_hungry(10.0, 20.0))
	assert_true(MotherBrain.is_hungry(0.0, 0.0), "no share: always")


func test_drives_off_an_animal_and_returns() -> void:
	_run(90.0, _is(MotherBrain.State.GUARD))
	var wolf := NEST + Vector3(-14.0, 0.0, 9.0)
	_s.threat_id = 42
	_s.threat_pos = wolf
	var claws := 0
	var first_claw_at := INF
	var t := 0.0
	while t < 20.0:
		_s.threat_in_reach = _pilot.position.distance_to(wolf) <= 5.0
		t += _run(DT)
		assert_eq(_brain.state, MotherBrain.State.CHASE)
		if _brain.claw_target == 42:
			claws += 1
			first_claw_at = minf(first_claw_at, _pilot.position.distance_to(wolf))
			_s.claw_ready = false
	assert_true(_brain.run, "she runs at it")
	assert_eq(claws, 1, "one strike while the claw is not ready again")
	assert_lte(first_claw_at, 5.0, "struck within reach (%.1f m)" % first_claw_at)
	_s.threat_id = 0
	_s.threat_pos = Vector3.INF
	_run(30.0, _is(MotherBrain.State.GUARD))
	assert_eq(_brain.state, MotherBrain.State.GUARD)
	assert_lt(_pilot.distance_to(_brain.post), MotherBrain.POST_ARRIVE, "back at her post")
	assert_eq(_deliveries, 0)


func test_leaves_when_nobody_needs_her_and_comes_back_for_a_new_egg() -> void:
	_run(90.0, _is(MotherBrain.State.GUARD))
	_s.young = 0
	_run(3.0)
	assert_eq(_brain.state, MotherBrain.State.LEAVE)
	assert_false(_pilot.on_ground(), "she takes off")
	# A new egg before she is gone: back home.
	_s.young = 1
	_run(90.0, _is(MotherBrain.State.GUARD))
	assert_eq(_brain.state, MotherBrain.State.GUARD, "a new egg brings her back")
	_s.young = 0
	var t := _run(90.0, _is(MotherBrain.State.GONE))
	gut.p("gone in %.1f s" % t)
	assert_eq(_brain.state, MotherBrain.State.GONE)
	assert_gt(_pilot.distance_to(NEST), MotherBrain.FORAGE_DISTANCE - MotherBrain.FAR_ARRIVE - 1.0, "out of sight")
	_s.young = 1
	_run(1.0)
	assert_eq(_brain.state, MotherBrain.State.GONE, "gone is gone (the service brings a new mother)")


func test_gives_up_her_food_when_leaving() -> void:
	_s.eaters = 1
	_brain.carrying = true
	_run(1.0)
	_s.young = 0
	_s.eaters = 0
	_run(0.1)
	assert_eq(_brain.state, MotherBrain.State.LEAVE)
	assert_false(_brain.carrying)
	assert_eq(_deliveries, 0)


## Runs a fight with a dragon standing at `foe` (a ball of 2 m: claw
## within 4.5 m, teeth within 3.5 m of it). Returns [claws, bites, ticks
## with the ability].
func _fight(foe: Vector3, seconds: float, airborne: bool = false) -> Array[int]:
	var out: Array[int] = [0, 0, 0]
	_s.foe_id = 77
	_s.foe_pos = foe
	_s.foe_airborne = airborne
	var t := 0.0
	while t < seconds:
		var dist := _pilot.position.distance_to(foe)
		_s.foe_in_claw = dist <= 4.5
		_s.foe_in_bite = dist <= 3.5
		_s.foe_in_ability = dist <= 12.0
		_s.ability_ready = true
		t += _run(DT)
		out[0] += 1 if _brain.claw else 0
		out[1] += 1 if _brain.bite else 0
		out[2] += 1 if _brain.ability else 0
	return out


func test_fights_a_dragon_at_the_nest_and_goes_back_to_her_post() -> void:
	_run(90.0, _is(MotherBrain.State.GUARD))
	var foe := NEST + Vector3(20.0, 0.0, -12.0)
	var done := _fight(foe, 12.0)
	assert_eq(_brain.state, MotherBrain.State.FIGHT)
	assert_eq(_brain.foe, 77)
	assert_eq(_brain.fights, 1)
	assert_true(_pilot.on_ground(), "a dragon this near is run at")
	assert_lt(_pilot.position.distance_to(foe), 4.5, "she stands at it (%.1f m)" % _pilot.position.distance_to(foe))
	assert_gt(done[0], 2, "claw strikes (%d)" % done[0])
	assert_gt(done[1], 2, "and bites (%d)" % done[1])
	assert_lte(absi(done[0] - done[1]), 1, "in turn")
	assert_lt(done[0] + done[1], int(12.0 / StrikeTurn.PAUSE) + 2, "with a pause between strikes")
	assert_gt(done[2], 0, "her ability when it reaches")
	assert_eq(_brain.claw_target, 0, "no animal is meant")
	# It is dead or gone.
	_s.foe_id = 0
	_run(0.1)
	assert_ne(_brain.state, MotherBrain.State.FIGHT)
	assert_false(_brain.claw or _brain.bite or _brain.ability)
	_run(30.0, _is(MotherBrain.State.GUARD))
	assert_eq(_brain.state, MotherBrain.State.GUARD, "back on guard")
	assert_lt(_pilot.distance_to(_brain.post), MotherBrain.POST_ARRIVE, "at her post")


func test_a_dragon_comes_before_an_animal_and_before_food() -> void:
	_s.eaters = 1
	_brain.carrying = true
	_run(2.0)
	_s.threat_id = 42
	_s.threat_pos = NEST + Vector3(-10.0, 0.0, 0.0)
	_fight(NEST + Vector3(15.0, 0.0, 0.0), 1.0)
	assert_eq(_brain.state, MotherBrain.State.FIGHT, "the dragon first")
	assert_false(_brain.carrying, "what she carried is dropped")
	assert_eq(_deliveries, 0)


func test_flies_at_a_dragon_in_the_air_and_at_one_far_off() -> void:
	_run(90.0, _is(MotherBrain.State.GUARD))
	_fight(NEST + Vector3(10.0, 30.0, 10.0), 3.0, true)
	assert_true(_brain.fly, "one in the air is flown at")
	assert_false(_pilot.on_ground())
	_s.foe_id = 0
	_run(60.0, _is(MotherBrain.State.GUARD))
	# One that hurt her from afar (her service says so): she flies there.
	var far := NEST + Vector3(150.0, 0.0, 0.0)
	_fight(far, 1.0)
	assert_true(_brain.fly, "further than %d m she takes off" % int(MotherBrain.FLY_RANGE))
	_fight(far, 40.0)
	assert_lt(_pilot.position.distance_to(far), 6.0, "and lands at it (%.1f m)" % _pilot.position.distance_to(far))


func test_fights_back_with_no_young_left_then_leaves() -> void:
	_run(90.0, _is(MotherBrain.State.GUARD))
	_s.young = 0
	_run(1.0)
	assert_eq(_brain.state, MotherBrain.State.LEAVE)
	_fight(_pilot.position + Vector3(8.0, 0.0, 0.0), 2.0)
	assert_eq(_brain.state, MotherBrain.State.FIGHT, "hurt on her way out she turns on it")
	_s.foe_id = 0
	_run(0.5)
	assert_eq(_brain.state, MotherBrain.State.LEAVE, "then she goes on leaving")


# --- A resident guardian: the mate (docs/design/nesting.md, "The mate") ---

func test_a_mate_stays_at_the_nest_with_no_young() -> void:
	_brain.resident = true
	_s.young = 0
	_run(90.0, _is(MotherBrain.State.GUARD))
	assert_eq(_brain.state, MotherBrain.State.GUARD, "it comes home and guards")
	_run(30.0, Callable(), 1.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "with no young it stays (a mother would leave)")
	assert_eq(_deliveries, 0, "nobody to feed")


func test_a_mate_fetches_food_when_asked() -> void:
	_brain.resident = true
	_s.young = 0
	_run(90.0, _is(MotherBrain.State.GUARD))
	_brain.fetch_now()
	_run(1.0)
	assert_eq(_brain.state, MotherBrain.State.FORAGE_OUT, "it flies out")
	_run(200.0, func() -> bool: return _deliveries > 0)
	assert_eq(_deliveries, 1, "and brings food home")
	_run(5.0, Callable(), 1.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "then guards again, no second trip")


func test_a_mate_follows_a_new_nest() -> void:
	_brain.resident = true
	_s.young = 0
	_run(90.0, _is(MotherBrain.State.GUARD))
	var off := _brain.post - NEST
	var new_nest := NEST + Vector3(60.0, 0.0, 20.0)
	_brain.move_nest(new_nest)
	assert_eq(_brain.nest, new_nest)
	assert_eq(_brain.post - new_nest, off, "its post keeps its side of the nest")
	assert_eq(_brain.state, MotherBrain.State.COME_HOME)
	_run(90.0, _is(MotherBrain.State.GUARD))
	assert_lt(_pilot.distance_to(_brain.post), MotherBrain.POST_ARRIVE, "at its new post")


func test_a_brooding_mate_sits_on_the_eggs_and_goes_back_to_its_post() -> void:
	_brain.resident = true
	_s.young = 1
	_run(90.0, _is(MotherBrain.State.GUARD))
	assert_gt(_pilot.distance_to(NEST), MotherBrain.POST_DISTANCE - 1.0, "at its post first")
	_brain.brood = true
	_run(30.0, func() -> bool: return _brain.state == MotherBrain.State.GUARD and _pilot.distance_to(NEST) < 2.6)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "it guards from the nest")
	assert_lt(_pilot.distance_to(NEST), MotherBrain.BROOD_DISTANCE + MotherBrain.POST_ARRIVE + 0.1, "on the eggs (%.1f m)" % _pilot.distance_to(NEST))
	assert_lt(_pilot.distance_to(NEST) + 0.7, BroodRules.WARM_RANGE, "near enough to keep them warm")
	_run(5.0)
	assert_eq(_brain.state, MotherBrain.State.GUARD, "it stays there")
	_brain.brood = false
	_run(30.0, func() -> bool: return _brain.state == MotherBrain.State.GUARD and _pilot.distance_to(NEST) > 4.0)
	assert_gt(_pilot.distance_to(NEST), 4.0, "not brooding, back at its post")
