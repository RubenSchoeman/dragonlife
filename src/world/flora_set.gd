class_name FloraSet
extends RefCounted
## All flora types, plus what the biomes say about them. Plain class.

## Types drawn further than this are "far" types (trees).
const FAR_DRAW_DISTANCE := 200.0

var _defs: Array[FloraDef] = []
var _by_id := {}
var _max_density := {}


## Every flora type in the ContentRegistry.
static func load_content(biomes: BiomeSet) -> FloraSet:
	var defs: Array[FloraDef] = []
	defs.assign(ContentRegistry.all("flora"))
	return FloraSet.new(defs, biomes)


func _init(defs: Array[FloraDef], biomes: BiomeSet) -> void:
	_defs = defs.duplicate()
	_defs.sort_custom(func(a: FloraDef, b: FloraDef) -> bool: return String(a.id) < String(b.id))
	for def in _defs:
		_by_id[def.id] = def
		var highest := 0.0
		for biome in biomes.all():
			highest = maxf(highest, float(biome.flora.get(def.id, 0.0)))
		_max_density[def.id] = highest


func all() -> Array[FloraDef]:
	return _defs


func get_by_id(id: StringName) -> FloraDef:
	return _by_id.get(id)


## Highest density (per hectare) any biome gives this flora.
func max_density(id: StringName) -> float:
	return _max_density.get(id, 0.0)


## The far types (trees) or the near types (everything else).
func tier(far: bool) -> Array[FloraDef]:
	var out: Array[FloraDef] = []
	for def in _defs:
		if (def.draw_distance > FAR_DRAW_DISTANCE) == far:
			out.append(def)
	return out
