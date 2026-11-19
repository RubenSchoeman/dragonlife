class_name RideRules
extends RefCounted
## A human player on a horse: which horses it may get on, how fast a horse
## carries it, how a hit is shared between horse and rider, how hard a
## thrown rider lands and how hard a couched lance strikes. Plain static
## rules. See docs/design/human_player.md ("Part D").

## Rideable kinds the body state can tell apart (DragonState kind bits).
const MAX_KINDS := 3
## A horse within this (m, flat) of the player can be got on.
const MOUNT_REACH := 3.0
## The move keys trot at this share of the horse's gallop; sprint gallops.
const TROT := 0.45
## Speeding up and slowing down (m/s²).
const ACCEL := 6.0
## Share of a hit on a mounted player the horse takes.
const HORSE_SHARE := 0.7
## A thrown rider lands as if it fell at this share of the riding speed.
const THROW := 0.75
## A horse wades into water no deeper than this share of its height.
const WADE := 0.5
## Mounted collision capsule.
const RADIUS := 0.55
const RIDER_HEIGHT := 0.9
## The rider's chest above the saddle (m): where its blows start.
const CHEST := 0.6


## The rideable animal kinds, sorted by id (the body state sends an index).
static func kinds() -> Array[FaunaDef]:
	var out: Array[FaunaDef] = []
	for def: FaunaDef in ContentRegistry.all("fauna"):
		if def.rideable:
			out.append(def)
	return out


## 1.. for a rideable kind (0: none or unknown).
static func kind_index(def: FaunaDef) -> int:
	if def == null:
		return 0
	var list := kinds()
	for i in list.size():
		if list[i].id == def.id:
			return mini(i + 1, MAX_KINDS)
	return 0


## The kind of index `i` (null: on foot).
static func kind_of(i: int) -> FaunaDef:
	var list := kinds()
	return list[i - 1] if i >= 1 and i <= list.size() else null


## Tame: a castle's stable horse or one a player left.
static func is_tame(c: Creature) -> bool:
	return c.tame or (c.castle != &"" and c.def.behaviour != FaunaDef.HUMAN)


## Whether a human player at `at` may get on `c` now.
static func can_mount(c: Creature, at: Vector3) -> bool:
	if c == null or not c.def.rideable or not c.is_alive() or not is_tame(c):
		return false
	if c.mount_id != 0 or c.held_by != 0 or c.state == Creature.State.HELD:
		return false
	return Vector2(c.position.x - at.x, c.position.z - at.z).length() <= MOUNT_REACH


## The nearest horse in `creatures` a player at `at` may get on (null: none).
static func nearest(creatures: Array, at: Vector3) -> Creature:
	var best: Creature = null
	var best_d := INF
	for c: Creature in creatures:
		if not can_mount(c, at):
			continue
		var d := Vector2(c.position.x - at.x, c.position.z - at.z).length()
		if d < best_d:
			best_d = d
			best = c
	return best


## Flat speed (m/s) a horse carries its rider: a trot, or a gallop with sprint.
static func speed(horse: FaunaDef, gallop: bool) -> float:
	return horse.run_speed * (1.0 if gallop else TROT)


## A hit of `amount` on a mounted player: [horse's share, rider's share].
static func split(amount: float) -> Array[float]:
	var horse := amount * HORSE_SHARE
	return [horse, amount - horse]


## What a rider of `def` thrown at `riding_speed` (m/s) loses.
static func throw_damage(def: BodyDef, riding_speed: float) -> float:
	return Vitals.fall_damage(def, riding_speed * THROW)


## Water deeper than this (m) a horse will not go into.
static func wade_depth(horse: FaunaDef, scale: float = 1.0) -> float:
	return horse.height * scale * WADE


## Height of the saddle (the rider's hips) over the ground.
static func saddle_height(horse: FaunaDef, scale: float = 1.0) -> float:
	return horse.height * scale * MountRules.SADDLE


## A couched lance of `weapon` striking at `riding_speed` on a horse whose
## gallop is `gallop`: 0 under its `charge_min_speed`.
static func lance_damage(weapon: WeaponDef, riding_speed: float, gallop: float) -> float:
	if riding_speed < weapon.charge_min_speed:
		return 0.0
	return weapon.damage * clampf(riding_speed / maxf(gallop, 0.1), 0.0, 1.0)
