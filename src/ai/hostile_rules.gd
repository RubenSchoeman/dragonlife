class_name HostileRules
extends RefCounted
## What a mate or young told to attack goes for (plain; OrderService
## builds the candidates). Hostiles are what hurt the owner or its family
## lately, raiders, NPC humans attacking dragons and wild dragons attacking
## the family; what the owner itself struck lately comes first (the owner's
## target: what it fights). Keys: a creature's id (positive) or a body's
## -net id (as FaunaSim.dragon_foes).
## See docs/design/kin.md, decision 9 and "Task c3 — plan".

## Seconds a blow is remembered (as AggressionRules.GRUDGE_SECONDS).
const GRUDGE := 30.0
## Hostiles within this distance of the owner are taken on (m).
const RANGE := 60.0
## The one it fights is kept while within this distance of the owner (m).
const LEASH := 90.0


static func creature_key(id: int) -> int:
	return id


static func body_key(net_id: int) -> int:
	return -net_id


static func is_body(key: int) -> bool:
	return key < 0


## A candidate: `key`, `pos` and what it did.
static func candidate(key: int, pos: Vector3, struck := false, hurt_family := false, raider := false,
		attacks_dragon := false, attacks_family := false) -> Dictionary:
	return {"key": key, "pos": pos, "struck": struck, "hurt_family": hurt_family, "raider": raider,
			"attacks_dragon": attacks_dragon, "attacks_family": attacks_family}


static func is_hostile(c: Dictionary) -> bool:
	return bool(c.get("struck", false)) or bool(c.get("hurt_family", false)) or bool(c.get("raider", false)) \
			or bool(c.get("attacks_dragon", false)) or bool(c.get("attacks_family", false))


## The key of the one to fight (0 = none): what the owner struck (nearest
## first) within LEASH, then `current` while still hostile within LEASH,
## then the nearest hostile within RANGE of `owner`.
static func pick(cands: Array[Dictionary], owner: Vector3, current: int = 0) -> int:
	var best := 0
	var best_d := INF
	for c in cands:
		var dist := OrderRules.flat(c["pos"], owner)
		if bool(c.get("struck", false)) and dist <= LEASH and dist < best_d:
			best_d = dist
			best = int(c["key"])
	if best != 0:
		return best
	for c in cands:
		if int(c["key"]) == current and current != 0 and is_hostile(c) and OrderRules.flat(c["pos"], owner) <= LEASH:
			return current
	for c in cands:
		var dist := OrderRules.flat(c["pos"], owner)
		if is_hostile(c) and dist <= RANGE and dist < best_d:
			best_d = dist
			best = int(c["key"])
	return best


## Whether a remembered blow at `at` (seconds) is still held at `now`.
static func remembered(at: float, now: float) -> bool:
	return now - at <= GRUDGE
