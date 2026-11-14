extends GutTest
## WildBrain: rests at its lair, flies a round of its territory a few times
## a day, comes back and lands. Flown here by an NpcPilot over flat ground.
## See docs/design/npc_dragons.md, "Wild dragons".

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
