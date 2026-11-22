class_name FarmAnimalService
extends RefCounted
## The farms' pen animals on the server (as GarrisonService for castles): a
## farm within ENTER m of a player has its pens' animals spawned on their
## pen spots (one group a pen, PenBrain keeps them in), up to CAP live farm
## animals for the whole server, nearest farms first. Beyond LEAVE m of
## every player they are folded back into the counts (a hurt one comes back
## whole). A pen animal killed is struck off at once. One that is out of its
## pen and not held (dropped by a dragon, washed out, out through a broken
## fence) leaves the farm for good and goes wild; a pen with a broken fence
## or gate sends all of its animals off wild. Plain class over a FaunaSim
## (FaunaService runs it). See docs/design/farms.md, "Phase 25".

const ENTER := 600.0
const LEAVE := 900.0
const CAP := 80
## Out of its pen by more than this (m): a stray.
const OUT := 1.0
## Animals of a pen broken open run from its middle this long (s).
const BOLT_SECONDS := 6.0

var sim: FaunaSim
var sites: FarmSites
## Farms checked as well (tests).
var extra: Array[FarmSite] = []
## The wild animals' spawner: a stray becomes one of its cell's animals
## (null in tests: strays stay).
var spawner: FaunaSpawner
## Off: no new animals spawn (live ones stay until folded or killed).
var enabled := true
## farm id -> FarmHerds (made on first look; full unless changed).
var herds := {}
## farm id -> {creature id: pen index} of its live animals.
var _live := {}
## farm id -> {pen index: group id} while it has live animals.
var _groups := {}
## farm id -> save record not yet applied (the farm not looked at yet).
var _saved := {}
## farm id -> FarmSite found so far (`find` is asked by every pen animal's
## senses).
var _found := {}


func _init(p_sim: FaunaSim, p_sites: FarmSites = null) -> void:
	sim = p_sim
	sites = p_sites


func find(id: StringName) -> FarmSite:
	var known: FarmSite = _found.get(id)
	if known != null:
		return known
	for f in extra:
		if f.id == id:
			_found[id] = f
			return f
	var f := sites.by_id(id) if sites != null else null
	if f != null:
		_found[id] = f
	return f


## The herds of a farm (full until something happens to them).
func herds_of(site: FarmSite) -> FarmHerds:
	if not herds.has(site.id):
		var h := FarmHerds.of(site)
		if _saved.has(site.id):
			h.from_save(_saved[site.id])
			_saved.erase(site.id)
		herds[site.id] = h
	return herds[site.id]


## farms.json's content: only farms that differ from the seed.
func to_save() -> Dictionary:
	var out := {}
	for id: StringName in _saved:
		out[String(id)] = _saved[id]
	for id: StringName in herds:
		var h: FarmHerds = herds[id]
		if h.differs():
			out[String(id)] = h.to_save()
	return out


## Takes farms.json's content (applied to each farm on first look).
func from_save(data: Dictionary) -> void:
	for id: Variant in data:
		if not data[id] is Dictionary:
			continue
		var fid := StringName(str(id))
		if herds.has(fid):
			(herds[fid] as FarmHerds).from_save(data[id])
		else:
			_saved[fid] = data[id]


## `days` of in-game time pass for every farm looked at or saved: pens
## with at least FarmWork.KEEP heads regrow (FarmHerds.regrow_heads; live
## ones spawn on the next update). Returns farm id -> {kind: heads back}.
func regrow(days: float) -> Dictionary:
	var out := {}
	if days <= 0.0:
		return out
	for id: StringName in _saved.keys():
		var f := find(id)
		if f != null:
			herds_of(f)
	for id: StringName in herds:
		var got := (herds[id] as FarmHerds).regrow_heads(days)
		if not got.is_empty():
			out[id] = got
	return out


## Live animals of a farm (creature id -> pen index).
func live_of(id: StringName) -> Dictionary:
	return _live.get(id, {})


func live_count() -> int:
	var n := 0
	for id: StringName in _live:
		n += (_live[id] as Dictionary).size()
	return n


## Spawns and folds pens for players at `viewers`; strays and broken pens
## go wild.
func update(viewers: Array[Vector3]) -> void:
	for id: StringName in _live.keys():
		var f := find(id)
		if f != null:
			check_pens(f)
	var dist := {}  # id -> [site, distance to the nearest player]
	for v in viewers:
		for f in _near(v, LEAVE):
			var d := CastleSites.flat(f.centre, v)
			if not dist.has(f.id) or d < float(dist[f.id][1]):
				dist[f.id] = [f, d]
	var wanted: Array = []
	for id: StringName in dist:
		var d := float(dist[id][1])
		if (enabled and d <= ENTER) or (_live.has(id) and d <= LEAVE):
			wanted.append(dist[id])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	var keep := {}
	for e: Array in wanted:
		keep[(e[0] as FarmSite).id] = true
	for id: StringName in _live.keys():
		if not keep.has(id):
			fold(id)
	if enabled:
		var budget := CAP - live_count()
		for e: Array in wanted:
			if budget <= 0:
				break
			budget -= _spawn_missing(e[0], budget)


## A creature died: if it was a live pen animal, its pen has one fewer.
## Returns true when it was.
func died(c: Creature) -> bool:
	var live: Dictionary = _live.get(c.farm, {})
	if not live.has(c.id):
		return false
	live.erase(c.id)
	var f := find(c.farm)
	if f != null:
		herds_of(f).died(c.def.id)
	if live.is_empty():
		_live.erase(c.farm)
		_groups.erase(c.farm)
	return true


## Folds a farm's live animals back into its counts (removed, no corpses;
## one held in a dragon's mouth stays and is struck off).
func fold(id: StringName) -> void:
	var live: Dictionary = _live.get(id, {})
	for cid: int in live.keys():
		var c := sim.get_creature(cid)
		if c != null and c.state == Creature.State.HELD:
			_go_wild(id, c)
			continue
		sim.remove(cid)
		live.erase(cid)
	_live.erase(id)
	_groups.erase(id)


## Strays and broken pens of a farm with live animals (each update).
func check_pens(f: FarmSite) -> void:
	var live: Dictionary = _live.get(f.id, {})
	var l := f.layout()
	if l == null:
		return
	var open := {}
	for i in l.pens.size():
		if is_broken(f, l.pens[i]):
			open[i] = true
	for cid: int in live.keys():
		var c := sim.get_creature(cid)
		if c == null:
			live.erase(cid)  # gone without dying (commands)
			continue
		if c.state == Creature.State.HELD:
			continue
		var pen := int(live[cid])
		if open.has(pen):
			var mid := PenBrain.world_spot(f, Vector3(l.pens[pen].rect.get_center().x, 0.0, l.pens[pen].rect.get_center().y))
			_go_wild(f.id, c)
			c.effects.hit_from = mid
			c.scared = BOLT_SECONDS
		elif not l.pens[pen].has(f.to_local(c.position), -OUT):
			_go_wild(f.id, c)
	# The heads not live of an open pen are gone too.
	for i: int in open:
		herds_of(f).empty(l.pens[i].kind)
	if live.is_empty():
		_live.erase(f.id)
		_groups.erase(f.id)


## Whether any fence or gate piece of `pen` is broken.
static func is_broken(f: FarmSite, pen: FarmPen) -> bool:
	for index in pen.segments:
		if f.broken.has(index):
			return true
	return false


## Back to full (the missing spawn on the next update if near).
func fill(site: FarmSite) -> void:
	herds_of(site).fill()


## Pen animal `c` leaves farm `id` for good: one fewer in its pen; it is a
## wild animal of the spawner cell it stands in (removed when that cell is
## not active, unless held).
func _go_wild(id: StringName, c: Creature) -> void:
	var live: Dictionary = _live.get(id, {})
	live.erase(c.id)
	var f := find(id)
	if f != null:
		herds_of(f).died(c.def.id)
	c.farm = &""
	c.pen = -1
	c.goal = Vector3.INF
	c.home = c.position
	c.group = sim.new_group()
	c.cell = FaunaSpawner.cell_of(c.position)
	print("[farm] a %s of %s went wild" % [c.def.id, id])
	if spawner != null and not spawner.active.has(c.cell) and c.state != Creature.State.HELD:
		sim.remove(c.id)


## Spawns the animals of `site` that should be live and are not, at most
## `budget`. Returns how many.
func _spawn_missing(site: FarmSite, budget: int) -> int:
	var l := site.layout()
	if l == null:
		return 0
	var h := herds_of(site)
	if not _live.has(site.id):
		_live[site.id] = {}
		_groups[site.id] = {}
	var live: Dictionary = _live[site.id]
	var groups: Dictionary = _groups[site.id]
	var have := {}
	for cid: int in live:
		have[live[cid]] = int(have.get(live[cid], 0)) + 1
	var made := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, live.size(), 0x9e17])
	for i in l.pens.size():
		var pen := l.pens[i]
		var def := FaunaDef.find(pen.kind)
		if def == null or pen.spots.is_empty():
			continue
		var n := int(have.get(i, 0))
		while n < h.count(pen.kind) and made < budget:
			if not groups.has(i):
				groups[i] = sim.new_group()
			var local := pen.spots[(n * 7 + i) % pen.spots.size()]
			local += Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3))
			var p := PenBrain.world_spot(site, local)
			var c := sim.spawn(def, rng.randf_range(def.scale_min, def.scale_max), p, int(groups[i]), rng.randf() * TAU)
			c.farm = site.id
			c.pen = i
			c.home = p
			live[c.id] = i
			n += 1
			made += 1
	if live.is_empty():
		_live.erase(site.id)
		_groups.erase(site.id)
	return made


func _near(from: Vector3, radius: float) -> Array[FarmSite]:
	var out: Array[FarmSite] = []
	if sites != null:
		out = sites.near(from, radius)
	for f in extra:
		if CastleSites.flat(f.centre, from) <= radius:
			out.append(f)
	return out
