class_name FloraScatter
extends RefCounted
## Decides where flora stands. Plain class: the same seed, cell and flora type
## give the same plants on every machine, so nothing needs to be networked or
## saved. See docs/design/world.md, "Flora".

## Side of a scatter cell in metres.
const CELL := 64.0
## Floats per plant in the returned arrays: x, y, z, yaw, scale.
const STRIDE := 5
## No plant stands within this of a castle's footprint (m).
const CASTLE_MARGIN := 2.0


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


## Plants of the given types in one cell. Returns flora id -> PackedFloat32Array
## of [x, y, z, yaw, scale] per plant (world coordinates). Types with no plants
## in the cell are left out. The result for one type does not depend on which
## other types are asked for.
## `castles`: the castles that may reach into the cell (`castles_for`);
## no plant stands on them. Every machine must pass the same ones, as plants
## are known by their index in the cell (PlantHarvest).
static func scatter(shape: TerrainShape, biomes: BiomeSet, flora: FloraSet, defs: Array[FloraDef], cell: Vector2i,
		castles: Array[CastleSite] = []) -> Dictionary:
	var out := {}
	var rng := RandomNumberGenerator.new()
	var origin := Vector2(cell) * CELL
	for def in defs:
		var densest := flora.max_density(def.id)
		if densest <= 0.0:
			continue
		rng.seed = _seed_for(shape.world_seed, cell, def.id)
		var expected := densest * CELL * CELL / 10000.0
		var tries := int(expected)
		if rng.randf() < expected - tries:
			tries += 1
		var plants := PackedFloat32Array()
		for i in tries:
			# Always draw the same five numbers so plants do not depend on each other.
			var x := origin.x + rng.randf() * CELL
			var z := origin.y + rng.randf() * CELL
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			var size := lerpf(def.scale_min, def.scale_max, rng.randf())

			var s := shape.sample(x, z)
			var h := s[0]
			var biome := biomes.classify(h, s[1], s[2], s[3])
			if biome == null or roll * densest >= float(biome.flora.get(def.id, 0.0)):
				continue
			var water := TerrainShape.SEA_LEVEL - h
			if water > -0.3 and (def.max_water_depth <= 0.0 or water > def.max_water_depth):
				continue
			if shape.slope_at(x, z, h) > def.max_slope:
				continue
			if shape.sdf_with_height(x, h - 1.5, z, h, s[4]) > 0.0:
				continue  # cave mouth
			if _on_castle(castles, x, z):
				continue
			plants.append(x)
			plants.append(h - def.sink * size)
			plants.append(z)
			plants.append(yaw)
			plants.append(size)
		if not plants.is_empty():
			out[def.id] = plants
	return out


static func _seed_for(world_seed: int, cell: Vector2i, id: StringName) -> int:
	return (world_seed * 73856093) ^ (cell.x * 19349663) ^ (cell.y * 83492791) ^ (String(id).hash() * 2654435761)


## The castles that may reach into `cell` (none when `sites` is null).
## Works out castle cells: call on the main thread.
static func castles_for(sites: CastleSites, cell: Vector2i) -> Array[CastleSite]:
	if sites == null:
		return []
	var out := sites.touching(Rect2(Vector2(cell) * CELL, Vector2(CELL, CELL)), CASTLE_MARGIN + CastleGround.RAMP_MAX)
	for c in out:
		c.layout()  # built here, not on a worker thread
	return out


## On a castle, near one, or on its gate ramp.
static func _on_castle(castles: Array[CastleSite], x: float, z: float) -> bool:
	for c in castles:
		if c.covers(x, z, CASTLE_MARGIN) or (c.covers(x, z, CastleGround.RAMP_MAX) and CastleGround.stand(c, x, z, -INF) > -INF):
			return true
	return false
