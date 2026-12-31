class_name CastleSites
extends RefCounted
## Where the human castles stand: worked out from the seed alone, the same on
## every machine (rule 2: never sent or saved). The world is cut into big
## cells; a hash of the cell decides whether a castle stands there, and a
## grid of spots round the cell's middle is tried: dry, in a biome humans build in,
## clear of the species' nests and the wild dragons' lairs. The flattest
## good spot wins if it is flat enough; a stone plinth as high as the
## ground's rise hides the slope (the hills are steep: even the flattest
## twentieth of dry ground rises ~10 m over a castle's width). Results are
## cached. Plain class.
## See docs/design/castles.md.

const CELL := 2500.0
## Share of the cells that try for a castle.
const CHANCE := 0.75
## Spots are tried this far each way from the cell's middle (m), so two
## castles are at least CELL - 2 * SPREAD apart...
const SPREAD := 1000.0
## ...on a grid this far apart (m), each spot shifted at random by up to
## half a step; the flattest good one is kept.
const STEP := 80.0
## Side of the footprint checked at most (m): no castle style may be bigger.
const FOOTPRINT := 56.0
## Ground samples along each side of the footprint (GRID x GRID).
const GRID := 5
## All of the footprint at least this high over the sea (m)...
const MIN_HEIGHT := 4.0
## ...and highest minus lowest ground under it at most this (m): the
## plinth's greatest height on its low side.
const MAX_BUMP := 8.0
## The plinth's top stands this far over the highest ground (m).
const PLINTH_LIFT := 0.3
## No castle within this distance of a nest or a lair (m).
const CLEARANCE := 400.0

var shape: TerrainShape
var biomes: BiomeSet
## Nest sites (x, z) castles keep clear of.
var nests: Array[Vector2] = []
## The wild dragons' lairs castles keep clear of (null: none checked).
var territories: Territories
## The castle styles (CastleDef), and the biomes any of them is built in.
var defs: Array[CastleDef] = []
var build_biomes := {}
## Side of the footprint checked (m): the biggest style's.
var footprint := FOOTPRINT
## cell -> CastleSite or null (empty).
var _cache := {}


## `p_defs` empty: every style in content/castles.
func _init(p_shape: TerrainShape, p_biomes: BiomeSet, p_nests: Array[Vector2] = [],
		p_territories: Territories = null, p_defs: Array[CastleDef] = []) -> void:
	shape = p_shape
	biomes = p_biomes
	nests = p_nests
	territories = p_territories
	if p_defs.is_empty():
		defs.assign(ContentRegistry.all("castles"))
	else:
		defs = p_defs
	footprint = 0.0
	for def in defs:
		footprint = maxf(footprint, minf(def.footprint, FOOTPRINT))
		for biome_id: Variant in def.biome_weights:
			build_biomes[StringName(str(biome_id))] = true


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


static func centre_of(cell: Vector2i) -> Vector2:
	return Vector2((cell.x + 0.5) * CELL, (cell.y + 0.5) * CELL)


static func id_of(cell: Vector2i) -> StringName:
	return StringName("%d_%d" % [cell.x, cell.y])


## Whether a cell has been worked out already (the first look at a cell
## costs a few ms).
func is_known(cell: Vector2i) -> bool:
	return _cache.has(cell)


## The castle of a cell, or null when none stands there.
func site_of(cell: Vector2i) -> CastleSite:
	if not _cache.has(cell):
		_cache[cell] = _work_out(cell)
	return _cache[cell]


## The castle with this id, or null.
func by_id(id: StringName) -> CastleSite:
	var parts := String(id).split("_")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return null
	return site_of(Vector2i(int(parts[0]), int(parts[1])))


## Every castle whose middle is within `radius` of `from` (x, z), nearest first.
func near(from: Vector3, radius: float) -> Array[CastleSite]:
	var out: Array[CastleSite] = []
	var lo := cell_of(from.x - radius, from.z - radius)
	var hi := cell_of(from.x + radius, from.z + radius)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var s := site_of(Vector2i(cx, cz))
			if s != null and flat(s.centre, from) <= radius:
				out.append(s)
	out.sort_custom(func(a: CastleSite, b: CastleSite) -> bool: return flat(a.centre, from) < flat(b.centre, from))
	return out


## Works out at most one castle cell that `near` with the same arguments still
## needs (each takes a few ms); true when none is left. For spreading the
## work over frames.
func prepare(from: Vector3, radius: float) -> bool:
	var lo := cell_of(from.x - radius, from.z - radius)
	var hi := cell_of(from.x + radius, from.z + radius)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			if not is_known(Vector2i(cx, cz)):
				site_of(Vector2i(cx, cz))
				return false
	return true


## The castle nearest `from` within `max_distance`, or null.
func nearest(from: Vector3, max_distance: float = 10000.0) -> CastleSite:
	var all := near(from, max_distance)
	return all[0] if not all.is_empty() else null


## The castles whose footprint (widened by `margin`) may reach into `rect`
## (x, z), working out the cells it needs. For FloraScatter: ask on the
## main thread, then hand the result to a worker.
func touching(rect: Rect2, margin: float = 0.0) -> Array[CastleSite]:
	var out: Array[CastleSite] = []
	var reach := footprint * 0.5 * sqrt(2.0) + margin
	var grown := rect.grow(reach)
	var lo := cell_of(grown.position.x, grown.position.y)
	var hi := cell_of(grown.end.x, grown.end.y)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var s := site_of(Vector2i(cx, cz))
			if s != null and grown.has_point(Vector2(s.centre.x, s.centre.z)):
				out.append(s)
	return out


## The castle whose footprint (widened by `margin`) covers (x, z), or null.
## Only cells already worked out are looked at, so this is cheap enough to
## ask for every plant; work out the cells first with `site_of` or `near`.
func covering(x: float, z: float, margin: float = 0.0) -> CastleSite:
	var cell := cell_of(x, z)
	# A footprint near a cell's edge may reach into the next cell.
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := cell + Vector2i(dx, dz)
			var s: CastleSite = _cache.get(c)
			if s != null and s.covers(x, z, margin):
				return s
	return null


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _work_out(cell: Vector2i) -> CastleSite:
	for placed: Dictionary in shape.placed_castles():
		var at: Vector2 = placed["at"]
		if cell_of(at.x, at.y) == cell:
			return _placed_site(cell, placed)
	if not shape.rolls_sites():
		return null
	var rng := RandomNumberGenerator.new()
	# Hashed well: neighbouring cells must not get like rolls.
	rng.seed = hash([shape.world_seed, cell.x, cell.y, 0xca57e5])
	if rng.randf() >= CHANCE:
		return null
	var yaw := rng.randf() * TAU
	var layout_seed := rng.randi()
	var style_roll := rng.randf()
	var middle := centre_of(cell)
	var best: CastleSite = null
	var n := int(SPREAD * 2.0 / STEP) + 1
	for i in n * n:
		var grid := Vector2(-SPREAD + (i % n) * STEP, -SPREAD + (i / n) * STEP)
		var jitter := Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * STEP
		var pos := middle + (grid + jitter).clampf(-SPREAD, SPREAD)
		var site := try_spot(pos, yaw, best.ground_high - best.ground_low if best != null else MAX_BUMP)
		if site != null:
			best = site
	if best != null:
		best.def = CastleDef.pick(defs, best.biome, style_roll)
		best.footprint = best.def.footprint
		best.cell = cell
		best.id = id_of(cell)
		best.layout_seed = layout_seed
	return best


## A castle at `pos` (x, z) turned by `yaw`, or null when the spot fails a
## check or its ground rises more than `max_bump` (m).
func try_spot(pos: Vector2, yaw: float, max_bump: float = MAX_BUMP) -> CastleSite:
	var s := shape.sample(pos.x, pos.y)
	if s[4] > 0.05:
		return null  # where caves open to the sky: not in the courtyard
	var biome := biomes.classify(s[0], s[1], s[2], s[3])
	if biome == null or not build_biomes.has(biome.id):
		return null
	for nest in nests:
		if nest.distance_to(pos) < CLEARANCE:
			return null
	var lo := INF
	var hi := -INF
	var half := footprint * 0.5
	for gx in GRID:
		for gz in GRID:
			var local := Vector2(lerpf(-half, half, gx / float(GRID - 1)), lerpf(-half, half, gz / float(GRID - 1)))
			var p := pos + local.rotated(yaw)
			var g := shape.sample(p.x, p.y)
			if g[0] < TerrainShape.SEA_LEVEL + MIN_HEIGHT:
				return null  # wet or a beach
			lo = minf(lo, g[0])
			hi = maxf(hi, g[0])
			if hi - lo > max_bump:
				return null
	if lair_near(pos):
		return null  # last: the first look at a territory cell is dear
	var site := CastleSite.new()
	site.yaw = yaw
	site.footprint = footprint
	site.ground_low = lo
	site.ground_high = hi
	site.base = hi + PLINTH_LIFT
	site.centre = Vector3(pos.x, site.base, pos.y)
	site.biome = biome.id
	return site


## Whether a wild dragon's lair lies within `clearance` (m) of `pos` (x, z).
func lair_near(pos: Vector2, clearance: float = CLEARANCE) -> bool:
	if territories == null:
		return false
	var at := Vector3(pos.x, 0.0, pos.y)
	var home := Territories.cell_of(at)
	var reach := int(ceil(clearance / Territories.CELL))
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var t := territories.territory_of(home + Vector2i(dx, dz))
			if t != null and Territories.flat(t.lair, at) < clearance:
				return true
	return false


## The placed castle `placed` (TerrainShape.placed_castles) of `cell`, or
## null with an error when its style is unknown or its spot fails try_spot.
func _placed_site(cell: Vector2i, placed: Dictionary) -> CastleSite:
	var def: CastleDef = null
	for d in defs:
		if d.id == placed["style"]:
			def = d
	if def == null:
		push_error("Placed castle of unknown style %s" % placed["style"])
		return null
	var at: Vector2 = placed["at"]
	var site := try_spot(at, float(placed.get("yaw", 0.0)))
	if site == null:
		push_error("Placed castle at %s fails the castle spot checks" % at)
		return null
	site.def = def
	site.footprint = def.footprint
	site.cell = cell
	site.id = id_of(cell)
	site.layout_seed = int(placed.get("layout_seed", 1))
	return site
