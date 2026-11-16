class_name HuntRules
extends RefCounted
## The hunt sense: when it may be used, how long it lasts and rests, who it
## reaches, and how brightly what it reaches glows. Plain rules (no scene
## tree); times are seconds on one clock. See docs/design/hunting.md.

## Seconds the glow takes to come up, and to fade at the end.
const FADE_IN := 0.25
const FADE_OUT := 1.0
## Seconds after a sense ends that what it marked still counts as hunted.
const MARK_KEEP := 120.0
## Pulses a second, and how deep a pulse dips (share of full).
const PULSE_RATE := 1.2
const PULSE_DEPTH := 0.25


## Why a sense started at `now` is refused ("" = it may start). `rest_until`:
## when the last one's rest ends (-INF for none).
static func refusal(is_egg: bool, dead: bool, now: float, rest_until: float) -> String:
	if dead:
		return "You are dead"
	if is_egg:
		return "An egg cannot hunt"
	if now < rest_until:
		return "Your senses need rest (%d s)" % ceili(rest_until - now)
	return ""


## When a sense started at `started` stops resting.
static func rest_until(started: float, seconds: float, cooldown: float) -> float:
	return started + seconds + cooldown


## Whether a sense started at `started` lasting `seconds` is on at `now`.
static func active(now: float, started: float, seconds: float) -> bool:
	return now >= started and now < started + seconds


## Whether something at `at` is within `reach` of `from`.
static func in_range(from: Vector3, at: Vector3, reach: float) -> bool:
	return from.distance_squared_to(at) <= reach * reach


## Until when an animal marked by a sense started at `started` lasting
## `seconds` counts as hunted.
static func mark_until(started: float, seconds: float) -> float:
	return started + seconds + MARK_KEEP


## Whether a mark kept until `until` (or -INF for none) counts at `now`.
static func marked(now: float, until: float) -> bool:
	return now <= until


## How brightly the lit glow at `now` (0..1): up over FADE_IN, a gentle
## pulse, down over the last FADE_OUT; 0 outside the sense.
static func glow(now: float, started: float, seconds: float) -> float:
	if not active(now, started, seconds):
		return 0.0
	var t := now - started
	var left := started + seconds - now
	var envelope := minf(clampf(t / FADE_IN, 0.0, 1.0), clampf(left / FADE_OUT, 0.0, 1.0))
	var pulse := 1.0 - PULSE_DEPTH * 0.5 * (1.0 - cos(t * TAU * PULSE_RATE))
	return envelope * pulse


## Whether an NPC dragon named `npc_name` of `npc_species` is family of the
## player `me` of `my_species`, whose nest is `nest` (may be null): its mate,
## eggs and young, or its mother. Family is not lit.
static func is_family(npc_name: String, npc_species: StringName, me: String, my_species: StringName, nest: BuiltNest) -> bool:
	if npc_name == MotherService.NAME and npc_species == my_species:
		return true
	var owners := PackedStringArray([me])
	if nest != null:
		owners = nest.owners()
	for o in owners:
		if npc_name.begins_with(o + "'s "):
			return true
	return false
