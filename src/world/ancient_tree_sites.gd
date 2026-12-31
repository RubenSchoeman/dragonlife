class_name AncientTreeSites
extends RefCounted
## Where the ancient trees stand: worked out from the seed alone, the same on
## every machine (rule 2: never sent or saved). The world is cut into cells;
## a hash of the cell gives a roll, and a few spots round the cell's middle
## are tried in a fixed order. The first spot whose biome has an ancient tree
## with a chance above the roll, on dry, gentle ground, clear of castles,
## nests and lairs, gets the tree. Results are cached. Plain class; use it
## from the main thread. See docs/design/ancient_trees.md.

const CELL := 1024.0
## Spots are tried on a TRIES x TRIES grid this far each way from the cell's
## middle (m), each shifted at random by up to a third of a step.
const SPREAD := 300.0
const TRIES := 3
## The ground round the trunk (at the roots' reach) at least this high over
## the sea (m)...
const MIN_HEIGHT := 1.0
## ...and highest minus lowest at most this (m).
const MAX_BUMP := 14.0
## Ground samples on the ring round the trunk.
const RING := 8
## The foot sits this far under the lowest ground on the ring (m).
const FOOT_SINK := 1.5
## No tree within this distance (m) of a castle's middle (its farms and
## farm roads lie within ~400 m of it)...
const CASTLE_CLEARANCE := 650.0
## ...of a species' nest site...
const NEST_CLEARANCE := 250.0
## ...or of a wild dragon's lair.
const LAIR_CLEARANCE := 150.0

var shape: TerrainShape
var biomes: BiomeSet
## Castles to keep clear of (null: none checked).
var castles: CastleSites
## Nest sites (x, z) to keep clear of.
var nests: Array[Vector2] = []
## Biome id -> AncientTreeDef.
var _defs := {}
## Def id -> AncientTreeShape.
var _shapes := {}
## Reach of the biggest kind (m): how far round a point trees are looked for.
var max_reach := 0.0
## Ground reach of the biggest kind (m; AncientTreeShape.ground_reach).
var max_ground_reach := 0.0
## cell -> AncientTreeSite or null.
var _cache := {}
## cell -> [AncientTreeDef, Vector2 (x, z), yaw]: the shape's placed trees
## (TerrainShape.placed_ancient_trees). When any are placed, they are the
## only trees: no cell rolls one from the seed.
var _placed := {}


func _init(p_shape: TerrainShape, p_biomes: BiomeSet, p_castles: CastleSites = null,
		p_nests: Array[Vector2] = []) -> void:
	shape = p_shape
	biomes = p_biomes
	castles = p_castles
	nests = p_nests
	for biome in biomes.all():
		if biome.ancient_tree == &"" or biome.ancient_tree_chance <= 0.0:
			continue
		var def := ContentRegistry.get_def("ancient_trees", biome.ancient_tree) as AncientTreeDef
		if def == null:
			continue
		_defs[biome.id] = def
		var body := shape_of(def)
		max_reach = maxf(max_reach, body.reach)
		max_ground_reach = maxf(max_ground_reach, body.ground_reach)
	for placed: Dictionary in shape.placed_ancient_trees():
		var def := ContentRegistry.get_def("ancient_trees", placed["id"]) as AncientTreeDef
		if def == null:
			push_error("Placed ancient tree of unknown kind %s" % placed["id"])
			continue
		var at: Vector2 = placed["at"]
		_placed[cell_of(at.x, at.y)] = [def, at, float(placed.get("yaw", 0.0))]
		var body := shape_of(def)
		max_reach = maxf(max_reach, body.reach)
		max_ground_reach = maxf(max_ground_reach, body.ground_reach)


## The body of a kind (made once).
func shape_of(def: AncientTreeDef) -> AncientTreeShape:
	if not _shapes.has(def.id):
		_shapes[def.id] = AncientTreeShape.new(def)
	return _shapes[def.id]


static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


static func centre_of(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL


static func id_of(cell: Vector2i) -> StringName:
	return StringName("tree_%d_%d" % [cell.x, cell.y])


## The tree of `cell`, or null.
func site_of(cell: Vector2i) -> AncientTreeSite:
	if not _cache.has(cell):
		_cache[cell] = _work_out(cell)
	return _cache[cell]


## The tree with this id, or null.
func by_id(id: StringName) -> AncientTreeSite:
	var parts := String(id).split("_")
	if parts.size() != 3 or parts[0] != "tree" or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return null
	return site_of(Vector2i(parts[1].to_int(), parts[2].to_int()))


## Trees whose foot is within `radius` (flat, m) of `from`.
func near(from: Vector3, radius: float) -> Array[AncientTreeSite]:
	var out: Array[AncientTreeSite] = []
	var lo := cell_of(from.x - radius - SPREAD, from.z - radius - SPREAD)
	var hi := cell_of(from.x + radius + SPREAD, from.z + radius + SPREAD)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			var s := site_of(Vector2i(cx, cz))
			if s != null and s.flat_distance(from) <= radius:
				out.append(s)
	return out


## Works out at most one cell that `near` with the same arguments still needs;
## true when none is left. For spreading the work over frames.
func prepare(from: Vector3, radius: float) -> bool:
	var lo := cell_of(from.x - radius - SPREAD, from.z - radius - SPREAD)
	var hi := cell_of(from.x + radius + SPREAD, from.z + radius + SPREAD)
	for cx in range(lo.x, hi.x + 1):
		for cz in range(lo.y, hi.y + 1):
			if not _cache.has(Vector2i(cx, cz)):
				site_of(Vector2i(cx, cz))
				return false
	return true


## The nearest tree within `max_distance` (flat, m), or null.
func nearest(from: Vector3, max_distance: float = 6000.0) -> AncientTreeSite:
	var best: AncientTreeSite = null
	for s in near(from, max_distance):
		if best == null or s.flat_distance(from) < best.flat_distance(from):
			best = s
	return best


## The tree whose body may reach (x, z), or null: the one whose trunk is
## nearest among those within their reach plus `margin`.
func covering(x: float, z: float, margin: float = 0.0) -> AncientTreeSite:
	var at := Vector3(x, 0.0, z)
	var best: AncientTreeSite = null
	for s in near(at, max_reach + margin):
		if s.flat_distance(at) <= s.shape.reach + margin and (best == null or s.flat_distance(at) < best.flat_distance(at)):
			best = s
	return best


## Signed distance from `p` to the nearest tree (INF when none is near).
func sdf(p: Vector3) -> float:
	var d := INF
	for s in near(p, max_reach + AncientTreeShape.FAR):
		d = minf(d, s.sdf(p))
	return d


func _work_out(cell: Vector2i) -> AncientTreeSite:
	if not _placed.is_empty():
		return _placed_site(cell)
	if _defs.is_empty():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape.world_seed, cell.x, cell.y, 0xa9c1e7])
	var roll := rng.randf()
	var yaw := rng.randf() * TAU
	var middle := centre_of(cell)
	var step := SPREAD * 2.0 / (TRIES - 1)
	for i in TRIES * TRIES:
		var jitter := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * step / 3.0
		var pos := middle + Vector2(-SPREAD + (i % TRIES) * step, -SPREAD + (i / TRIES) * step) + jitter
		var site := try_spot(pos, yaw, roll)
		if site != null:
			site.cell = cell
			site.id = id_of(cell)
			return site
	return null


## A tree at `pos` (x, z) turned by `yaw`, or null when the spot fails a
## check. `roll` (0..1) must be under the spot's biome's chance.
func try_spot(pos: Vector2, yaw: float, roll: float = 0.0) -> AncientTreeSite:
	var s := shape.sample(pos.x, pos.y)
	if s[4] > 0.05:
		return null  # where caves open to the sky
	var biome := biomes.classify(s[0], s[1], s[2], s[3])
	if biome == null or not _defs.has(biome.id) or roll >= biome.ancient_tree_chance:
		return null
	var def: AncientTreeDef = _defs[biome.id]
	var lo := s[0]
	var hi := s[0]
	var ring := def.root_reach + def.root_radius
	for k in RING:
		var p := pos + Vector2.from_angle(k * TAU / RING) * ring
		var h := shape.height_at(p.x, p.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	if lo < TerrainShape.SEA_LEVEL + MIN_HEIGHT or hi - lo > MAX_BUMP:
		return null
	for nest in nests:
		if nest.distance_to(pos) < NEST_CLEARANCE:
			return null
	if castles != null:
		if not castles.near(Vector3(pos.x, 0.0, pos.y), CASTLE_CLEARANCE).is_empty():
			return null
		if castles.lair_near(pos, LAIR_CLEARANCE):
			return null
	var site := AncientTreeSite.new()
	site.def = def
	site.shape = shape_of(def)
	site.foot = Vector3(pos.x, lo - FOOT_SINK, pos.y)
	site.yaw = yaw
	site.biome = biome.id
	return site


## The placed tree of `cell` (or null): its foot FOOT_SINK under the lowest
## ground on the ring at its roots' reach, as a rolled tree's; no other checks.
func _placed_site(cell: Vector2i) -> AncientTreeSite:
	if not _placed.has(cell):
		return null
	var entry: Array = _placed[cell]
	var def: AncientTreeDef = entry[0]
	var pos: Vector2 = entry[1]
	var lo := shape.height_at(pos.x, pos.y)
	var ring := def.root_reach + def.root_radius
	for k in RING:
		var p := pos + Vector2.from_angle(k * TAU / RING) * ring
		lo = minf(lo, shape.height_at(p.x, p.y))
	var s := shape.sample(pos.x, pos.y)
	var biome := biomes.classify(s[0], s[1], s[2], s[3])
	var site := AncientTreeSite.new()
	site.def = def
	site.shape = shape_of(def)
	site.foot = Vector3(pos.x, lo - FOOT_SINK, pos.y)
	site.yaw = entry[2]
	site.biome = biome.id if biome != null else &""
	site.cell = cell
	site.id = id_of(cell)
	return site
