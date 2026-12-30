class_name WildBrain
extends RefCounted
## What a wild dragon does: plain state machine, no nodes. It rests at its
## lair and a few times a day flies a round of its territory (a circle
## round the lair), comes back and lands. One that cannot fly yet walks a
## small round instead. It gets hungry and thirsty by two clocks (in-game
## hours; it never starves): hungry, it eats a corpse it knows of or hunts
## an animal (flies near, lands, runs it down, claws and bites) and eats
## the body; thirsty, it goes to the nearest water and drinks. Each tick
## `step()` reads WildSenses and sets the order for its NpcPilot (`target`,
## `fly`, `run`, `face_yaw`) and what WildDragonService must do (`claw`,
## `bite`, `eat`, `drink`, `ability`, `threat`). Another dragon comes before
## all of that: by AggressionRules it warns it (faces it, snaps its jaws,
## steps toward it; attacks if it stays), attacks it (runs or flies at it,
## claws, bites, breathes or shoots) or flees from it (to the far side of
## its territory). It may be courted instead: an adult's mating call
## (CourtshipService tells it, `court()`), heard from far off, makes it come
## to the suitor and watch it (COURTED) and answer its displays;
## its interest (CourtshipRules) rises with displays and gifts and falls
## with time; at 1 it follows the suitor home (FOLLOW; the mate is task 4).
## See docs/design/npc_dragons.md, "Wild dragons", "Hunting and eating"
## and "Aggression by size", and docs/design/nesting.md, "Courtship with a
## wild dragon".

enum State { REST, PATROL, RETURN, HUNT, EAT, TO_WATER, DRINK, WARN, ATTACK, FLEE, COURTED, FOLLOW }

const STATE_NAMES: Array[String] = ["resting", "patrolling", "coming back", "hunting", "eating", "going to drink", "drinking",
		"warning", "attacking", "fleeing", "watching a suitor", "following its mate"]

## Warning, it stands this far (m) from the other dragon.
const WARN_DISTANCE := 15.0
## Fleeing, it makes for the point this share of the territory's radius
## beyond the lair from the other dragon; already within CORNERED_RANGE (m)
## of it, or with the other nearer to it than itself, it goes FLEE_STEP
## (m) straight away from the other instead. It
## takes off when it has further than FLEE_FLY_RANGE to go, and has got
## away after FLEE_SAFE_SECONDS without a dragon to flee from.
const FLEE_SHARE := 0.8
const CORNERED_RANGE := 60.0
const FLEE_STEP := 150.0
const FLEE_FLY_RANGE := 15.0
const FLEE_SAFE_SECONDS := 6.0
## Fighting a dragon, it leaves this long (s) between two strikes, claw
## and teeth in turn (a player's fastest is a strike every 0.25 s).
const STRIKE_PAUSE := StrikeTurn.PAUSE
## Share of its flight speed it chases a dragon through the air at: a
## smaller dragon that keeps flying gets away from it (a juvenile flies at
## 0.75 of an adult's speed), one that lands or turns back does not.
const CHASE_PACE := 0.9

## Courted: it answers a display this long after it began (s); with the
## suitor out of its sight this long (s) it goes home (its interest stays,
## falling with time).
const ANSWER_SECONDS := 0.7
const SUITOR_LOST_SECONDS := 10.0
## Following its mate: it keeps about this far behind it (m), runs to
## catch up from further than FOLLOW_RUN, and flies when the mate flies or
## is further than FLY_RANGE.
const FOLLOW_DISTANCE := 7.0
const FOLLOW_RUN := 15.0

## In-game hours from a full stomach to an empty one, and from no thirst
## to parched (as a player's bars standing still: 1.5 days and 1 day).
const HUNGER_HOURS := 36.0
const THIRST_HOURS := 24.0
## It looks for food from this much hunger on (0 full .. 1 empty), and for
## water from this much thirst: about one meal and two drinks a day.
const HUNGRY_AT := 0.5
const THIRSTY_AT := 0.5
## It has had enough to eat, or to drink, below this.
const ENOUGH := 0.02
## In-game hours before it tries again after a hunt, a meal or a drink
## that came to nothing.
const RETRY_HOURS := 2.0
## Seconds a hunt lasts at most, seconds it tries to get its mouth to food
## it stands at, seconds a trip to the water takes at most, and seconds it
## stands at the water without getting to drink.
const HUNT_SECONDS := 90.0
const EAT_GIVE_UP_SECONDS := 30.0
const WATER_TRIP_SECONDS := 240.0
const WATER_GIVE_UP_SECONDS := 15.0
## Going somewhere: on the ground it takes off when the place is further
## than FLY_RANGE (m); in the air it starts to land within LAND_RANGE (the
## lair: HOME_LAND_RANGE). It travels this high over the place (m).
const FLY_RANGE := 70.0
const LAND_RANGE := 30.0
const HOME_LAND_RANGE := 150.0
const TRAVEL_HEIGHT := 25.0
## It stands at food within this distance (m) of the spot its mouth
## reaches it from, and runs to it from further than RUN_RANGE. Standing
## there without reaching it (the body lies up a steep slope) for
## OTHER_SIDE_SECONDS, it tries from a quarter turn round the food.
const FOOD_SLACK := 1.0
const RUN_RANGE := 15.0
const OTHER_SIDE_SECONDS := 3.0
## At the water within this distance of its drinking place (m).
const WATER_ARRIVE := 2.0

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
## How far its territory reaches from the lair (m).
var radius := 384.0
## Its species' temper (DragonDef): the share of its health below which it
## flees, and seconds it warns an equal before it attacks.
var flee_health := 0.3
var warn_seconds := 10.0
var state: int = State.REST
## In-game hours until the next round.
var hours_to_patrol := 0.0
## Rounds flown or walked to the end (tests, the `wild` command).
var patrols := 0
## Hunger (0 = full .. 1 = an empty stomach) and thirst (0 .. 1).
var hunger := 0.0
var thirst := 0.0
## Hunts begun, meals eaten and drinks taken (tests, the `wild` command).
var hunts := 0
var meals := 0
var drinks := 0
## Warnings given, attacks begun and times it fled.
var warnings := 0
var attacks := 0
var flees := 0
## The dragon it warns, attacks or flees from (net id; 0 = none).
var foe := 0
## Courtship: the dragon courting it (net id; 0 = none), its interest
## (0..1), the displays of that suitor it has seen, the gifts it took, and
## times it was courted (a display from WARN or REST). Its mate (net id; 0
## = none) once it accepted.
var suitor := 0
var interest := 0.0
var displays_seen := 0
var gifts := 0
var courtships := 0
var mate := 0
## This tick: answer a display with one of its own.
var display := false

## Order for the pilot.
var target := Vector3.INF
var fly := false
## Share of its flight speed to fly at (NpcPilot.pace).
var pace := 1.0
var run := false
var face_yaw := NAN
## Where its head looks (world yaw; NAN = straight ahead).
var look_yaw := NAN
## Head down (eating, drinking).
var head_down := false
## This tick: strike with the claw; bite; eat the food at its mouth; drink.
var claw := false
var bite := false
var eat := false
var drink := false
## This tick: use the ability (breath or shot) on the other dragon; show
## its teeth (a warning).
var ability := false
var threat := false

var _rng := RandomNumberGenerator.new()
var _start_angle := 0.0
var _turn := 1.0
var _leg := 0
var _look_in := 0.0
var _rest_look := 0.0
## Seconds in the current hunt, or without success at the food or water.
var _timer := 0.0
## In-game hours before it looks for food, or for water, again.
var _food_wait := 0.0
var _water_wait := 0.0
## The way home ends a round of the territory (not a meal or a drink).
var _round := false
## It has eaten something in this meal.
var _ate := false
## The side of the food it eats from (unit vector from the food; ZERO =
## not chosen yet), and seconds it has stood there without reaching it.
var _eat_side := Vector3.ZERO
var _no_reach := 0.0
## Where it flees to.
var _flee_to := Vector3.INF
## Its strikes at a dragon: claw and teeth in turn.
var _strikes := StrikeTurn.new()
## Seconds until it answers the suitor's display (INF = none to answer).
var _answer_in := INF
## The dragon it minds struck it lately (as last sensed).
var _provoked := false


func _init(p_lair: Vector3 = Vector3.ZERO, p_seed: int = 0, p_can_fly: bool = true) -> void:
	lair = p_lair
	can_fly = p_can_fly
	_rng.seed = p_seed
	# Met for the first time, it may be anywhere in its rest.
	hours_to_patrol = _rng.randf_range(0.0, REST_HOURS_MAX)
	_rest_look = _rng.randf_range(-PI, PI)
	# Nor is it met just fed and watered.
	hunger = _rng.randf_range(0.1, HUNGRY_AT + 0.1)
	thirst = _rng.randf_range(0.1, THIRSTY_AT + 0.1)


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


## Hungry enough to look for food (and not just back from a hunt that failed).
func is_hungry() -> bool:
	return hunger >= HUNGRY_AT and _food_wait <= 0.0


func is_thirsty() -> bool:
	return thirst >= THIRSTY_AT and _water_wait <= 0.0


## Whether its service should look for animals and corpses for it.
func wants_food() -> bool:
	return is_hungry() or state == State.HUNT or state == State.EAT


## Makes it hungry, or thirsty, now (console, tests).
func hungry_now() -> void:
	hunger = 1.0
	_food_wait = 0.0


func thirsty_now() -> void:
	thirst = 1.0
	_water_wait = 0.0


## It ate, or drank, this share of a full stomach (its service says so).
func fed(share: float) -> void:
	hunger = maxf(hunger - share, 0.0)
	_ate = true


func watered(share: float) -> void:
	thirst = maxf(thirst - share, 0.0)


## One tick: `delta` real seconds, `hours` in-game hours.
func step(s: WildSenses, delta: float, hours: float) -> void:
	run = false
	pace = 1.0
	face_yaw = NAN
	look_yaw = NAN
	head_down = false
	claw = false
	bite = false
	eat = false
	drink = false
	ability = false
	threat = false
	display = false
	if mate == 0 and suitor != 0:
		interest = CourtshipRules.decay(interest, hours)
		if interest <= 0.0 and state != State.COURTED:
			_forget_suitor()
	hunger = minf(hunger + hours / HUNGER_HOURS, 1.0)
	thirst = minf(thirst + hours / THIRST_HOURS, 1.0)
	_food_wait = maxf(_food_wait - hours, 0.0)
	_water_wait = maxf(_water_wait - hours, 0.0)
	_strikes.tick(delta)
	_provoked = s.foe_id != 0 and s.foe_provoked
	if _react(s, delta):
		return
	match state:
		State.REST:
			if not _needs(s, delta):
				_rest(s, delta, hours)
		State.PATROL:
			if not _needs(s, delta):
				_patrol(s)
		State.RETURN:
			if not _needs(s, delta):
				_return(s)
		State.HUNT:
			_hunt(s, delta)
		State.EAT:
			_eat(s, delta)
		State.TO_WATER:
			_to_water(s, delta)
		State.DRINK:
			_drink(s, delta)
		State.FOLLOW:
			_follow(s)


## A display of the dragon `who` reached it with `gain` interest (already
## scaled by CourtshipRules for its nest), held at `limit`. Taken when it
## `hears` that dragon. Returns true when it took it.
func court(who: int, gain: float, limit: float) -> bool:
	if not hears(who):
		return false
	if who != suitor:
		_forget_suitor()
		suitor = who
	if state != State.COURTED:
		_begin(State.COURTED)
		courtships += 1
	foe = who
	displays_seen += 1
	interest = CourtshipRules.add(interest, gain, limit)
	_answer_in = ANSWER_SECONDS
	_check_accept()
	return true


## Whether it would take a mating call of the dragon `who` now: whatever it
## is about, but not with a mate, fleeing, courted by or at odds with
## another dragon, or fighting `who` because it struck (an attack that only
## ended a warning the call still calms).
func hears(who: int) -> bool:
	if mate != 0 or who == 0:
		return false
	match state:
		State.FLEE, State.FOLLOW:
			return false
		State.COURTED:
			return who == suitor
		State.WARN:
			return who == foe
		State.ATTACK:
			return who == foe and not _provoked
	return true


## The suitor dropped a gift worth `gain` (already scaled) in front of it.
func gift(who: int, gain: float, limit: float) -> bool:
	if mate != 0 or who != suitor or state != State.COURTED or gain <= 0.0:
		return false
	gifts += 1
	interest = CourtshipRules.add(interest, gain, limit)
	_check_accept()
	return true


## Makes `who` its suitor with this interest outright (console, tests):
## it watches that dragon, or follows it at 1.
func set_interest(who: int, value: float) -> void:
	if who != suitor or mate != 0:
		mate = 0
		_forget_suitor()
		suitor = who
	interest = clampf(value, 0.0, 1.0)
	foe = who
	if state != State.COURTED:
		_begin(State.COURTED)
		courtships += 1
	_check_accept()


func _check_accept() -> void:
	if CourtshipRules.accepts(interest):
		mate = suitor
		foe = 0
		_begin(State.FOLLOW)


## Its mate is gone (dead, left the game): back to its own life.
func mate_lost() -> void:
	if mate == 0:
		return
	mate = 0
	_forget_suitor()
	if state == State.FOLLOW:
		_begin(State.RETURN)


func _forget_suitor() -> void:
	suitor = 0
	interest = 0.0
	displays_seen = 0
	gifts = 0
	_answer_in = INF


## Another dragon comes first: by AggressionRules it flees from it, attacks
## it or warns it. Returns true when it is busy with one.
func _react(s: WildSenses, delta: float) -> bool:
	var busy := state == State.WARN or state == State.ATTACK or state == State.FLEE or state == State.COURTED
	var stance: int = AggressionRules.Stance.IGNORE
	if s.foe_id != 0 and s.foe_id == suitor and s.foe_provoked:
		# Struck by its suitor: that is the end of it.
		_forget_suitor()
	if mate != 0 and not s.foe_provoked:
		# With a mate it minds only those that strike it.
		pass
	elif s.foe_id != 0:
		var foe_out := _flat(s.foe_pos, lair)
		stance = AggressionRules.stance(s.foe_ratio, foe_out <= radius, s.position.distance_to(s.foe_pos), s.foe_provoked, s.health, flee_health)
		if state == State.ATTACK and s.foe_id == foe and stance != AggressionRules.Stance.FLEE:
			# It keeps after the one it attacks, out of the territory too.
			stance = AggressionRules.Stance.ATTACK
		if stance != AggressionRules.Stance.FLEE and AggressionRules.chase_over(maxf(foe_out, _flat(s.position, lair)), radius):
			stance = AggressionRules.Stance.IGNORE
	if state == State.COURTED and stance != AggressionRules.Stance.FLEE and stance != AggressionRules.Stance.ATTACK:
		_watch(s, delta)
		return true
	if stance == AggressionRules.Stance.WARN and s.foe_id == suitor and suitor != 0:
		# Its suitor back: it watches it again (no new warning).
		_begin(State.COURTED)
		foe = suitor
		_watch(s, delta)
		return true
	if state == State.FLEE and stance != AggressionRules.Stance.FLEE:
		# Nothing to flee from any more: it keeps going a little while.
		_timer += delta
		if _timer < FLEE_SAFE_SECONDS:
			_flee(s, false)
			return true
	match stance:
		AggressionRules.Stance.FLEE:
			if state != State.FLEE:
				_begin(State.FLEE)
				flees += 1
			foe = s.foe_id
			_timer = 0.0
			_flee(s, true)
		AggressionRules.Stance.ATTACK:
			if state != State.ATTACK or foe != s.foe_id:
				_begin(State.ATTACK)
				attacks += 1
			foe = s.foe_id
			_attack(s)
		AggressionRules.Stance.WARN:
			if state != State.WARN or foe != s.foe_id:
				_begin(State.WARN)
				warnings += 1
			foe = s.foe_id
			_timer += delta
			if _timer >= warn_seconds:
				# It stayed.
				_begin(State.ATTACK)
				attacks += 1
				_attack(s)
			else:
				_warn(s)
		_:
			if not busy:
				return false
			foe = 0
			_go_home(s)
	return true


## Courted: it comes to its suitor (flying when it is far) and stands
## WARN_DISTANCE from it facing it, without showing its teeth, and answers its displays. With the suitor out of
## sight a while, it goes home.
func _watch(s: WildSenses, delta: float) -> void:
	var seen := s.foe_id == suitor and suitor != 0
	if not seen:
		_timer += delta
		target = Vector3.INF if s.on_ground else s.position
		fly = false
		if _timer >= SUITOR_LOST_SECONDS or suitor == 0:
			foe = 0
			_answer_in = INF
			# A new meeting begins afresh: its displays count fully again.
			displays_seen = 0
			_go_home(s)
		return
	_timer = 0.0
	var off := Vector3(s.position.x - s.foe_pos.x, 0.0, s.position.z - s.foe_pos.z)
	if off.length() > (FLY_RANGE if s.on_ground else LAND_RANGE) + WARN_DISTANCE:
		_travel(s, s.foe_pos + off.normalized() * WARN_DISTANCE)
		run = true
	else:
		_stand_off(s)
		run = off.length() > WARN_DISTANCE * 2.0
	_answer_in -= delta
	if _answer_in <= 0.0:
		_answer_in = INF
		display = true


## It faces the other dragon and shows its teeth, from WARN_DISTANCE.
func _warn(s: WildSenses) -> void:
	threat = true
	_stand_off(s)


## On the ground WARN_DISTANCE from the other dragon, facing it.
func _stand_off(s: WildSenses) -> void:
	fly = false
	face_yaw = _yaw_to(s.position, s.foe_pos)
	look_yaw = face_yaw
	var off := Vector3(s.position.x - s.foe_pos.x, 0.0, s.position.z - s.foe_pos.z)
	if off.length() > WARN_DISTANCE + 1.0 or not s.on_ground:
		var stand := s.foe_pos + off.normalized() * WARN_DISTANCE
		target = Vector3(stand.x, s.position.y, stand.z)
	else:
		target = Vector3.INF


## At the other dragon: on the ground it runs in, in the air it flies at
## it; it strikes whenever claw or teeth reach and uses its ability when
## that reaches.
func _attack(s: WildSenses) -> void:
	run = true
	face_yaw = _yaw_to(s.position, s.foe_pos)
	look_yaw = face_yaw
	if s.foe_airborne and can_fly:
		fly = true
		pace = CHASE_PACE
		target = s.foe_pos
	elif s.on_ground and (s.foe_in_claw or s.foe_in_bite):
		# In reach: it stands and strikes.
		fly = false
		target = Vector3.INF
	else:
		_travel(s, s.foe_pos)
	_strikes.pick(s.claw_ready and s.foe_in_claw, s.bite_ready and s.foe_in_bite)
	claw = _strikes.claw
	bite = _strikes.bite
	ability = s.foe_in_ability and s.ability_ready


## Away: to the far side of its territory from the other dragon, or, when
## it is there already or the other stands in the way (cornered), straight
## away from it. `seen`: it knows
## where the other is now.
func _flee(s: WildSenses, seen: bool) -> void:
	if seen:
		var away := Vector3(lair.x - s.foe_pos.x, 0.0, lair.z - s.foe_pos.z)
		var off := Vector3(s.position.x - s.foe_pos.x, 0.0, s.position.z - s.foe_pos.z)
		if off.length() < 0.01:
			off = Vector3(-sin(s.yaw), 0.0, -cos(s.yaw))
		if away.length() < 1.0:
			away = off
		var far := lair + away.normalized() * radius * FLEE_SHARE
		if _flat(s.position, far) < CORNERED_RANGE or _flat(s.foe_pos, far) < _flat(s.position, far):
			# There already, or the other is in the way: cornered.
			far = s.position + off.normalized() * FLEE_STEP
		_flee_to = far
	if _flee_to == Vector3.INF:
		_flee_to = lair
	run = true
	fly = can_fly and (not s.on_ground or _flat(s.position, _flee_to) > FLEE_FLY_RANGE)
	target = _flee_to + Vector3.UP * TRAVEL_HEIGHT if fly else _flee_to


## Hungry with food or prey in sight, or thirsty with water known: it
## leaves what it was doing. Returns true when it did.
func _needs(s: WildSenses, delta: float) -> bool:
	if is_hungry() and s.food_id != 0:
		_begin(State.EAT)
		_eat(s, delta)
		return true
	if is_hungry() and s.prey_id != 0:
		_begin(State.HUNT)
		hunts += 1
		_hunt(s, delta)
		return true
	if is_thirsty() and s.water != Vector3.INF:
		_begin(State.TO_WATER)
		_to_water(s, delta)
		return true
	return false


func _begin(new_state: int) -> void:
	state = new_state
	_timer = 0.0
	_round = false
	_ate = false
	_eat_side = Vector3.ZERO
	_no_reach = 0.0
	_flee_to = Vector3.INF


## Home: flying if it is far, landing at the lair.
func _return(s: WildSenses) -> void:
	_travel(s, lair, HOME_LAND_RANGE)
	if s.on_ground and _flat(s.position, lair) < LAIR_ARRIVE:
		state = State.REST
		if _round:
			patrols += 1
			hours_to_patrol = _rng.randf_range(REST_HOURS_MIN, REST_HOURS_MAX)
		_round = false


func _go_home(s: WildSenses) -> void:
	if mate != 0:
		_begin(State.FOLLOW)
		_follow(s)
		return
	_begin(State.RETURN)
	_return(s)


## After its mate: a few metres behind it, flying when it flies or is far,
## landing near it when it lands.
func _follow(s: WildSenses) -> void:
	if mate == 0:
		_go_home(s)
		return
	if s.mate_pos == Vector3.INF:
		# Out of its knowing for the moment: it waits.
		target = Vector3.INF if s.on_ground else s.position
		return
	var off := Vector3(s.position.x - s.mate_pos.x, 0.0, s.position.z - s.mate_pos.z)
	var dist := off.length()
	if s.mate_airborne and can_fly:
		fly = true
		target = s.mate_pos + (off.normalized() * FOLLOW_DISTANCE if dist > 0.01 else Vector3.ZERO)
		return
	if dist <= FOLLOW_DISTANCE + 1.0 and s.on_ground:
		target = Vector3.INF
		fly = false
		face_yaw = _yaw_to(s.position, s.mate_pos)
		look_yaw = face_yaw
		return
	var spot := s.mate_pos + (off / maxf(dist, 0.01)) * FOLLOW_DISTANCE
	_travel(s, Vector3(spot.x, s.mate_pos.y, spot.z))
	run = dist > FOLLOW_RUN


## After its prey: flying while it is far, landing near it, running it
## down, striking whenever claw or teeth reach.
func _hunt(s: WildSenses, delta: float) -> void:
	if s.prey_id == 0:
		# Killed (its body lies there), or it got away.
		if s.food_id != 0:
			_begin(State.EAT)
			_eat(s, delta)
		else:
			_food_wait = RETRY_HOURS
			_go_home(s)
		return
	_timer += delta
	if _timer > HUNT_SECONDS:
		_food_wait = RETRY_HOURS
		_go_home(s)
		return
	_travel(s, s.prey_pos)
	run = true
	face_yaw = _yaw_to(s.position, s.prey_pos)
	if s.claw_ready and s.prey_in_claw:
		claw = true
	elif s.bite_ready and s.prey_in_bite:
		bite = true


## At a corpse: it stands where its lowered mouth reaches it, faces it and
## eats until it is full or the food is gone.
func _eat(s: WildSenses, delta: float) -> void:
	if s.food_id == 0 or hunger <= ENOUGH:
		# Eaten up, rotted or carried off; or it has had enough.
		if _ate:
			meals += 1
		elif s.food_id == 0:
			_food_wait = RETRY_HOURS
		if s.food_id == 0 and is_hungry() and s.prey_id != 0:
			_begin(State.HUNT)
			hunts += 1
			_hunt(s, delta)
		elif is_thirsty() and s.water != Vector3.INF:
			_begin(State.TO_WATER)
			_to_water(s, delta)
		else:
			_go_home(s)
		return
	var toward := _yaw_to(s.position, s.food_pos)
	if s.food_in_reach and s.on_ground:
		target = Vector3.INF
		fly = false
		face_yaw = toward
		head_down = true
		eat = true
		_timer = 0.0
		return
	var dist := _flat(s.position, s.food_pos)
	if dist < RUN_RANGE:
		_timer += delta
		if _timer > EAT_GIVE_UP_SECONDS:
			# It cannot get its mouth to it (a steep place).
			if _ate:
				meals += 1
			_food_wait = RETRY_HOURS
			_go_home(s)
			return
	if _eat_side == Vector3.ZERO:
		# From the side it comes from.
		_eat_side = Vector3(s.position.x - s.food_pos.x, 0.0, s.position.z - s.food_pos.z).normalized()
		if _eat_side == Vector3.ZERO:
			# Right on it: a few steps on, then it turns round.
			_eat_side = Vector3(-sin(s.yaw), 0.0, -cos(s.yaw))
	var spot := s.food_pos + _eat_side * s.food_stand
	if not s.on_ground or _flat(s.position, spot) > FOOD_SLACK:
		_travel(s, spot)
		run = dist > RUN_RANGE
		return
	target = Vector3.INF
	fly = false
	face_yaw = toward
	_no_reach += delta
	if _no_reach > OTHER_SIDE_SECONDS:
		_no_reach = 0.0
		_eat_side = _eat_side.rotated(Vector3.UP, PI * 0.5)


func _to_water(s: WildSenses, delta: float) -> void:
	_timer += delta
	if s.water == Vector3.INF or _timer > WATER_TRIP_SECONDS:
		_water_wait = RETRY_HOURS
		_go_home(s)
		return
	_travel(s, s.water)
	if s.on_ground and _flat(s.position, s.water) < WATER_ARRIVE:
		state = State.DRINK
		_timer = 0.0


## In the shallows, facing out over the water, head down until it has
## had enough.
func _drink(s: WildSenses, delta: float) -> void:
	target = Vector3.INF
	fly = false
	face_yaw = _yaw_to(lair, s.water) if s.water != Vector3.INF else NAN
	if thirst <= ENOUGH:
		drinks += 1
		_go_home(s)
		return
	if s.can_drink:
		head_down = true
		drink = true
		return
	_timer += delta
	if _timer > WATER_GIVE_UP_SECONDS:
		_water_wait = RETRY_HOURS
		_go_home(s)


## Orders the pilot to `to`: on foot when it is near, flying when it is
## far, landing there once within `land_range`.
func _travel(s: WildSenses, to: Vector3, land_range: float = LAND_RANGE) -> void:
	var dist := _flat(s.position, to)
	fly = can_fly and dist > (FLY_RANGE if s.on_ground else land_range)
	target = to + Vector3.UP * TRAVEL_HEIGHT if fly else to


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
			_round = true
			_return(s)
			return
		point = patrol_point(_leg)
	target = point
	fly = can_fly


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The heading (rad) that faces `to` from `from`.
static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))
