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
## A plant whose foot stands this far inside burning ground's reach (m, plus
## half its size) catches for sure once the ground is hot: nothing stands
## unburnt in charred grass (owner play-test 2026-12-27).
const GROUND_ENGULF := 0.4
## Chance a second that burning ground lights a fully flammable plant in reach.
const GROUND_LIGHT_PER_SECOND := 0.35
## Chance per breath hit pass (10 a second) that a fully flammable plant in
## the cone catches.
const BREATH_LIGHT := 0.35
## The widest (m) a plant counts for a breath: a giant is not lit from well
## beside its trunk.
const BREATH_WIDEST := 4.5
## Touching a fire: damage a second, then burning for a while after.
const CONTACT_DPS := 12.0
const AFTER_BURN_DPS := 4.0
const AFTER_BURN_SECONDS := 3.0
## Default limits (the `fire` console command changes them): plants one
## blaze may light over its life, fires burning at once, burnt plants kept.
const MAX_BLAZE := 150
const MAX_FIRES := 300
const MAX_BURNT := 4000
## In-game days a burnt plant takes to grow back, and a knocked-down one
## (a rock spit) to stand again. Game time (WorldClock seconds): the time
## menu and `time` skip it too.
const BURNT_DAYS := 3.0
const KNOCKED_DAYS := 1.5

## Grass fires (owner request 2026-12-27): burning ground creeps through
## grass. A patch of burning grass burns this long (s) and has this reach (m).
const GRASS_SECONDS := 9.0
const GRASS_HEIGHT := 1.1
## How far apart grass fires catch (m), and the steepest step between them (m).
const GRASS_STEP := 2.6
const GRASS_MAX_RISE := 2.5
## Burning grass passes the fire on only after this long (s).
const GRASS_SPREAD_DELAY := 2.0
## Chance a second that burning ground lights the grass a step away, in full
## grass (times the grass there).
const GRASS_SPREAD_PER_SECOND := 0.6
## Grass with less than this share of the full cover does not carry fire.
const GRASS_MIN_FUEL := 0.08
## How much the wind tilts the spread: chance x (1 + this x wind along the step).
const GRASS_WIND := 0.8
## Patches of grass one blaze may burn over its life (console `fire grass`).
const MAX_BLAZE_GRASS := 300
## A burning plant sets the grass at its foot alight after this long (s).
const PLANT_LIGHTS_GRASS := 3.0

## Rain: chance a second that a fire in full rain goes out (times the rain);
## lighter rain than this does nothing. Spreading falls with the rain too.
const RAIN_DOUSE_PER_SECOND := 0.6
const RAIN_MIN := 0.05

## Charred ground: where a fire burnt (ground fires, and round the foot of a
## plant that burnt down). It stays black, then fades and the grass grows
## back over SCAR_DAYS in-game days. Scars closer than SCAR_MERGE (m) to a
## bigger one only refresh it; at most MAX_SCARS are kept (oldest go first).
const SCAR_DAYS := 3.0
const SCAR_MERGE := 1.0
const MAX_SCARS := 8000
const SCAR_CELL := 4.0
## Scar reach round a ground fire's foot (m).
const SCAR_GROUND := 2.2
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


## The part of a plant at `foot` a breath from `origin` along `dir` must meet
## to light it: a tree anywhere up its trunk (where the breath passes it), so
## a giant catches at its foot and in its crown alike; a bush at its middle.
static func breath_target(def: FloraDef, scale: float, foot: Vector3, origin: Vector3, dir: Vector3) -> Vector3:
	var height := plant_height(def, scale)
	if not def.climbable:
		return foot + Vector3.UP * 0.5 * height
	var flat := Vector2(foot.x - origin.x, foot.z - origin.z).length()
	var y := origin.y + dir.y * flat / maxf(Vector2(dir.x, dir.z).length(), 0.2)
	return Vector3(foot.x, clampf(y, foot.y + minf(0.5, height), foot.y + height), foot.z)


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


## Chance in `dt` s that burning ground lights the grass a step away:
## `fuel` grass there (0..1), `rain` 0..1, `wind_along` the wind along the
## step (-1..1), `ratio` the spread setting.
static func grass_chance(fuel: float, rain: float, wind_along: float, dt: float, ratio: float) -> float:
	if fuel < GRASS_MIN_FUEL:
		return 0.0
	var wind := maxf(1.0 + GRASS_WIND * clampf(wind_along, -1.0, 1.0), 0.0)
	return clampf(GRASS_SPREAD_PER_SECOND * fuel * (1.0 - clampf(rain, 0.0, 1.0)) * wind * ratio * dt, 0.0, 1.0)


## Chance in `dt` s that rain `rain` (0..1) puts a fire out.
static func rain_douse_chance(rain: float, dt: float) -> float:
	if rain < RAIN_MIN:
		return 0.0
	return clampf(RAIN_DOUSE_PER_SECOND * rain * dt, 0.0, 1.0)


## How black a scar is (1 .. 0) at `age` of its `life` (game seconds): black
## for the first half, then fading. scorch.gdshaderinc reads the painted value.
static func scar_char(age: float, life: float) -> float:
	return 1.0 - smoothstep(0.5, 1.0, age / maxf(life, 0.001))


## How bare of grass a scar is (1 .. 0): the grass starts growing back after
## a quarter of its life and is full a little before the end.
static func scar_bare(age: float, life: float) -> float:
	return 1.0 - smoothstep(0.25, 0.95, age / maxf(life, 0.001))


## Grass on a scar this bare or more cannot burn again (no fuel left).
const SCAR_BURNT_OUT := 0.5


## Hash cell of a point.
static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / HASH_CELL), floori(p.z / HASH_CELL))
