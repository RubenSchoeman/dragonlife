class_name VitalsActivity
extends RefCounted
## What a dragon is doing this tick, as far as food, water and stamina care.
## Worked out from its movement state (mode, wing beat, speed), never from a
## client's word. See docs/design/vitals.md.

enum { REST, WALK, RUN, FLAP, FLAP_SPRINT, GLIDE, SWIM, SWIM_SPRINT, CLIMB, CLIMB_SPRINT, HANG, CLING_REST, SLEEP }

const NAMES: Array[String] = ["rest", "walk", "run", "flap", "flap sprint", "glide", "swim", "swim sprint", "climb", "climb sprint", "hang", "cling rest", "sleep"]
## Food and water drain multiplier per activity.
## CLING_REST: still on a surface a while (no stamina cost); SLEEP: asleep
## there, half the drain (docs/design/gecko_climb.md).
const DRAIN: Array[float] = [1.0, 1.2, 1.6, 2.0, 2.0, 1.2, 1.3, 1.6, 1.4, 1.7, 1.0, 1.0, 0.5]
## Faster than the normal top speed by this share counts as sprinting.
const SPRINT_MARGIN := 1.15
## Below this speed (m/s) on the ground the dragon is resting.
const REST_SPEED := 0.5


## `speed`: the whole speed (m/s), for climbing, which is mostly vertical
## (below zero: the flat speed is used).
## `resting`: still on a surface for DragonSleep.REST_DELAY; `asleep`: asleep.
static func of(def: DragonDef, mode: int, flapping: bool, horizontal_speed: float, speed: float = -1.0, resting := false, asleep := false) -> int:
	if asleep:
		return SLEEP
	match mode:
		DragonMode.CLING:
			var s := speed if speed >= 0.0 else horizontal_speed
			if s < DragonClimb.HANG_SPEED:
				return CLING_REST if resting else HANG
			return CLIMB_SPRINT if s > def.climb_speed * SPRINT_MARGIN else CLIMB
		DragonMode.AIR:
			if not flapping:
				return GLIDE
			return FLAP_SPRINT if horizontal_speed > def.flap_speed * SPRINT_MARGIN else FLAP
		DragonMode.SWIM:
			return SWIM_SPRINT if horizontal_speed > def.swim_speed * SPRINT_MARGIN else SWIM
	if horizontal_speed < REST_SPEED:
		return REST
	return RUN if horizontal_speed > def.walk_speed * SPRINT_MARGIN else WALK


## A human player (no wings): resting, walking, running, swimming; a jump
## or a fall is walking.
static func of_human(def: HumanPlayerDef, mode: int, horizontal_speed: float) -> int:
	if mode == DragonMode.SWIM:
		return SWIM_SPRINT if horizontal_speed > def.swim_speed * SPRINT_MARGIN else SWIM
	if mode == DragonMode.AIR:
		return WALK
	if horizontal_speed < REST_SPEED:
		return REST
	return RUN if horizontal_speed > def.walk_speed * SPRINT_MARGIN else WALK


static func of_dragon(d: Dragon) -> int:
	return of(d.def, d.motion.mode, d.motion.flapping, d.motion.horizontal_speed(), d.motion.velocity.length(), d.is_resting(), d.vitals.asleep)


static func drain(activity: int) -> float:
	return DRAIN[activity]


## Stamina per second this activity costs (0 = it recovers instead).
static func stamina_cost(def: BodyDef, activity: int) -> float:
	match activity:
		RUN:
			return def.run_stamina
		SWIM:
			return def.swim_stamina
		SWIM_SPRINT:
			return def.swim_sprint_stamina
		FLAP:
			return def.flap_stamina
		FLAP_SPRINT:
			return def.flap_sprint_stamina
		CLIMB:
			return def.climb_stamina
		CLIMB_SPRINT:
			return def.climb_sprint_stamina
		HANG:
			return def.hang_stamina
	return 0.0
