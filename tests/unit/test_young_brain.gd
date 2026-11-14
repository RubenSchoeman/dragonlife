extends GutTest
## YoungBrain: an egg lies still; a hatchling stays in the nest and eats
## when hungry; a juvenile follows its parent and goes home without one; a
## grown one leaves. Walked by an NpcPilot over flat ground.
## See docs/design/nesting.md, "Eggs, incubation and young".

const DT := 1.0 / 60.0
const NEST := Vector3(20.0, 0.0, 30.0)
const HOURS := 24.0 / 1200.0

var _brain: YoungBrain
var _pilot: NpcPilot
var _s: YoungSenses
var _stage: GrowthStageDef
var _eaten_ticks := 0
var _furthest := 0.0


func before_each() -> void:
	_set_stage(&"hatchling")
	_brain = YoungBrain.new(NEST, 3)
	_brain.state = YoungBrain.State.NEST
	_pilot.place(NEST + Vector3(0.5, 0.0, 0.0), 0.0, false)
	_s = YoungSenses.new()
	_eaten_ticks = 0
	_furthest = 0.0


func _set_stage(id: StringName) -> void:
	_stage = GrowthRules.by_id(id)
	var def := GrowthRules.grown_def(DragonDef.load_by_id(&"fire"), _stage)
	if _pilot == null:
		_pilot = NpcPilot.new(def, CreatureTerrain.new())
	_pilot.def = def


func _run(seconds: float, done: Callable = Callable(), hours_per_second: float = HOURS) -> float:
	var t := 0.0
	while t < seconds:
		_s.position = _pilot.position
		_s.yaw = _pilot.yaw
		_s.on_ground = _pilot.on_ground()
		_s.is_egg = _stage.is_egg
		_s.can_fly = _stage.can_fly
		_s.follows = _stage.follows_parent
		if _s.food_id != 0:
			_s.food_in_reach = _pilot.position.distance_to(_s.food_pos) < 1.2
		_brain.step(_s, DT, DT * hours_per_second, _stage)
		_pilot.step(_brain.target, _brain.fly, _brain.run, DT, _brain.face_yaw)
		if _brain.eat:
			_eaten_ticks += 1
			_brain.fed(0.01)
		_furthest = maxf(_furthest, _pilot.distance_to(NEST))
		t += DT
		if done.is_valid() and done.call():
			break
	return t


func test_an_egg_lies_still_and_does_not_hunger() -> void:
	_set_stage(&"egg")
	_brain.state = YoungBrain.State.EGG
	var at := _pilot.position
	_run(10.0, Callable(), 1.0)
	assert_eq(_brain.state, YoungBrain.State.EGG)
	assert_eq(_pilot.position, at, "it does not move")
	assert_eq(_brain.hunger, 0.0)


func test_a_hatchling_stays_in_the_nest() -> void:
	_run(60.0)
	assert_eq(_brain.state, YoungBrain.State.NEST)
	assert_lt(_furthest, YoungBrain.HOME_RANGE, "it wanders only a little (%.1f m)" % _furthest)
	assert_gt(_brain.hunger, 0.0, "and gets hungry")


func test_a_hungry_hatchling_eats_food_in_the_nest() -> void:
	_brain.hunger = 0.9
	_s.food_id = 5
	_s.food_pos = NEST + Vector3(-2.0, 0.0, 1.0)
	_run(20.0, func() -> bool: return _brain.hunger <= BroodRules.ENOUGH)
	assert_gt(_eaten_ticks, 0, "it went to the food and ate")
	assert_lt(_brain.hunger, 0.1)
	_s.food_id = 0
	_run(2.0)
	assert_eq(_brain.state, YoungBrain.State.NEST, "then back to the nest")


func test_a_fed_hatchling_leaves_food_alone() -> void:
	_brain.hunger = 0.1
	_s.food_id = 5
	_s.food_pos = NEST + Vector3(-2.0, 0.0, 1.0)
	_run(5.0)
	assert_eq(_eaten_ticks, 0)
	assert_ne(_brain.state, YoungBrain.State.EAT)


func test_a_hatchling_away_from_the_nest_walks_home() -> void:
	_pilot.place(NEST + Vector3(15.0, 0.0, 0.0), 0.0, false)
	_run(30.0, func() -> bool: return _brain.state == YoungBrain.State.NEST)
	assert_eq(_brain.state, YoungBrain.State.NEST)
	assert_lt(_pilot.distance_to(NEST), YoungBrain.HOME_RANGE)


func test_a_juvenile_follows_its_parent_and_goes_home_without_it() -> void:
	_set_stage(&"juvenile")
	_s.parent_id = 9
	_s.parent_pos = NEST + Vector3(30.0, 0.0, 0.0)
	_run(30.0, func() -> bool: return _pilot.distance_to(_s.parent_pos) < YoungBrain.FOLLOW_DISTANCE + 0.5)
	assert_eq(_brain.state, YoungBrain.State.FOLLOW)
	assert_lt(_pilot.distance_to(_s.parent_pos), YoungBrain.FOLLOW_DISTANCE + 0.5, "it caught up")
	_s.parent_id = 0
	_run(40.0, func() -> bool: return _brain.state == YoungBrain.State.NEST)
	assert_eq(_brain.state, YoungBrain.State.NEST, "parent gone: home again")


func test_a_juvenile_flies_after_a_flying_parent() -> void:
	_set_stage(&"juvenile")
	_s.parent_id = 9
	_s.parent_airborne = true
	_s.parent_pos = NEST + Vector3(60.0, 30.0, 0.0)
	_run(3.0)
	assert_true(_brain.fly, "it flies too")


func test_a_grown_one_leaves() -> void:
	_set_stage(&"adolescent")
	_s.leaves = true
	_run(60.0, func() -> bool: return _brain.state == YoungBrain.State.GONE)
	assert_eq(_brain.state, YoungBrain.State.GONE)
	assert_gt(_furthest, 200.0, "it flew far off")
