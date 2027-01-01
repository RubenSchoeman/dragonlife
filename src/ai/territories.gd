class_name Territories
extends RefCounted
## Where the wild dragons live: worked out from the seed alone, the same on
## every run (rule 2: never saved or sent). The world is cut into territory
## cells; a hash of the cell decides whether a dragon lives there, how old
## it is and where its lair is (a dry, fairly flat spot near the cell's
## middle); its species is one at home in the biome at the lair. Cells
## whose lair is near a nest stay empty. Also says which territories'
## dragons should be in the game for where the players are. Plain class.
## See docs/design/npc_dragons.md, "Wild dragons".

const CELL := 768.0
## Share of the cells that hold a dragon.
const OCCUPIED := 0.4
## Age stages of wild dragons and the share of each.
const STAGES: Array[StringName] = [&"adult", &"adolescent", &"juvenile"]
const STAGE_SHARES: Array[float] = [0.5, 0.3, 0.2]
## The lair lies within this distance of the cell's middle (m, each way).
const LAIR_SPREAD := 190.0
## Spots tried for the lair before the cell is left empty.
const LAIR_TRIES := 8
## The lair's ground: at least this high over the sea, and at most this
## bumpy (highest minus lowest ground over NestSites.FLAT_SPAN).
const MIN_HEIGHT := 2.0
const MAX_BUMP := 3.5
## No lair within this distance of a nest (m).
const NEST_CLEARANCE := 300.0
## A territory's dragon is brought in when a player is within SPAWN_RADIUS
## of its lair and removed when none is within DESPAWN_RADIUS (m).
const SPAWN_RADIUS := 600.0
const DESPAWN_RADIUS := 900.0

var shape: TerrainShape
var biomes: BiomeSet
var species: Array[DragonDef] = []
## Nest sites (x, z) that lairs keep clear of.
var nests: Array[Vector2] = []
## Stage id -> GrowthStageDef (the stages wild dragons come in).
var stages := {}
## cell -> Territory or null (empty).
var _cache := {}


func _init(p_shape: TerrainShape, p_biomes: BiomeSet, p_species: Array[DragonDef], p_nests: Array[Vector2] = [],
		p_stages: Array[GrowthStageDef] = []) -> void:
	shape = p_shape
	biomes = p_biomes
	species = p_species
	nests = p_nests
	for s in p_stages:
		stages[s.id] = s


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func centre_of(cell: Vector2i) -> Vector2:
	return Vector2((cell.x + 0.5) * CELL, (cell.y + 0.5) * CELL)


## Whether a cell has been worked out already (the first look at a cell
## costs up to a few ms).
func is_known(cell: Vector2i) -> bool:
	return _cache.has(cell)


## The territory of a cell, or null when no dragon lives there.
func territory_of(cell: Vector2i) -> Territory:
	if not _cache.has(cell):
		_cache[cell] = _work_out(cell)
	return _cache[cell]


## The territory with the lair nearest to `from` within `max_distance`, or null.
func nearest(from: Vector3, max_distance: float = 4000.0) -> Territory:
	var home := cell_of(from)
	var reach := int(ceil(max_distance / CELL))
	var best: Territory = null
	var best_dist := max_distance
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var t := territory_of(home + Vector2i(dx, dz))
			if t != null and flat(t.lair, from) < best_dist:
				best_dist = flat(t.lair, from)
				best = t
	return best


## The territories whose lair is within `radius` m of `from`. At most
## `new_cells` cells not looked at before are worked out, the nearest
## first (the rest wait for the next call).
func within(from: Vector3, radius: float, new_cells: int = 1) -> Array[Territory]:
	var out: Array[Territory] = []
	var unknown: Array[Vector2i] = []
	var home := cell_of(from)
	var reach := int(ceil(radius / CELL))
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cell := home + Vector2i(dx, dz)
			if not is_known(cell):
				unknown.append(cell)
				continue
			var t: Territory = _cache[cell]
			if t != null and flat(t.lair, from) <= radius:
				out.append(t)
	var here := Vector2(from.x, from.z)
	unknown.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return centre_of(a).distance_to(here) < centre_of(b).distance_to(here))
	for cell in unknown.slice(0, new_cells):
		var t := territory_of(cell)
		if t != null and flat(t.lair, from) <= radius:
			out.append(t)
	return out


## Territories whose dragon should come into the game: lair within
## SPAWN_RADIUS of a viewer, not `live` (cell -> anything) and not refused
## by `is_dead` (cell -> bool). At most `room` are returned, and at most
## `new_cells` cells not looked at before are worked out (the rest wait
## for the next call).
func to_spawn(viewers: Array[Vector3], live: Dictionary, room: int, is_dead: Callable = Callable(), new_cells: int = 2) -> Array[Territory]:
	var out: Array[Territory] = []
	var seen := {}
	var reach := int(ceil(SPAWN_RADIUS / CELL))
	for v in viewers:
		var home := cell_of(v)
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var cell := home + Vector2i(dx, dz)
				if out.size() >= room:
					return out
				if seen.has(cell) or live.has(cell):
					continue
				if not is_known(cell):
					if new_cells <= 0:
						continue
					new_cells -= 1
				seen[cell] = true
				var t := territory_of(cell)
				if t == null or flat(t.lair, v) > SPAWN_RADIUS:
					seen.erase(cell)  # another viewer may be nearer
					continue
				if is_dead.is_valid() and is_dead.call(cell):
					continue
				out.append(t)
	return out


## Whether a territory's dragon should be taken out: no viewer within
## DESPAWN_RADIUS of its lair.
static func is_out_of_sight(t: Territory, viewers: Array[Vector3]) -> bool:
	for v in viewers:
		if flat(t.lair, v) <= DESPAWN_RADIUS:
			return false
	return true


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _work_out(cell: Vector2i) -> Territory:
	if not shape.rolls_sites():
		return _placed(cell)
	var rng := RandomNumberGenerator.new()
	# Hashed well: neighbouring cells must not get like rolls.
	rng.seed = hash([shape.world_seed, cell.x, cell.y, 0x77116d])
	if rng.randf() >= OCCUPIED:
		return null
	var roll := rng.randf()
	var stage_id := STAGES[-1]
	for i in STAGES.size():
		roll -= STAGE_SHARES[i]
		if roll < 0.0:
			stage_id = STAGES[i]
			break
	var pick := rng.randf()
	var brain_seed := rng.randi()
	var centre := centre_of(cell)
	for i in LAIR_TRIES:
		var pos := centre + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * LAIR_SPREAD
		var s := shape.sample(pos.x, pos.y)
		if s[0] < TerrainShape.SEA_LEVEL + MIN_HEIGHT or s[4] > 0.05:
			continue  # in the water, on a beach, or where caves open to the sky
		var biome := biomes.classify(s[0], s[1], s[2], s[3])
		var at_home: Array[DragonDef] = []
		for def in species:
			if biome != null and def.home_biomes.has(biome.id):
				at_home.append(def)
		if at_home.is_empty() or NestSites.bump(shape, pos, s[0]) > MAX_BUMP:
			continue
		for nest in nests:
			if nest.distance_to(pos) < NEST_CLEARANCE:
				return null  # too near a nest: nobody lives here
		var t := Territory.new()
		t.cell = cell
		t.lair = Vector3(pos.x, s[0], pos.y)
		t.species = at_home[mini(int(pick * at_home.size()), at_home.size() - 1)]
		t.stage = stages.get(stage_id)
		t.radius = CELL * 0.5
		t.brain_seed = brain_seed
		return t
	return null


## The shape's placed territory in `cell` (TerrainShape.placed_territories),
## or null. Its lair is where it is placed, on the ground.
func _placed(cell: Vector2i) -> Territory:
	for p: Dictionary in shape.placed_territories():
		var at: Vector2 = p["lair"]
		var lair := Vector3(at.x, shape.height_at(at.x, at.y), at.y)
		if cell_of(lair) != cell:
			continue
		var def: DragonDef = null
		for d in species:
			if d.id == p["species"]:
				def = d
		if def == null or not stages.has(p["stage"]):
			return null
		var t := Territory.new()
		t.cell = cell
		t.lair = lair
		t.species = def
		t.stage = stages[p["stage"]]
		t.radius = CELL * 0.5
		t.brain_seed = int(p.get("brain_seed", 0))
		return t
	return null


## Water must be this deep (m) to count for drinking, and the drinking
## place lies this far (m) into it from the shore.
const WATER_DEPTH := 0.3
const WATER_WADE := 2.0
## Steps (m) along a line when looking for water.
const WATER_STEP := 24.0


## The drinking place nearest `from` along the direction `angle` (rad, as
## the lairs' and patrols' angles): in the shallows just past the first
## shore within `within` metres, at sea level. Vector3.INF if the line
## stays dry.
static func water_along(shape: TerrainShape, from: Vector3, angle: float, within: float) -> Vector3:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	var r := WATER_STEP
	while r < within + WATER_STEP:
		var p := from + dir * r
		if shape.water_depth_at(p.x, p.z) >= WATER_DEPTH:
			# The shore is somewhere in the last step.
			var dry := r - WATER_STEP
			var wet := r
			for i in 5:
				var mid := (dry + wet) * 0.5
				var m := from + dir * mid
				if shape.water_depth_at(m.x, m.z) >= WATER_DEPTH:
					wet = mid
				else:
					dry = mid
			if wet >= within:
				return Vector3.INF
			var at := from + dir * (wet + WATER_WADE)
			return Vector3(at.x, TerrainShape.SEA_LEVEL, at.z)
		r += WATER_STEP
	return Vector3.INF
