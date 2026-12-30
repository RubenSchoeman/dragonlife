class_name NestSurvey
extends RefCounted
## What a spot is like as a nesting place: biome, temperature, how enclosed
## and how deep it is, how far the water. Measured from the terrain formula
## and a terrain function (negative = solid; `World.terrain_sdf`: the formula
## with the dug holes), so the server and every client get the same answer
## and nothing needs loaded voxels. Scored by NestRules.
## See docs/design/nesting.md.

## Rays for the enclosure reach this far (m), in steps of STEP...
const REACH := 14.0
const STEP := 1.0
## ...from this high above the nest floor (m).
const EYE := 1.5
## Rays per ring, and the rings' angles above level (radians).
const RING_RAYS := 8
const RING_PITCH: Array[float] = [0.0, 0.61, 1.13]
## Two more rays go almost straight up, leaning this much (radians).
const TOP_LEAN := 0.12
## Water further than this is not looked for (m).
const WATER_LIMIT := 400.0
## Rings of the water search are this far apart (m), with this many points.
const WATER_RING := 20.0
const WATER_POINTS := 16
## The floor is looked for this far below and above a point (m).
const FLOOR_DROP := 4.0
const FLOOR_RISE := 2.0
## Flatness: floor heights at the spot and FLAT_POINTS round it,
## FLAT_RADIUS m out (inside the flat part of a grown dragon's levelled disc,
## so one sweep can make a spot flat).
const FLAT_RADIUS := 2.5
const FLAT_POINTS := 8

## The nest floor (world position).
var position := Vector3.ZERO
var biome: StringName = &""
## Effective temperature (about -1 cold .. 1 hot).
var temperature := 0.0
## Share of the rays that ended in the ground (0 open .. 1 closed).
var enclosure := 0.0
## Metres of the floor below the land surface above it (0 on the surface).
var depth := 0.0
## Distance to drinkable water (m), INF when none within the search.
var water := INF
## In an ancient tree's crown: its shelter needs count as met (NestRules).
var in_ancient_tree := false
## The biome that tree grows in (&"" when not in a crown): in a tree of its
## own land a species' land, warmth and water count as met too (NestRules).
var tree_biome: StringName = &""
## Highest minus lowest floor round the spot (m; 0 = flat). See `flatness_at`.
var flatness := 0.0


## Measures the spot at `pos` (a point on or just above the nest floor).
## `sdf`: func(Vector3) -> float, negative inside the ground. Water is
## looked for out to `water_reach`. `crown_biome`: func(Vector3) ->
## StringName, the biome of the ancient tree whose crown holds the point, &""
## when none (none given: never in a crown).
static func measure(shape: TerrainShape, biomes: BiomeSet, sdf: Callable, pos: Vector3, water_reach: float = WATER_LIMIT,
		crown_biome: Callable = Callable()) -> NestSurvey:
	var s := NestSurvey.new()
	var floor_y := floor_height(sdf, pos)
	s.position = Vector3(pos.x, floor_y, pos.z)
	var v := shape.sample(pos.x, pos.z)
	var b := biomes.classify(v[0], v[1], v[2], v[3])
	s.biome = b.id if b != null else &""
	s.temperature = v[1]
	s.depth = maxf(v[0] - floor_y, 0.0)
	s.enclosure = enclosure_at(sdf, s.position + Vector3.UP * EYE)
	s.water = water_distance(shape, Vector2(pos.x, pos.z), minf(water_reach, WATER_LIMIT))
	if crown_biome.is_valid():
		s.tree_biome = crown_biome.call(s.position + Vector3.UP * 0.5)
	s.in_ancient_tree = s.tree_biome != &""
	s.flatness = flatness_at(sdf, s.position)
	return s


## How uneven the floor round `spot` (a nest floor) is: the highest minus
## the lowest floor of the ring (edits count: `sdf` is the terrain with
## them). A grid point inside rock (a wall) is left out; one over a drop
## deeper than FLOOR_DROP counts as that drop.
static func flatness_at(sdf: Callable, spot: Vector3) -> float:
	var lo := spot.y
	var hi := spot.y
	for i in FLAT_POINTS + 1:
		var at := spot
		if i > 0:
			var a := TAU * (i - 1) / FLAT_POINTS
			at += Vector3(cos(a), 0.0, sin(a)) * FLAT_RADIUS
		var y := floor_or_nan(sdf, at)
		if is_nan(y):
			if float(sdf.call(at + Vector3.UP * 0.5)) < 0.0:
				continue  # in a wall
			y = spot.y - FLOOR_DROP
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return hi - lo


## Height of the floor under `pos`: the ground met going down from a little
## above it (within FLOOR_DROP), or, when `pos` is inside the ground, the
## first air above it (within FLOOR_RISE). `pos.y` when neither is found.
static func floor_height(sdf: Callable, pos: Vector3) -> float:
	var y := floor_or_nan(sdf, pos)
	return pos.y if is_nan(y) else y


## As `floor_height`, NAN when neither is found.
static func floor_or_nan(sdf: Callable, pos: Vector3) -> float:
	var p := pos + Vector3.UP * 0.5
	if float(sdf.call(p)) < 0.0:
		var up := 0.0
		while up < FLOOR_RISE:
			up += 0.25
			if float(sdf.call(p + Vector3.UP * up)) >= 0.0:
				return p.y + up
		return NAN
	var down := 0.0
	while down < FLOOR_DROP + 0.5:
		down += 0.25
		if float(sdf.call(p + Vector3.DOWN * down)) < 0.0:
			# Between the last two samples: halve twice.
			var hi := down - 0.25
			var lo := down
			for i in 3:
				var mid := (hi + lo) * 0.5
				if float(sdf.call(p + Vector3.DOWN * mid)) < 0.0:
					lo = mid
				else:
					hi = mid
			return p.y - (hi + lo) * 0.5
	return NAN


## The directions the enclosure is measured in (unit vectors).
static func ray_directions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for ring in RING_PITCH.size():
		var pitch := RING_PITCH[ring]
		for i in RING_RAYS:
			# Every second ring is turned half a step.
			var yaw := TAU * (i + 0.5 * (ring % 2)) / RING_RAYS
			out.append(Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)))
	out.append(Vector3(sin(TOP_LEAN), cos(TOP_LEAN), 0.0))
	out.append(Vector3(-sin(TOP_LEAN), cos(TOP_LEAN), 0.0))
	return out


## Share of the rays from `eye` that end in the ground within REACH.
static func enclosure_at(sdf: Callable, eye: Vector3) -> float:
	var dirs := ray_directions()
	var hits := 0
	for dir in dirs:
		var t := STEP
		while t <= REACH:
			if float(sdf.call(eye + dir * t)) < 0.0:
				hits += 1
				break
			t += STEP
	return float(hits) / dirs.size()


## Distance from `pos` (x, z) to water at least NestSites.WATER_DEPTH deep,
## looked for on rings out to `reach`; INF when there is none.
static func water_distance(shape: TerrainShape, pos: Vector2, reach: float) -> float:
	if shape.water_depth_at(pos.x, pos.y) >= NestSites.WATER_DEPTH:
		return 0.0
	var r := WATER_RING
	while r <= reach + 0.01:
		for i in WATER_POINTS:
			var angle := TAU * i / WATER_POINTS
			var p := pos + Vector2(cos(angle), sin(angle)) * r
			if shape.water_depth_at(p.x, p.y) >= NestSites.WATER_DEPTH:
				return r
		r += WATER_RING
	return INF
