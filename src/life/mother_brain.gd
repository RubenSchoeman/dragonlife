class_name MotherBrain
extends RefCounted
## What a guardian of a nest does (a mother at her species' nest, a mate at
## its player's built nest: `resident`): plain state machine, no nodes. She comes home
## to her post beside the nest, guards it (drives off animals that come
## near), flies out for food on a schedule, lays it in the nest, and leaves
## when no young dragon needs her. A dragon her service names as a foe (one
## that is not family near the nest, or one that hurt her) comes before all
## of that: she drops what she carries and fights it (runs or flies at it,
## claw and teeth in turn, her ability) until it is dead or gone. Each tick `step()` reads MotherSenses and
## sets the order for her NpcPilot (`target`, `fly`, `run`, `face_yaw`) and
## what MotherService must do (`claw_target`, `claw`, `bite`, `ability`,
## `deliver`, `carrying`).
## A resident guardian (a mate) never leaves: with no young it guards the
## nest all the same. Told to `brood`, it guards from the middle of the nest
## instead of its post: it sits on the eggs and keeps them warm.
## A mate takes its player's orders (OrderRules; docs/design/kin.md,
## decision 9): `home` is all of the above; `follow` escorts its player,
## `stay` stands where it was told, `attack` escorts and fights the hostile
## its service names (a dragon as its foe, an animal or human as its
## threat); with its player out of the game a follower acts as at home.
## See docs/design/life_cycle.md, "Mother", and docs/design/nesting.md, "The mate".

enum State { COME_HOME, GUARD, CHASE, DELIVER, FORAGE_OUT, FORAGE_WAIT, LEAVE, GONE, FIGHT, ESCORT, STAY }

const STATE_NAMES: Array[String] = ["coming home", "guarding", "chasing", "delivering", "flying out", "foraging", "leaving", "gone", "fighting", "following", "staying"]

## She stands this far from the nest's middle (m): at the ring, off the eggs.
const POST_DISTANCE := 5.5
## Brooding, it sits this far from the nest's middle (m), on the eggs.
const BROOD_DISTANCE := 1.0
## Foraging and leaving take her this far from the nest (m), this high over it.
const FORAGE_DISTANCE := 250.0
const CRUISE_HEIGHT := 40.0
## She counts as there within this distance of the far point (m).
const FAR_ARRIVE := 30.0
## Real seconds she stays out of sight on a foraging trip.
const FORAGE_SECONDS := 8.0
## In-game hours between foraging trips (at least).
const FEED_INTERVAL_HOURS := 3.0
## After the first meal, a trip waits until a young one has room for this
## part of its share (balance pass: she used to bring ~5 times what a
## young player eats).
const HUNGRY_ROOM := 0.5
## At her post within this distance (m).
const POST_ARRIVE := 1.5
## Facing the nest within this angle (rad) she puts the food down, after
## this long with her head down (s).
const FACE_TOLERANCE := 0.25
const DELIVER_SECONDS := 1.0
## Seconds between looking another way while guarding.
const LOOK_SECONDS := 4.0
## Fighting a dragon: on the ground she takes off when it is further than
## FLY_RANGE (m), in the air she starts to land within LAND_RANGE, and
## flies this high over it on the way.
const FLY_RANGE := 70.0
const LAND_RANGE := 30.0
const TRAVEL_HEIGHT := 25.0

var nest := Vector3.ZERO
var post := Vector3.ZERO
## The far point of the current trip (at cruise height).
var away := Vector3.ZERO
var state: int = State.COME_HOME
var feed_interval := FEED_INTERVAL_HOURS
## In-game hours since she last brought food (starts due: the first trip
## is made as soon as a young one eats).
var hours_since_feed := FEED_INTERVAL_HOURS
## Food in her mouth.
var carrying := false
## A first meal was brought since the last new mouth to feed (a hatch):
## later trips wait for hunger.
var fed_once := false
## A resident guardian (a mate): it stays at the nest with no young.
var resident := false
## Sits on the eggs (its service says so: there are eggs and nobody else
## with them).
var brood := false
## A foraging trip was asked for (console, tests): made at the next chance
## even with nobody to feed.
var fetch_asked := false
## Its player's order (a mate; OrderRules) and where it stays.
var order: StringName = OrderRules.HOME
var stay_at := Vector3.INF
## The player that gave it ("" = its nest's owner).
var order_by := ""

## Order for the pilot.
var target := Vector3.INF
var fly := false
var run := false
var face_yaw := NAN
## Where her head looks (world yaw; NAN = straight ahead).
var look_yaw := NAN
## Head down (putting the food in the nest).
var head_down := false
## This tick: strike with the claw at this animal (creature id; 0 = none).
var claw_target := 0
## This tick: the food goes down in the nest.
var deliver := false
## This tick: strike the dragon she fights with the claw; bite it; use her
## ability on it.
var claw := false
var bite := false
var ability := false
## The dragon she fights (net id; 0 = none), and fights begun so far.
var foe := 0
var fights := 0

var _rng := RandomNumberGenerator.new()
var _last_eaters := 0
var _timer := 0.0
var _look_in := 0.0
var _guard_look := 0.0
var _strikes := StrikeTurn.new()


func _init(p_nest: Vector3 = Vector3.ZERO, p_seed: int = 0) -> void:
	nest = p_nest
	_rng.seed = p_seed
	var a := _rng.randf() * TAU
	post = nest + Vector3(cos(a), 0.0, sin(a)) * POST_DISTANCE
	_pick_away()
	_guard_look = _rng.randf_range(-PI, PI)


func state_name() -> String:
	return STATE_NAMES[state]


## A young one with `room` food free in its bar wants a share of `share`
## food now.
static func is_hungry(room: float, share: float) -> bool:
	return room >= share * HUNGRY_ROOM


## In-game hours until the next foraging trip is due (0 = due).
func hours_until_feed() -> float:
	return maxf(feed_interval - hours_since_feed, 0.0)


## Makes the next foraging trip due now, hungry young or not (console,
## tests).
func feed_now() -> void:
	hours_since_feed = feed_interval
	fed_once = false


## Asks for a foraging trip now, fed or not (console, tests).
func fetch_now() -> void:
	fetch_asked = true


## The nest moved (its player built a new one): a new post there, and home.
func move_nest(p_nest: Vector3) -> void:
	var off := post - nest
	nest = p_nest
	post = nest + off
	_pick_away()
	if state != State.FIGHT and state != State.FORAGE_OUT and state != State.FORAGE_WAIT:
		state = State.COME_HOME


## Its player orders it (OrderRules); `at` is where it is (the stay spot).
func set_order(p_order: StringName, at: Vector3, by: String = "") -> void:
	order = p_order
	order_by = by
	stay_at = at if p_order == OrderRules.STAY else Vector3.INF
	if state != State.FIGHT and state != State.GONE:
		state = State.COME_HOME if p_order == OrderRules.HOME else (State.STAY if p_order == OrderRules.STAY else State.ESCORT)


## The order it acts on now: a follower whose player is not here acts as at home.
func acting_order(s: MotherSenses) -> StringName:
	if OrderRules.follows(order) and s.owner_id == 0:
		return OrderRules.HOME
	if order == OrderRules.STAY and stay_at == Vector3.INF:
		return OrderRules.HOME
	return order


## One tick: `delta` real seconds, `hours` in-game hours.
func step(s: MotherSenses, delta: float, hours: float) -> void:
	claw_target = 0
	deliver = false
	head_down = false
	run = false
	face_yaw = NAN
	look_yaw = NAN
	claw = false
	bite = false
	ability = false
	_strikes.tick(delta)
	if state == State.GONE:
		target = Vector3.INF
		return
	if s.eaters > 0:
		hours_since_feed += hours
	if s.eaters > _last_eaters:
		fed_once = false  # a new mouth (a hatch): its first meal comes at once
	_last_eaters = s.eaters
	if s.foe_id != 0:
		if state != State.FIGHT or foe != s.foe_id:
			fights += 1
		state = State.FIGHT
		foe = s.foe_id
		# What she carried falls where she is.
		carrying = false
		_fight(s)
		return
	if state == State.FIGHT:
		# It is dead or gone: back to the nest (or away, with no young left).
		foe = 0
		state = State.COME_HOME
	var acting := acting_order(s)
	if acting != OrderRules.HOME:
		# Ordered away from the nest: no trips, no food in its mouth.
		carrying = false
		if acting == OrderRules.STAY:
			state = State.STAY
			_stay(s, delta)
		elif acting == OrderRules.ATTACK and s.threat_id != 0:
			state = State.CHASE
			_go(s.threat_pos, false)
			run = true
			face_yaw = atan2(-(s.threat_pos.x - s.position.x), -(s.threat_pos.z - s.position.z))
			look_yaw = face_yaw
			if s.claw_ready and s.threat_in_reach:
				claw_target = s.threat_id
		else:
			state = State.ESCORT
			_escort(s)
		return
	if state == State.ESCORT or state == State.STAY or (state == State.CHASE and s.threat_id == 0):
		state = State.COME_HOME
	if s.young == 0 and state != State.LEAVE and not resident:
		# Nobody needs her any more.
		state = State.LEAVE
		carrying = false
		_pick_away()
	match state:
		State.COME_HOME:
			_come_home(s)
		State.GUARD:
			_guard(s, delta)
		State.CHASE:
			_chase(s)
		State.DELIVER:
			_deliver(s, delta)
		State.FORAGE_OUT:
			_go(away, true)
			if _flat(s.position, away) < FAR_ARRIVE:
				state = State.FORAGE_WAIT
				_timer = FORAGE_SECONDS
		State.FORAGE_WAIT:
			_go(away, true)
			_timer -= delta
			if _timer <= 0.0:
				carrying = true
				state = State.COME_HOME
		State.LEAVE:
			if s.young > 0:
				# A new egg: back to the nest.
				state = State.COME_HOME
				_come_home(s)
				return
			_go(away, true)
			if _flat(s.position, away) < FAR_ARRIVE:
				state = State.GONE


## With its player: OrderRules.escort.
func _escort(s: MotherSenses) -> void:
	var m := OrderRules.escort(s.position, s.on_ground, true, s.owner_pos, s.owner_airborne, OrderRules.MATE_KEEP)
	_go(m["target"], m["fly"])
	run = m["run"]
	look_yaw = atan2(-(s.owner_pos.x - s.position.x), -(s.owner_pos.z - s.position.z))


## At its stay spot, looking about.
func _stay(s: MotherSenses, delta: float) -> void:
	if _flat(s.position, stay_at) > OrderRules.STAY_ARRIVE or not s.on_ground:
		_go(stay_at, false)
		run = _flat(s.position, stay_at) > OrderRules.RUN_GAP
		return
	target = Vector3.INF
	fly = false
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_SECONDS * _rng.randf_range(0.6, 1.4)
		_guard_look = _rng.randf_range(-PI, PI)
	look_yaw = _guard_look


func _come_home(s: MotherSenses) -> void:
	if s.on_ground and s.threat_id != 0:
		state = State.CHASE
		_chase(s)
		return
	# In the air this lands at the post; on the ground it walks there, or
	# takes off when the post is far (a mate sent home from afar).
	var spot := guard_spot()
	if s.on_ground and _flat(s.position, spot) > FLY_RANGE:
		_go(spot + Vector3.UP * TRAVEL_HEIGHT, true)
		return
	_go(spot, false)
	if s.on_ground and _flat(s.position, spot) < POST_ARRIVE:
		_timer = DELIVER_SECONDS
		state = State.DELIVER if carrying else State.GUARD


func _guard(s: MotherSenses, delta: float) -> void:
	target = Vector3.INF
	fly = false
	if s.threat_id != 0:
		state = State.CHASE
		_chase(s)
		return
	if fetch_asked or (s.eaters > 0 and (s.hungry > 0 or not fed_once) and hours_since_feed >= feed_interval and not s.food_waiting):
		fetch_asked = false
		state = State.FORAGE_OUT
		_pick_away()
		_go(away, true)
		return
	if _flat(s.position, guard_spot()) > POST_ARRIVE * 2.0:
		state = State.COME_HOME
		return
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_SECONDS * _rng.randf_range(0.6, 1.4)
		_guard_look = _rng.randf_range(-PI, PI)
	look_yaw = _guard_look


func _chase(s: MotherSenses) -> void:
	if s.threat_id == 0:
		state = State.COME_HOME
		_come_home(s)
		return
	_go(s.threat_pos, false)
	run = true
	face_yaw = atan2(-(s.threat_pos.x - s.position.x), -(s.threat_pos.z - s.position.z))
	if s.claw_ready and s.threat_in_reach:
		claw_target = s.threat_id


## At the dragon she fights: on the ground she runs in, one in the air she
## flies at; she strikes whenever claw or teeth reach, in turn, and uses
## her ability when that reaches (as a wild dragon attacks).
func _fight(s: MotherSenses) -> void:
	run = true
	face_yaw = atan2(-(s.foe_pos.x - s.position.x), -(s.foe_pos.z - s.position.z))
	look_yaw = face_yaw
	if s.foe_airborne:
		_go(s.foe_pos, true)
	elif s.on_ground and (s.foe_in_claw or s.foe_in_bite):
		target = Vector3.INF
		fly = false
	else:
		var far := _flat(s.position, s.foe_pos) > (FLY_RANGE if s.on_ground else LAND_RANGE)
		_go(s.foe_pos + Vector3.UP * TRAVEL_HEIGHT if far else s.foe_pos, far)
	_strikes.pick(s.claw_ready and s.foe_in_claw, s.bite_ready and s.foe_in_bite)
	claw = _strikes.claw
	bite = _strikes.bite
	ability = s.foe_in_ability and s.ability_ready


## At her post: turn to the nest, head down, put the food in it.
func _deliver(s: MotherSenses, delta: float) -> void:
	target = Vector3.INF
	fly = false
	face_yaw = atan2(-(nest.x - s.position.x), -(nest.z - s.position.z))
	look_yaw = face_yaw
	if absf(angle_difference(s.yaw, face_yaw)) > FACE_TOLERANCE:
		return
	head_down = true
	_timer -= delta
	if _timer <= 0.0:
		deliver = carrying
		if carrying:
			fed_once = true
		carrying = false
		hours_since_feed = 0.0
		state = State.GUARD


## Where it stands guard: its post, or on the eggs while it broods.
func guard_spot() -> Vector3:
	if not brood:
		return post
	var off := Vector3(post.x - nest.x, 0.0, post.z - nest.z)
	return nest + (off.normalized() if off.length() > 0.01 else Vector3.RIGHT) * BROOD_DISTANCE


func _go(to: Vector3, p_fly: bool) -> void:
	target = to
	fly = p_fly


## A far point in a new direction for this trip.
func _pick_away() -> void:
	var a := _rng.randf() * TAU
	away = nest + Vector3(cos(a) * FORAGE_DISTANCE, CRUISE_HEIGHT, sin(a) * FORAGE_DISTANCE)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
