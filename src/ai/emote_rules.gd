class_name EmoteRules
extends RefCounted
## The emotes of the radial menu (T with a dragon targeted) and who may get which
## (plain; the menu, EmoteService and tests). An unknown dragon gets the
## mating call; family (a mate, a young of the nest, the partner player)
## gets the orders, each for the one targeted or for all the family.
## See docs/design/kin.md, decision 8 and "Task c2 — plan".

const MATING_CALL := &"mating_call"
const FOLLOW := &"follow"
const STAY := &"stay"
const HOME := &"home"
const ATTACK := &"attack"
const ALL_FOLLOW := &"all_follow"
const ALL_STAY := &"all_stay"
const ALL_HOME := &"all_home"
const ALL_ATTACK := &"all_attack"

## Relations: a dragon of the sender's family, any other dragon.
const FAMILY := &"family"
const UNKNOWN := &"unknown"

## The menus, first at the top and clockwise.
const UNKNOWN_MENU: Array[StringName] = [MATING_CALL]
const FAMILY_MENU: Array[StringName] = [FOLLOW, STAY, HOME, ATTACK, ALL_ATTACK, ALL_HOME, ALL_STAY, ALL_FOLLOW]

const LABELS := {
	MATING_CALL: "Mating call",
	FOLLOW: "Follow me",
	STAY: "Stay",
	HOME: "Go home",
	ATTACK: "Attack",
	ALL_FOLLOW: "All: follow me",
	ALL_STAY: "All: stay",
	ALL_HOME: "All: go home",
	ALL_ATTACK: "All: attack",
}
## What the icon over the sender's head says.
const ICONS := {
	MATING_CALL: "mating call!",
	FOLLOW: "follow me!",
	STAY: "stay!",
	HOME: "go home!",
	ATTACK: "attack!",
	ALL_FOLLOW: "all, follow me!",
	ALL_STAY: "all, stay!",
	ALL_HOME: "all, go home!",
	ALL_ATTACK: "all, attack!",
}

## The mating call reaches this far (m): as far as R targets a dragon, well
## past the AggressionRules.SIGHT at which a wild one notices the caller.
const CALL_RANGE := TargetRules.DRAGON_RANGE
## Orders reach as far (m).
const ORDER_RANGE := TargetRules.DRAGON_RANGE
## Seconds between two mating calls (a display and its rest).
const CALL_REST := Dragon.DISPLAY_ANIM + Dragon.DISPLAY_REST
## Mouse offset (px) inside which a release chooses nothing.
const DEAD_ZONE := 28.0
## Seconds the icon over the sender's head stays.
const ICON_SECONDS := 3.0
## Players within this distance (m) of the sender see its icon.
const SEEN_RANGE := 150.0


## The relation of a target: `family`, `unknown`, or &"" (no emotes: not a dragon).
static func relation(is_dragon: bool, family: bool) -> StringName:
	if not is_dragon:
		return &""
	return FAMILY if family else UNKNOWN


## The emotes offered for `rel`.
static func menu(rel: StringName) -> Array[StringName]:
	if rel == FAMILY:
		return FAMILY_MENU
	if rel == UNKNOWN:
		return UNKNOWN_MENU
	return []


static func allowed(rel: StringName, emote: StringName) -> bool:
	return emote in menu(rel)


static func exists(emote: StringName) -> bool:
	return LABELS.has(emote)


## Whether `emote` reaches a target `distance` m away.
static func in_range(emote: StringName, distance: float) -> bool:
	return distance <= (CALL_RANGE if emote == MATING_CALL else ORDER_RANGE)


## Whether an order goes to all the family.
static func is_all(emote: StringName) -> bool:
	return String(emote).begins_with("all_")


## The order an emote gives (`follow`, `stay`, `home`, `attack`), or &"" (the mating call).
static func order_of(emote: StringName) -> StringName:
	if emote == MATING_CALL or not exists(emote):
		return &""
	return StringName(String(emote).trim_prefix("all_"))


static func label(emote: StringName) -> String:
	return LABELS.get(emote, String(emote))


static func icon(emote: StringName) -> String:
	return ICONS.get(emote, String(emote))


## The sector (0..count-1; 0 centred at the top, then clockwise) the mouse
## `offset` from the menu's centre points at (screen y grows downward), or
## -1 inside DEAD_ZONE or with no sectors.
static func sector(offset: Vector2, count: int) -> int:
	if count <= 0 or offset.length() < DEAD_ZONE:
		return -1
	# Angle clockwise from straight up.
	var a := fposmod(atan2(offset.x, -offset.y), TAU)
	var width := TAU / count
	return int(fposmod(a + width * 0.5, TAU) / width) % count


## The direction (unit, screen space) of the middle of sector `i` of `count`.
static func sector_dir(i: int, count: int) -> Vector2:
	var a := TAU * i / maxf(count, 1)
	return Vector2(sin(a), -cos(a))
