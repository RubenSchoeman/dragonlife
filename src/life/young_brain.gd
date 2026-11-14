class_name YoungBrain
extends RefCounted
## What a young dragon of a player's nest does (an NPC; BroodService runs
## it): plain state machine, no nodes. An egg lies still. A hatchling
## stays in the nest, wandering a little, and eats the food it likes that
## lies there when it is hungry. A juvenile (its stage `follows_parent`)
## follows its parent when the parent is near, else stays at home; it too
## eats at the nest. An adolescent (`leaves_nest`) leaves for good. Each
## tick `step()` reads YoungSenses and sets the order for its NpcPilot
## (`target`, `fly`, `run`, `face_yaw`) and whether it eats (`eat`).
## Its hunger (0 full .. 1 empty) rises here; BroodService lowers it as it
## eats. See docs/design/nesting.md, "Eggs, incubation and young".

enum State { EGG, NEST, EAT, FOLLOW, HOME, LEAVE, GONE }

const STATE_NAMES: Array[String] = ["an egg", "in the nest", "eating", "following its parent", "going home", "leaving", "gone"]
## It wanders this far from the nest's middle (m).
const NEST_WANDER := 1.8
## Further than this from the middle it goes home.
const HOME_RANGE := 3.5
## It keeps about this far from the parent it follows (m), and runs to
## catch up beyond the second.
const FOLLOW_DISTANCE := 5.0
const FOLLOW_RUN := 12.0
## Further than this from the nest a flying young dragon flies home (m).
const FLY_HOME := 40.0
## Leaving, it flies this far away before it is gone (m).
const LEAVE_DISTANCE := 300.0
const LEAVE_HEIGHT := 40.0
const LEAVE_ARRIVE := 30.0
## Seconds between new spots while it wanders in the nest.
const WANDER_SECONDS := 5.0

var nest := Vector3.ZERO
var state: int = State.EGG
var hunger := 0.0
## Its order this tick.
var target := Vector3.INF
var fly := false
var run := false
var face_yaw := NAN
var look_yaw := NAN
var head_down := false
## It eats the food in reach this tick.
var eat := false
var away := Vector3.ZERO

var _rng := RandomNumberGenerator.new()
var _wander := Vector3.INF
var _wander_in := 0.0


func _init(p_nest: Vector3 = Vector3.ZERO, p_seed: int = 0) -> void:
	nest = p_nest
	_rng.seed = p_seed
	var a := _rng.randf() * TAU
	away = nest + Vector3(cos(a) * LEAVE_DISTANCE, LEAVE_HEIGHT, sin(a) * LEAVE_DISTANCE)


func state_name() -> String:
	return STATE_NAMES[state]


func is_hungry() -> bool:
	return hunger >= BroodRules.HUNGRY_AT


## It ate this share of a full stomach (its service says so).
func fed(share: float) -> void:
	hunger = maxf(hunger - share, 0.0)


## One tick: `delta` real seconds, `hours` in-game hours, `stage` its stage.
func step(s: YoungSenses, delta: float, hours: float, stage: GrowthStageDef) -> void:
	target = Vector3.INF
	fly = false
	run = false
	face_yaw = NAN
	look_yaw = NAN
	head_down = false
	eat = false
	if s.is_egg:
		state = State.EGG
		return
	hunger = BroodRules.hunger_step(hunger, hours, stage)
	if state == State.EGG:
		state = State.NEST
	if s.leaves and state != State.GONE:
		state = State.LEAVE
	match state:
		State.LEAVE:
			_go(away, s.can_fly)
			if _flat(s.position, away) < LEAVE_ARRIVE or not s.can_fly:
				state = State.GONE
			return
		State.GONE:
			return
	if state == State.EAT:
		if s.food_id == 0 or hunger <= BroodRules.ENOUGH:
			state = State.NEST
		else:
			_eat(s)
			return
	elif is_hungry() and s.food_id != 0:
		state = State.EAT
		_eat(s)
		return
	if s.follows and s.parent_id != 0:
		state = State.FOLLOW
		_follow(s)
		return
	var from_nest := _flat(s.position, nest)
	if state == State.FOLLOW or from_nest > HOME_RANGE:
		state = State.HOME
	if state == State.HOME:
		_go(nest, s.can_fly and (from_nest > FLY_HOME or not s.on_ground))
		if from_nest <= NEST_WANDER and s.on_ground:
			state = State.NEST
		return
	_nest(s, delta)


func _eat(s: YoungSenses) -> void:
	face_yaw = atan2(-(s.food_pos.x - s.position.x), -(s.food_pos.z - s.position.z))
	look_yaw = face_yaw
	if s.food_in_reach:
		head_down = true
		eat = true
	else:
		_go(s.food_pos, s.can_fly and (_flat(s.position, s.food_pos) > FLY_HOME or not s.on_ground))


func _follow(s: YoungSenses) -> void:
	var dist := _flat(s.position, s.parent_pos)
	look_yaw = atan2(-(s.parent_pos.x - s.position.x), -(s.parent_pos.z - s.position.z))
	var airborne := s.can_fly and (s.parent_airborne or not s.on_ground)
	if dist > FOLLOW_DISTANCE or (airborne and absf(s.parent_pos.y - s.position.y) > FOLLOW_DISTANCE):
		_go(s.parent_pos, airborne)
		run = dist > FOLLOW_RUN


## In the nest: now and then a new spot a little off the middle.
func _nest(s: YoungSenses, delta: float) -> void:
	_wander_in -= delta
	if _wander_in <= 0.0 or _wander == Vector3.INF:
		_wander_in = WANDER_SECONDS * _rng.randf_range(0.6, 1.4)
		var a := _rng.randf() * TAU
		_wander = nest + Vector3(cos(a), 0.0, sin(a)) * _rng.randf_range(0.3, NEST_WANDER)
		look_yaw = _rng.randf_range(-PI, PI)
	if _flat(s.position, _wander) > 0.5:
		_go(_wander, false)


func _go(to: Vector3, p_fly: bool) -> void:
	target = to
	fly = p_fly


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
