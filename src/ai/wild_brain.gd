class_name WildBrain
extends RefCounted
## What a wild dragon does: plain state machine, no nodes. It rests at its
## lair and a few times a day flies a round of its territory (a circle
## round the lair), comes back and lands. One that cannot fly yet walks a
## small round instead. Each tick `step()` reads WildSenses and sets the
## order for its NpcPilot (`target`, `fly`, `run`, `face_yaw`). Later tasks
## add states (hunting, warning, attacking, fleeing).
## See docs/design/npc_dragons.md, "Wild dragons".

enum State { REST, PATROL, RETURN }

const STATE_NAMES: Array[String] = ["resting", "patrolling", "coming back"]

## A flying round: this far from the lair (m), this high over it, in this
## many legs.
const PATROL_RADIUS := 200.0
const PATROL_HEIGHT := 40.0
const PATROL_POINTS := 8
## A leg ends within this distance of its point (m).
const PATROL_ARRIVE := 30.0
## A round on foot (it cannot fly): this far out, a leg ends this near.
const WALK_RADIUS := 40.0
const WALK_ARRIVE := 3.0
## In-game hours of rest between rounds (picked anew each time): about
## four rounds a day.
const REST_HOURS_MIN := 4.0
const REST_HOURS_MAX := 8.0
## Back at the lair within this distance (m).
const LAIR_ARRIVE := 2.5
## Resting, it stays within this distance of the lair (m).
const REST_SLACK := 1.0
## Seconds between looking another way while resting.
const LOOK_SECONDS := 5.0

var lair := Vector3.ZERO
var can_fly := true
var state: int = State.REST
## In-game hours until the next round.
var hours_to_patrol := 0.0
## Rounds flown or walked to the end (tests, the `wild` command).
var patrols := 0

## Order for the pilot.
var target := Vector3.INF
var fly := false
var run := false
var face_yaw := NAN
## Where its head looks (world yaw; NAN = straight ahead).
var look_yaw := NAN

var _rng := RandomNumberGenerator.new()
var _start_angle := 0.0
var _turn := 1.0
var _leg := 0
var _look_in := 0.0
var _rest_look := 0.0


func _init(p_lair: Vector3 = Vector3.ZERO, p_seed: int = 0, p_can_fly: bool = true) -> void:
	lair = p_lair
	can_fly = p_can_fly
	_rng.seed = p_seed
	# Met for the first time, it may be anywhere in its rest.
	hours_to_patrol = _rng.randf_range(0.0, REST_HOURS_MAX)
	_rest_look = _rng.randf_range(-PI, PI)


func state_name() -> String:
	return STATE_NAMES[state]


## Makes the next round start now (console, tests).
func patrol_now() -> void:
	hours_to_patrol = 0.0


## How far out its rounds go (m).
func patrol_radius() -> float:
	return PATROL_RADIUS if can_fly else WALK_RADIUS


## The point that ends leg `leg` of the current round.
func patrol_point(leg: int) -> Vector3:
	var a := _start_angle + _turn * TAU * float(leg) / PATROL_POINTS
	var r := patrol_radius()
	return lair + Vector3(cos(a) * r, PATROL_HEIGHT if can_fly else 0.0, sin(a) * r)


## One tick: `delta` real seconds, `hours` in-game hours.
func step(s: WildSenses, delta: float, hours: float) -> void:
	run = false
	face_yaw = NAN
	look_yaw = NAN
	match state:
		State.REST:
			_rest(s, delta, hours)
		State.PATROL:
			_patrol(s)
		State.RETURN:
			# In the air this lands at the lair; on the ground it walks there.
			target = lair
			fly = false
			if s.on_ground and _flat(s.position, lair) < LAIR_ARRIVE:
				state = State.REST
				patrols += 1
				hours_to_patrol = _rng.randf_range(REST_HOURS_MIN, REST_HOURS_MAX)


func _rest(s: WildSenses, delta: float, hours: float) -> void:
	# Landed a little short, or shoved away: it walks the rest.
	target = lair if _flat(s.position, lair) > REST_SLACK else Vector3.INF
	fly = false
	hours_to_patrol -= hours
	if hours_to_patrol <= 0.0:
		state = State.PATROL
		_start_angle = _rng.randf() * TAU
		_turn = 1.0 if _rng.randf() < 0.5 else -1.0
		_leg = 0
		_patrol(s)
		return
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_SECONDS * _rng.randf_range(0.6, 1.4)
		_rest_look = _rng.randf_range(-PI, PI)
	look_yaw = _rest_look


## Leg after leg round the circle; the last leg closes it, then home.
func _patrol(s: WildSenses) -> void:
	var point := patrol_point(_leg)
	if _flat(s.position, point) < (PATROL_ARRIVE if can_fly else WALK_ARRIVE):
		_leg += 1
		if _leg > PATROL_POINTS:
			state = State.RETURN
			target = lair
			fly = false
			return
		point = patrol_point(_leg)
	target = point
	fly = can_fly


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
