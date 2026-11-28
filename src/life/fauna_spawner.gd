class_name FaunaSpawner
extends RefCounted
## Fills the land round each player with animals and empties it again when
## everyone has gone. The world is cut into spawn cells (CELL m); a cell
## within SPAWN_RADIUS of a player becomes active and gets its quota (from
## the biome at its centre and each fauna's `habitats`, minus animals killed
## there lately); a cell with no player within DESPAWN_RADIUS is emptied.
## Killed animals come back one every REGROW_SECONDS. Plain class, server
## only. See docs/design/fauna.md, "Spawning and throttling".

const CELL := 128.0
const SPAWN_RADIUS := 300.0
const DESPAWN_RADIUS := 450.0
## Animals never appear closer than this to a player (m).
const MIN_PLAYER_DISTANCE := 60.0
const REGROW_SECONDS := 300.0
## No new cells are filled while this many animals live.
const MAX_CREATURES := 400
## Fish need water at least this deep where they appear.
const FISH_WATER := 3.0
## Places tried per group before giving up.
const TRIES := 8

var world_seed := 1
var faunas: Array[FaunaDef] = []
## (x, z) -> BiomeDef
var biome_at: Callable
var terrain: CreatureTerrain
## cell -> true
var active := {}
## cell -> {fauna id -> [animals lost, time (s) the oldest loss counts from]}
var _losses := {}


func _init(p_seed: int, p_faunas: Array[FaunaDef], p_biome_at: Callable, p_terrain: CreatureTerrain) -> void:
	world_seed = p_seed
	faunas = p_faunas
	biome_at = p_biome_at
	terrain = p_terrain


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


static func centre_of(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL, 0.0, (cell.y + 0.5) * CELL)


## Activates and empties cells for the players at `viewers` (server, about
## once a second). Returns the number of animals spawned.
func update(viewers: Array[Vector3], sim: FaunaSim, now: float) -> int:
	for cell: Vector2i in active.keys():
		if not _near_any(centre_of(cell), viewers, DESPAWN_RADIUS):
			_empty(cell, sim)
	var spawned := 0
	var reach := int(ceil(SPAWN_RADIUS / CELL))
	for v in viewers:
		var home := cell_of(v)
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var cell := home + Vector2i(dx, dz)
				if active.has(cell) or not _near_any(centre_of(cell), [v], SPAWN_RADIUS):
					continue
				if sim.creatures.size() >= MAX_CREATURES:
					return spawned
				spawned += _fill(cell, sim, viewers, now)
	return spawned


## An animal from a cell died (killed, not despawned): it is missed there
## until it regrows.
func record_death(c: Creature, now: float) -> void:
	if not active.has(c.cell):
		return
	var lost: Dictionary = _losses.get(c.cell, {})
	var entry: Array = lost.get(c.def.id, [0, now])
	var count := _lost_now(entry, now)
	lost[c.def.id] = [count + 1, now if count == 0 else float(entry[1])]
	_losses[c.cell] = lost


## How many animals of `fauna_id` are still missing in `cell` at `now`.
func lost(cell: Vector2i, fauna_id: StringName, now: float) -> int:
	var entry: Array = _losses.get(cell, {}).get(fauna_id, [])
	return 0 if entry.is_empty() else _lost_now(entry, now)


## Animals of each kind a cell holds when full (whole groups, deterministic).
func quota(cell: Vector2i) -> Dictionary:
	var centre := centre_of(cell)
	var biome: BiomeDef = biome_at.call(centre.x, centre.z)
	var out := {}
	if biome == null:
		return out
	for def in faunas:
		var density := float(def.habitats.get(biome.id, 0.0))
		# Each kind rolls on its own stream: new content does not reshuffle the others.
		var roll := _rng(cell, _kind_salt(def, 0)).randf()
		if density <= 0.0:
			continue
		var animals := density * (CELL / 1000.0) * (CELL / 1000.0)
		var groups := animals / ((def.group_min + def.group_max) * 0.5)
		var whole := int(groups)
		if roll < groups - whole:
			whole += 1
		if whole > 0:
			out[def.id] = whole
	return out


func _fill(cell: Vector2i, sim: FaunaSim, viewers: Array[Vector3], now: float) -> int:
	active[cell] = true
	var wanted := quota(cell)
	var spawned := 0
	for def in faunas:
		var rng := _rng(cell, _kind_salt(def, 1))
		var groups: int = wanted.get(def.id, 0)
		var missing := lost(cell, def.id, now)
		for g in groups:
			var size := rng.randi_range(def.group_min, def.group_max)
			var at := _place(cell, def, rng, viewers)
			var group := sim.new_group()
			for i in size:
				if missing > 0:
					missing -= 1
					continue
				if at == Vector3.INF:
					continue
				var p := at + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * def.group_radius * 0.5
				var s := terrain.sample(p.x, p.z)
				if (def.behaviour == FaunaDef.FISH) != (s.y > 0.0):
					p = at
					s = terrain.sample(p.x, p.z)
				if def.behaviour == FaunaDef.FISH:
					p.y = lerpf(s.x + 0.6, TerrainShape.SEA_LEVEL - def.swim_depth_min, rng.randf())
				var c := sim.spawn(def, rng.randf_range(def.scale_min, def.scale_max), p, group, rng.randf() * TAU)
				c.cell = cell
				c.home = at
				spawned += 1
	return spawned


## A spot in the cell for a group: dry land for land animals, deep water
## for fish, not near any player. INF if none was found.
func _place(cell: Vector2i, def: FaunaDef, rng: RandomNumberGenerator, viewers: Array[Vector3]) -> Vector3:
	var origin := Vector2(cell) * CELL
	for i in TRIES:
		var x := origin.x + rng.randf() * CELL
		var z := origin.y + rng.randf() * CELL
		var p := Vector3(x, 0.0, z)
		if _near_any(p, viewers, MIN_PLAYER_DISTANCE):
			continue
		var s := terrain.sample(x, z)
		if def.behaviour == FaunaDef.FISH:
			if s.y >= FISH_WATER:
				return Vector3(x, TerrainShape.SEA_LEVEL - def.swim_depth_min, z)
		elif s.y <= 0.0:
			return Vector3(x, s.x, z)
	return Vector3.INF


func _empty(cell: Vector2i, sim: FaunaSim) -> void:
	active.erase(cell)
	for c: Creature in sim.creatures.values():
		if c.cell == cell and c.state != Creature.State.HELD:
			sim.remove(c.id)


func _lost_now(entry: Array, now: float) -> int:
	var regrown := int((now - float(entry[1])) / REGROW_SECONDS)
	return maxi(int(entry[0]) - regrown, 0)


func _rng(cell: Vector2i, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (world_seed * 73856093) ^ (cell.x * 19349663) ^ (cell.y * 83492791) ^ (salt * 2654435761)
	return rng


## A salt for kind `def`'s own random stream in a cell (`use`: 0 quota, 1 placing).
static func _kind_salt(def: FaunaDef, use: int) -> int:
	return (hash(String(def.id)) & 0xFFFFFF) * 4 + use


static func _near_any(p: Vector3, viewers: Array, radius: float) -> bool:
	for v: Vector3 in viewers:
		if Vector2(v.x - p.x, v.z - p.z).length_squared() < radius * radius:
			return true
	return false
