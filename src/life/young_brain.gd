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
## eats. A hatched one takes its player's orders (OrderRules; docs/design/
## kin.md, decision 9): `home` is all of the above; `follow` follows its
## player anywhere, `stay` stands where it was told, `attack` follows and
## fights the hostile its service names (claw and teeth in turn, its
## ability on a dragon); eating when hungry with food near comes first,
## a fight before that. See docs/design/nesting.md, "Eggs, incubation and young".

enum State { EGG, NEST, EAT, FOLLOW, HOME, LEAVE, GONE, ESCORT, STAY, FIGHT }

const STATE_NAMES: Array[String] = ["an egg", "in the nest", "eating", "following its parent", "going home", "leaving", "gone",
		"following its player", "staying", "fighting"]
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
## Its player's order (OrderRules), where it stays, who gave it ("" = the nest's owner).
var order: StringName = OrderRules.HOME
var stay_at := Vector3.INF
var order_by := ""
## This tick: strike this animal with the claw (creature id; 0 = none);
## strike the dragon it fights with claw or teeth; use its ability on it.
var claw_target := 0
var claw := false
var bite := false
var ability := false

var _rng := RandomNumberGenerator.new()
var _strikes := StrikeTurn.new()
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


## Its player orders it (OrderRules); `at` is where it is (the stay spot).
func set_order(p_order: StringName, at: Vector3, by: String = "") -> void:
	order = p_order
	order_by = by
	stay_at = at if p_order == OrderRules.STAY else Vector3.INF


## The order it acts on now: a follower whose player is not here acts as at home.
func acting_order(s: YoungSenses) -> StringName:
	if s.is_egg or s.leaves:
		return OrderRules.HOME
	if OrderRules.follows(order) and s.owner_id == 0:
		return OrderRules.HOME
	if order == OrderRules.STAY and stay_at == Vector3.INF:
		return OrderRules.HOME
	return order


## One tick: `delta` real seconds, `hours` in-game hours, `stage` its stage.
func step(s: YoungSenses, delta: float, hours: float, stage: GrowthStageDef) -> void:
	target = Vector3.INF
	fly = false
	run = false
	face_yaw = NAN
	look_yaw = NAN
	head_down = false
	eat = false
	claw_target = 0
	claw = false
	bite = false
	ability = false
	_strikes.tick(delta)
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
	var acting := acting_order(s)
	if acting == OrderRules.ATTACK and (s.foe_id != 0 or s.threat_id != 0):
		state = State.FIGHT
		_fight(s)
		return
	if state == State.FIGHT:
		state = State.ESCORT if acting != OrderRules.HOME else State.HOME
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
	if acting == OrderRules.STAY:
		state = State.STAY
		if _flat(s.position, stay_at) > OrderRules.STAY_ARRIVE or not s.on_ground:
			_go(stay_at, false)
			run = _flat(s.position, stay_at) > OrderRules.RUN_GAP
		return
	if acting != OrderRules.HOME:
		state = State.ESCORT
		var m := OrderRules.escort(s.position, s.on_ground, s.can_fly, s.owner_pos, s.owner_airborne, FOLLOW_DISTANCE)
		_go(m["target"], m["fly"])
		run = m["run"]
		look_yaw = atan2(-(s.owner_pos.x - s.position.x), -(s.owner_pos.z - s.position.z))
		return
	if state == State.ESCORT or state == State.STAY:
		state = State.HOME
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


## At the dragon it fights (as a mother fights) or the animal it goes for.
func _fight(s: YoungSenses) -> void:
	run = true
	var to := s.foe_pos if s.foe_id != 0 else s.threat_pos
	face_yaw = atan2(-(to.x - s.position.x), -(to.z - s.position.z))
	look_yaw = face_yaw
	if s.foe_id != 0:
		if s.foe_airborne and s.can_fly:
			_go(s.foe_pos, true)
		elif not (s.on_ground and (s.foe_in_claw or s.foe_in_bite)):
			_go(s.foe_pos, false)
		_strikes.pick(s.claw_ready and s.foe_in_claw, s.bite_ready and s.foe_in_bite)
		claw = _strikes.claw
		bite = _strikes.bite
		ability = s.foe_in_ability and s.ability_ready
		return
	if not (s.on_ground and s.threat_in_reach):
		_go(s.threat_pos, false)
	if s.claw_ready and s.threat_in_reach:
		claw_target = s.threat_id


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
