class_name FloraScatter
extends RefCounted
## Decides where flora stands. Plain class: the same seed, cell and flora type
## give the same plants on every machine, so nothing needs to be networked or
## saved. See docs/design/world.md, "Flora".

## Side of a scatter cell in metres.
const CELL := 64.0
## Floats per plant in the returned arrays: x, y, z, yaw, scale.
const STRIDE := 5


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


## Plants of the given types in one cell. Returns flora id -> PackedFloat32Array
## of [x, y, z, yaw, scale] per plant (world coordinates). Types with no plants
## in the cell are left out. The result for one type does not depend on which
## other types are asked for.
static func scatter(shape: TerrainShape, biomes: BiomeSet, flora: FloraSet, defs: Array[FloraDef], cell: Vector2i) -> Dictionary:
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
