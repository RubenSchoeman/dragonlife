class_name OrderRules
extends RefCounted
## The orders a player gives its family (the radial menu; OrderService):
## a mate or a young dragon goes home (what it did before orders: the
## nest), follows its owner, stays where it was told, or follows and
## attacks the hostiles near its owner (HostileRules). Plain: where an
## ordered dragon goes, where it belongs (its spawn and despawn checks)
## and how an order is written in its saved record.
## See docs/design/kin.md, decision 9 and "Task c3 — plan".

const HOME := &"home"
const FOLLOW := &"follow"
const STAY := &"stay"
const ATTACK := &"attack"
const ORDERS: Array[StringName] = [HOME, FOLLOW, STAY, ATTACK]

## A mate keeps this far from the owner it follows (m).
const MATE_KEEP := 8.0
## Further than this from the owner a follower runs (m).
const RUN_GAP := 15.0
## A follower further than this from its owner (m) is put down near it.
const CATCH_UP := 250.0
## It puts itself down this far behind its owner (m).
const CATCH_UP_BEHIND := 10.0
## At its stay spot within this distance (m).
const STAY_ARRIVE := 2.0


static func valid(order: StringName) -> bool:
	return order in ORDERS


## The order an emote gives (&"" for the mating call or an unknown emote).
static func of_emote(emote: StringName) -> StringName:
	var o := EmoteRules.order_of(emote)
	return o if valid(o) else &""


## Whether `order` has it go with its owner.
static func follows(order: StringName) -> bool:
	return order == FOLLOW or order == ATTACK


## Whether a dragon takes orders: it walks (no egg) and is not a grown
## young leaving the nest.
static func obeys(is_egg: bool, leaving: bool) -> bool:
	return not is_egg and not leaving


## The order kept in a saved record (a mate dict or a young record).
static func read(rec: Dictionary) -> StringName:
	var o := StringName(str(rec.get("order", HOME)))
	return o if valid(o) else HOME


## Where a record's dragon was told to stay (Vector3.INF = nowhere).
static func read_stay(rec: Dictionary) -> Vector3:
	var a: Variant = rec.get("stay_at", [])
	if a is Array and (a as Array).size() == 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.INF


## Who gave a record's order ("" = its nest's owner).
static func read_by(rec: Dictionary) -> String:
	return str(rec.get("order_by", ""))


## Writes `order` (and the stay spot for `stay`; `by`: the player that
## gave it, whom it follows) into a saved record.
static func write(rec: Dictionary, order: StringName, stay_at: Vector3 = Vector3.INF, by: String = "") -> void:
	rec["order"] = String(order)
	if by != "" and order != HOME:
		rec["order_by"] = by
	else:
		rec.erase("order_by")
	if order == STAY and stay_at != Vector3.INF:
		rec["stay_at"] = [snappedf(stay_at.x, 0.01), snappedf(stay_at.y, 0.01), snappedf(stay_at.z, 0.01)]
	else:
		rec.erase("stay_at")


## Where an ordered dragon belongs: its stay spot, its owner (following,
## the owner in the game) or its nest.
static func anchor(order: StringName, nest: Vector3, stay_at: Vector3, owner: Vector3, owner_here: bool) -> Vector3:
	if order == STAY and stay_at != Vector3.INF:
		return stay_at
	if follows(order) and owner_here:
		return owner
	return nest


## How it goes with its owner: {"target" (INF = stand), "fly", "run"}.
## An owner in the air it flies after (round it) when it can fly. On the
## ground it stands within `keep` m and, further, walks (runs past
## RUN_GAP) to half that distance short of it; in the air with its owner
## down, it lands there.
static func escort(me: Vector3, on_ground: bool, can_fly: bool, owner: Vector3, owner_airborne: bool, keep: float) -> Dictionary:
	var gap := flat(me, owner)
	var out := {"target": Vector3.INF, "fly": false, "run": gap > RUN_GAP}
	if can_fly and owner_airborne:
		out["fly"] = true
		out["target"] = owner
		return out
	if gap > keep or not on_ground:
		var away := Vector3(me.x - owner.x, 0.0, me.z - owner.z)
		away = away.normalized() if away.length() > 0.01 else Vector3.BACK
		out["target"] = owner + away * keep * 0.5
	return out


## Whether a follower this far from its owner is put down near it.
static func must_catch_up(me: Vector3, owner: Vector3) -> bool:
	return flat(me, owner) > CATCH_UP


## Where a follower is put down near its owner: CATCH_UP_BEHIND behind it,
## spread sideways by `index` (y is the owner's; the caller finds the ground).
static func catch_up_spot(owner: Vector3, owner_yaw: float, index: int) -> Vector3:
	var back := Vector3(sin(owner_yaw), 0.0, cos(owner_yaw))
	var side := Vector3(back.z, 0.0, -back.x)
	var s := float((index + 1) / 2) * (1.0 if index % 2 == 1 else -1.0) * 4.0
	return owner + back * CATCH_UP_BEHIND + side * s


static func label(order: StringName) -> String:
	match order:
		FOLLOW:
			return "follows you"
		STAY:
			return "stays"
		ATTACK:
			return "follows you and attacks"
	return "goes home"


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
