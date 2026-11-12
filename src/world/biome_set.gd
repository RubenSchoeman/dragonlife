class_name BiomeSet
extends RefCounted
## All biomes, in priority order, and the rule that picks one for a place.
## Plain class. Loads `content/biomes/*.tres` until ContentRegistry exists (Phase 6).

const CONTENT_DIR := "res://content/biomes"

var _defs: Array[BiomeDef] = []
var _by_id := {}


static func load_content(dir_path: String = CONTENT_DIR) -> BiomeSet:
	var defs: Array[BiomeDef] = []
	for file in ContentFiles.list(dir_path):
		var def := load(file) as BiomeDef
		if def != null:
			defs.append(def)
	return BiomeSet.new(defs)


func _init(defs: Array[BiomeDef] = []) -> void:
	_defs = defs.duplicate()
	_defs.sort_custom(func(a: BiomeDef, b: BiomeDef) -> bool: return a.priority < b.priority)
	for def in _defs:
		def.ground_linear = def.ground_color.srgb_to_linear()
		def.cliff_linear = def.cliff_color.srgb_to_linear()
		_by_id[def.id] = def


func all() -> Array[BiomeDef]:
	return _defs


func get_by_id(id: StringName) -> BiomeDef:
	return _by_id.get(id)


## The biome for the given values (see `TerrainShape.sample`). Falls back to
## the last biome in priority order; null only if the set is empty.
func classify(height: float, temperature: float, moisture: float, volcanic: float) -> BiomeDef:
	for def in _defs:
		if def.matches(height, temperature, moisture, volcanic):
			return def
	return null if _defs.is_empty() else _defs[-1]


func biome_at(shape: TerrainShape, x: float, z: float) -> BiomeDef:
	var s := shape.sample(x, z)
	return classify(s[0], s[1], s[2], s[3])


## Nearest place to `from` (x, z) in the given biome, or Vector2.INF.
func find(shape: TerrainShape, id: StringName, from: Vector2, max_radius: float = 12000.0, step: float = 96.0) -> Vector2:
	for ring in int(max_radius / step) + 1:
		for p in TerrainShape._ring_points(ring):
			var pos := from + Vector2(p) * step
			var biome := biome_at(shape, pos.x, pos.y)
			if biome != null and biome.id == id:
				return pos
	return Vector2.INF
