class_name FireRules
extends RefCounted
## Wildfire numbers and rules: how long fires burn, how far and how readily
## they pass on, what touching one does, and where its flames are drawn.
## Plain rules, no scene tree. See docs/design/abilities.md, "Wildfire".

## Burning ground where a fire breath hits: seconds, reach (m), flame height (m).
const GROUND_SECONDS := 20.0
const GROUND_RADIUS := 1.6
const GROUND_HEIGHT := 1.8
## Fresh burning ground does no harm for this long (it is catching).
const CATCH_SECONDS := 1.0
## A breath hitting within this of burning ground feeds it instead of
## lighting another (m).
const MERGE_DISTANCE := 2.5
## A plant must burn this long before it passes the fire on (s).
const SPREAD_DELAY := 4.0
## Spread passes, seconds apart.
const SPREAD_EVERY := 1.0
## Chance a second that a burning plant lights a fully flammable neighbour
## right next to it (falls off to 0 at its reach).
const SPREAD_PER_SECOND := 0.12
## Chance a second that burning ground lights a fully flammable plant in reach.
const GROUND_LIGHT_PER_SECOND := 0.35
## Chance per breath hit pass (10 a second) that a fully flammable plant in
## the cone catches.
const BREATH_LIGHT := 0.35
## Touching a fire: damage a second, then burning for a while after.
const CONTACT_DPS := 12.0
const AFTER_BURN_DPS := 4.0
const AFTER_BURN_SECONDS := 3.0
## Default limits (the `fire` console command changes them): plants one
## blaze may light over its life, fires burning at once, burnt plants kept.
const MAX_BLAZE := 40
const MAX_FIRES := 300
const MAX_BURNT := 4000
## Seconds a burnt plant takes to grow back.
const BURNT_REGROW := 1800.0
## Spatial hash cell (m), and the widest thing that can touch a fire (m).
const HASH_CELL := 8.0
const TARGET_SLACK := 4.0


## How far a burning plant of this size passes its fire (m, foot to foot).
static func spread_reach(scale: float) -> float:
	return 2.0 + 2.0 * scale


## Reach round the foot of a burning plant (m): a tree's crown, a bush.
static func plant_radius(def: FloraDef, scale: float) -> float:
	return (1.0 if def.climbable else 0.6) * scale


## How high a burning plant's flames reach over its foot (m).
static func plant_height(def: FloraDef, scale: float) -> float:
	return (def.trunk_height + 1.0) * scale if def.climbable else 1.2 * scale


## Chance in `dt` seconds that a fire at `dist` m lights a plant of
## `flammability`; 0 at `reach` and beyond. `per_second`: the chance right
## next to it; `ratio`: the spread setting.
static func light_chance(per_second: float, flammability: float, dist: float, reach: float, dt: float, ratio: float) -> float:
	if dist >= reach or flammability <= 0.0:
		return 0.0
	return clampf(per_second * flammability * (1.0 - maxf(dist, 0.0) / reach) * ratio * dt, 0.0, 1.0)


## Whether a body of radius `r` centred at `point` touches fire `spot`.
static func touches(spot: FireSpot, point: Vector3, r: float) -> bool:
	var dx := point.x - spot.position.x
	var dz := point.z - spot.position.z
	var reach := spot.radius + r
	if dx * dx + dz * dz > reach * reach:
		return false
	return point.y >= spot.position.y - 1.0 - r and point.y <= spot.position.y + spot.height + r


## Whether fire `spot` hurts yet at `now` (fresh ground is still catching).
static func is_hot(spot: FireSpot, now: float) -> bool:
	return spot.is_plant() or now - spot.started >= CATCH_SECONDS


## Wildfire damage in `dt` seconds to something that shrugs off `resist`.
static func contact_damage(dt: float, resist: float = 0.0) -> float:
	return CONTACT_DPS * dt * (1.0 - clampf(resist, 0.0, 1.0))


## Where a fire's flames are drawn: [Vector4(x, y, z, size)], offsets from
## its foot. Ground: four low flames; a tree: one by the trunk and eight up
## through the foliage (narrowing toward the top); a bush: three on it. Same
## on every machine.
static func flames(spot: FireSpot) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var turn := float(spot.id % 17) * 0.37
	if not spot.is_plant():
		for i in 4:
			var a := turn + TAU * i / 4.0
			out.append(Vector4(cos(a) * spot.radius * 0.5, 0.0, sin(a) * spot.radius * 0.5, 1.3 - 0.15 * i))
		return out
	var h := spot.height
	if h > 3.0 * spot.scale:
		out.append(Vector4(0.0, h * 0.1, 0.0, 0.9 * spot.scale))
		for i in 8:
			var k := i / 7.0
			var a := turn + 2.4 * i  # golden-angle turns: spread round the crown
			var r := spot.radius * 1.4 * (1.0 - 0.55 * k)
			out.append(Vector4(cos(a) * r, h * (0.35 + 0.5 * k), sin(a) * r, 1.6 * spot.scale * (1.0 - 0.35 * k)))
	else:
		for i in 3:
			var a := turn + TAU * i / 3.0
			out.append(Vector4(cos(a) * spot.radius * 0.4, h * 0.15, sin(a) * spot.radius * 0.4, 1.0 * spot.scale))
	return out


## Hash cell of a point.
static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / HASH_CELL), floori(p.z / HASH_CELL))
