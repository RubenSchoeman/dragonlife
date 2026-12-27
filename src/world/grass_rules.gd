class_name GrassRules
extends RefCounted
## The grass's rules (plain, unit-tested): how it thins out with distance,
## which detail level a tile is drawn with, and how dragons push it.
## grass.gdshader repeats `keep`, `widen`, `bend` and the pusher layout:
## change both together. See docs/design/grass.md.

## Every blade is drawn within this distance (m).
const NEAR := 24.0
## Full density, blades per m² (× the biome's grass_density).
const DENSITY := 24.0
## Side of a tile (m) and the blades a full tile holds.
const TILE := 16.0
const TILE_BLADES := 6144
## Detail levels: level k holds the first TILE_BLADES / 4^k blades.
const LEVELS := 6
## Far blades are drawn at most this many times wider.
const MAX_WIDEN := 8.0
## The share of the range over which blades sink into the ground at its end.
const FAR_FADE := 0.15
## Patches: how the cover maps onto the noise (its values cluster round 0)
## and how soft their edges are (in noise units).
const PATCH_SPREAD := 0.5
const PATCH_EDGE := 0.04
## A blade lies almost flat at this bend.
const MAX_BEND := 1.3

## Dragons push grass only this close to the camera, and at most this many.
const PUSH_RANGE := 120.0
const MAX_PUSHERS := 16
## Speed (m/s) at which a passing dragon starts and fully bends grass.
const PUSH_SPEED_MIN := 3.0
const PUSH_SPEED_FULL := 14.0
## Flattening under a dragon standing or walking slowly on grass.
const CONTACT := 0.3
## Downdraft: reaches the ground from this many wingspans up.
const FLAP_REACH := 4.0


## Share of blades kept at distance `d` (m): 1 near, then (NEAR / d)², so
## the screen holds about as many blades at every distance.
static func keep(d: float) -> float:
	if d <= NEAR:
		return 1.0
	var r := NEAR / d
	return r * r


## How many times wider a kept blade is drawn at distance `d`.
static func widen(d: float) -> float:
	return minf(1.0 / sqrt(keep(d)), MAX_WIDEN)


## Blades in a tile drawn at detail level `level`.
static func level_blades(level: int) -> int:
	return TILE_BLADES >> (2 * level)


## The coarsest level that still holds every blade a tile whose nearest
## point is `nearest` m away keeps (with a little slack).
static func level_for(nearest: float) -> int:
	var need := keep(nearest * 0.85) * TILE_BLADES
	var level := 0
	while level + 1 < LEVELS and level_blades(level + 1) >= need:
		level += 1
	return level


## Height scale of a blade at distance `d` with draw range `range_m`: 1,
## falling to 0 over the last FAR_FADE of the range.
static func far_fade(d: float, range_m: float) -> float:
	return clampf((range_m - d) / (range_m * FAR_FADE), 0.0, 1.0)


## The pusher a dragon makes, or {} when it pushes no grass.
## `pos`: its feet; `velocity` (m/s); `ground_y` under it; `length` and
## `wingspan` in metres; `flap` 0..1 (wing beats); `phase` the beat (rad).
## Returns {at: Vector3 (on the ground), radius, dir: Vector2 (its path),
## strength, flap_radius, flap, phase}.
static func push(pos: Vector3, velocity: Vector3, ground_y: float, length: float, wingspan: float,
		flap: float, phase: float = 0.0) -> Dictionary:
	var above := maxf(pos.y - ground_y, 0.0)
	var speed := velocity.length()
	var low := 1.0 - smoothstep(0.6 * length, 1.5 * length, above)
	var moving := smoothstep(PUSH_SPEED_MIN, PUSH_SPEED_FULL, speed) * low
	var contact := CONTACT * (1.0 - smoothstep(0.2 * length, 0.6 * length, above))
	var strength := maxf(moving, contact)
	var reach := FLAP_REACH * wingspan
	var height_share := clampf(above / reach, 0.0, 1.0)
	var down := clampf(flap, 0.0, 1.0) * (1.0 - height_share)
	if strength < 0.01 and down < 0.01:
		return {}
	var flat := Vector2(velocity.x, velocity.z)
	return {
		"at": Vector3(pos.x, ground_y, pos.z),
		"radius": 1.3 * length,
		"dir": flat.normalized() if flat.length() > 0.1 else Vector2.ZERO,
		"strength": strength,
		"flap_radius": wingspan * lerpf(1.0, 2.5, height_share),
		"flap": down,
		"phase": phase,
	}


## The bend (a horizontal lean, length up to MAX_BEND) one pusher gives a
## blade whose root is at `root` (x, z). Same maths as grass.gdshader.
static func bend(p: Dictionary, root: Vector2) -> Vector2:
	var at: Vector3 = p["at"]
	var off := root - Vector2(at.x, at.z)
	var dist := off.length()
	var dir: Vector2 = p["dir"]
	var out := off / dist if dist > 0.001 else dir
	var b := Vector2.ZERO
	var rm: float = p["radius"]
	if rm > 0.0:
		var f := clampf(1.0 - dist / rm, 0.0, 1.0)
		var push_dir := out + dir * 0.6
		if push_dir.length() > 0.001:
			b += push_dir.normalized() * float(p["strength"]) * f * f
	var rf: float = p["flap_radius"]
	if rf > 0.0:
		var f2 := clampf(1.0 - dist / rf, 0.0, 1.0)
		var pulse := 0.65 + 0.35 * sin(float(p["phase"]) - dist * 0.9)
		b += out * float(p["flap"]) * f2 * f2 * pulse
	return b


## Total bend of wind and pushers, capped at MAX_BEND.
static func total_bend(wind: Vector2, pushers: Array, root: Vector2) -> Vector2:
	var b := wind
	for p: Dictionary in pushers:
		b += bend(p, root)
	return b.limit_length(MAX_BEND)


## The noise the grass patches are cut from (the same on every machine for
## a seed). Sample it at (x, z) / patch size: values about -1..1.
static func patch_noise(world_seed: int) -> ZN_FastNoiseLite:
	var n := ZN_FastNoiseLite.new()
	n.seed = (world_seed * 1000003 + 977 * 7919) & 0x7fffffff
	n.noise_type = ZN_FastNoiseLite.TYPE_OPEN_SIMPLEX_2
	n.period = 1.0
	n.fractal_type = ZN_FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 3
	return n


## How far a point is inside a patch, 0 (between patches) .. 1, for patch
## noise value `n` and the share of the ground the patches cover. The edge is
## soft over PATCH_EDGE of the noise.
static func patch(n: float, cover: float) -> float:
	if cover >= 1.0:
		return 1.0
	if cover <= 0.0:
		return 0.0
	var threshold := (0.5 - cover) * PATCH_SPREAD
	return smoothstep(threshold - PATCH_EDGE, threshold + PATCH_EDGE, n)


## A biome's [density share, height] at a point `inside` a patch (0..1):
## full in the patches, the between shares outside them.
static func patched(density: float, height: float, inside: float, between_density: float,
		between_height: float) -> Vector2:
	return Vector2(density * lerpf(between_density, 1.0, inside), height * lerpf(between_height, 1.0, inside))


## A biome's grass density at a texel: its grass_density, faded out on
## steep slopes (rise over run) and at the water's edge (`h` over sea).
static func texel_density(biome_density: float, slope: float, h: float) -> float:
	if biome_density <= 0.0:
		return 0.0
	var dry := smoothstep(0.2, 0.8, h - TerrainShape.SEA_LEVEL)
	return biome_density * (1.0 - smoothstep(0.55, 0.9, slope)) * dry


## The grass at one point (0..1 of a full cover) from its biome alone, with
## the biome's patches and the water's edge (no slope, no blend across
## biome edges): what the server's wildfire burns (FireService). `noise` is
## patch_noise for the seed; `h` the ground height.
static func point_density(biome: BiomeDef, noise: ZN_FastNoiseLite, x: float, z: float, h: float) -> float:
	if biome == null or biome.grass_density <= 0.0:
		return 0.0
	var d := biome.grass_density
	if biome.grass_patch_size > 0.0 and noise != null:
		var inside := patch(noise.get_noise_2d(x / biome.grass_patch_size, z / biome.grass_patch_size), biome.grass_patch_cover)
		d = patched(d, 1.0, inside, biome.grass_between_density, 1.0).x
	return texel_density(d, 0.0, h)
