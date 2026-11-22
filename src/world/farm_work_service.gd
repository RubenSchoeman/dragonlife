class_name FarmWorkService
extends RefCounted
## The farms' fields and farmers on the server: each farm's FarmWork, made
## on first look from the seed and any saved record; once a second the
## farms within RANGE of a player are brought to the clock (their plots
## grow; with no live farmers the farmers' work is worked out too), so the
## farm state record sent to clients stays current. Farms further off wait
## until looked at. By day a farm within ENTER m of a player has its
## farmers spawned at the house door (FarmerBrain works them), up to CAP
## for the server; they are folded back past LEAVE m and when they go in
## at night. A farmer killed is struck off. Plain class (FaunaService runs
## it). See docs/design/farms.md, "Phase 26".

## Farms this near a player (m) are kept current (EntitySync's castle range).
const RANGE := 1500.0
const ENTER := 600.0
const LEAVE := 900.0
const CAP := 24
## FarmWork's keys in a farm's record (farms.json, beside FarmHerds').
const SAVE_KEYS: Array[String] = ["plots", "farmers", "store", "carried", "farmer_regrow", "coin", "rent_at"]

## The creatures (null: no farmers, fields only).
var sim: FaunaSim
## Off: no new farmers spawn.
var enabled := true
## farm id -> {creature id: true} of its live farmers.
var _live := {}
## farm id -> FarmPaths.
var _paths := {}

var sites: FarmSites
## Farms checked as well (tests).
var extra: Array[FarmSite] = []
## farm id -> FarmWork (made on first look).
var works := {}
## farm id -> save record not yet applied.
var _saved := {}
var _found := {}
## Puts a load ([[good, units], ...]) in a castle's store: call(castle id,
## load) (GarrisonService.buy_load: returns [coin paid, units unpaid];
## unset: loads stay in the farms).
var castle_store := Callable()
## Puts rent coin in a castle's purse: call(castle id, n) (GarrisonService.
## rent_in; unset: no rent is paid).
var castle_coin := Callable()


func _init(p_sites: FarmSites = null, p_sim: FaunaSim = null) -> void:
	sites = p_sites
	sim = p_sim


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


## How many field plots a farm has (laid on first ask).
func plot_count(site: FarmSite) -> int:
	if sites != null and not site.plots_laid:
		sites.plots_of(site)
	return site.plots.size()


## The work of a farm (as the seed gives it until something happens).
func work_of(site: FarmSite) -> FarmWork:
	if not works.has(site.id):
		var w := FarmWork.of(site, plot_count(site))
		if _saved.has(site.id):
			w.from_save(_saved[site.id])
			_saved.erase(site.id)
		if castle_store.is_valid():
			var castle := site.castle_id
			var to := castle_store
			w.ship = func(load: Array) -> Variant: return to.call(castle, load)
		if castle_coin.is_valid():
			var castle := site.castle_id
			var purse := castle_coin
			w.pay_rent = func(n: int) -> void: purse.call(castle, n)
		works[site.id] = w
	return works[site.id]


## The ways of a farm (worked out once).
func paths_of(site: FarmSite) -> FarmPaths:
	if not _paths.has(site.id):
		_paths[site.id] = FarmPaths.of(site)
	return _paths[site.id]


## Whether a farm's farmers are out and doing the jobs themselves.
func is_live(id: StringName) -> bool:
	return not (_live.get(id, {}) as Dictionary).is_empty()


## Live farmers of a farm (creature id -> true).
func live_of(id: StringName) -> Dictionary:
	return _live.get(id, {})


func live_count() -> int:
	var n := 0
	for id: StringName in _live:
		n += (_live[id] as Dictionary).size()
	return n


## Brings the farms within RANGE of `viewers` to hour `now`; spawns and
## folds farmers (by day, within ENTER; folded past LEAVE or indoors).
func update(viewers: Array[Vector3], now: float) -> void:
	var dist := {}  # id -> [site, distance to the nearest player]
	for v in viewers:
		for f in _near(v, RANGE):
			var d := CastleSites.flat(f.centre, v)
			if not dist.has(f.id) or d < float(dist[f.id][1]):
				dist[f.id] = [f, d]
	# The fields first: a farm whose farmers come out now gets the time
	# they were away worked out before they take over.
	for id: StringName in dist:
		var f: FarmSite = dist[id][0]
		work_of(f).advance(now, is_live(f.id))
	if sim != null:
		_update_farmers(dist, now)


func _update_farmers(dist: Dictionary, now: float) -> void:
	for id: StringName in _live.keys():
		var live: Dictionary = _live[id]
		for cid: int in live.keys():
			var c := sim.get_creature(cid)
			if c == null:
				live.erase(cid)  # gone without dying (commands)
			elif c.job == FarmerBrain.INDOORS:
				_fold_one(id, c)
		if not dist.has(id) or float(dist[id][1]) > LEAVE:
			fold(id)
		elif live.is_empty():
			_live.erase(id)
	if not enabled or FarmerBrain.is_night(now):
		return
	var wanted: Array = []
	for id: StringName in dist:
		if float(dist[id][1]) <= ENTER:
			wanted.append(dist[id])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	var budget := CAP - live_count()
	for e: Array in wanted:
		if budget <= 0:
			break
		if work_of(e[0]).hide_until > now:
			continue  # hiding from a dragon
		budget -= _spawn_missing(e[0], budget)


## A creature died: if it was a live farmer, its farm has one fewer.
## Returns true when it was.
func died(c: Creature) -> bool:
	var live: Dictionary = _live.get(c.farm, {})
	if not live.has(c.id):
		return false
	live.erase(c.id)
	var f := find(c.farm)
	if f != null:
		var w := work_of(f)
		w.release(c.id)
		w.farmer_died()
	if live.is_empty():
		_live.erase(c.farm)
	return true


## Folds a farm's live farmers back into its count (removed, whole again).
func fold(id: StringName) -> void:
	var live: Dictionary = _live.get(id, {})
	for cid: int in live.keys():
		var c := sim.get_creature(cid)
		if c == null:
			continue
		if c.state == Creature.State.HELD:
			# In a dragon's mouth: gone from the farm for good.
			var f := find(id)
			if f != null:
				work_of(f).release(c.id)
				work_of(f).farmer_died()
			c.farm = &""
			continue
		_fold_one(id, c)
	_live.erase(id)


func _fold_one(id: StringName, c: Creature) -> void:
	var f := find(id)
	if f != null and works.has(id):
		var w: FarmWork = works[id]
		w.release(c.id)
		# What it carried reaches the barn (it was on its way); a load on
		# its way to the castle gets there.
		if c.job == FarmerBrain.CARRY and not c.carry.is_empty():
			w.store_add(c.carry[0], int(c.carry[1]))
		elif c.job == FarmerBrain.CART and not c.carry.is_empty():
			FarmerBrain.deliver(c, w)
	(_live.get(id, {}) as Dictionary).erase(c.id)
	sim.remove(c.id)


## Spawns the farmers of `site` that should be out and are not, at most
## `budget`, at the house door. Returns how many.
func _spawn_missing(site: FarmSite, budget: int) -> int:
	var def := HumanDef.by_id(&"farmer")
	if def == null or site.layout() == null:
		return 0
	var w := work_of(site)
	var live: Dictionary = _live.get(site.id, {})
	var made := 0
	var paths := paths_of(site)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, live.size(), 0xfa53])
	var group := 0
	for cid: int in live:
		var other := sim.get_creature(cid)
		if other != null:
			group = other.group
			break
	if group == 0:
		group = sim.new_group()
	while live.size() < w.farmers_left and made < budget:
		var local: Vector3 = paths.places["house"] + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))
		var p := site.transform() * local
		var c := sim.spawn(def, rng.randf_range(def.scale_min, def.scale_max), p, group, rng.randf() * TAU)
		c.farm = site.id
		c.home = p
		live[c.id] = true
		made += 1
	if not live.is_empty():
		_live[site.id] = live
	return made


## `days` of in-game time pass for every farm looked at or saved: farmers
## regrow (FarmWork.regrow_farmers; live ones spawn on the next update).
## Returns farm id -> farmers back.
func regrow(days: float) -> Dictionary:
	var out := {}
	if days <= 0.0:
		return out
	for id: StringName in _saved.keys():
		var f := find(id)
		if f != null:
			work_of(f)
	for id: StringName in works:
		var n := (works[id] as FarmWork).regrow_farmers(days)
		if n > 0:
			out[id] = n
	return out


## Strikes every farmer of the farms of castle `castle_id` off (an old
## world's cleared castle: its farms are empty by rule, Phase 28). Returns
## how many farms.
func empty_farms_of(castle: CastleSite) -> int:
	var n := 0
	var farms: Array[FarmSite] = []
	if sites != null:
		farms = sites.farms_of(castle)
	for f in extra:
		if f.castle_id == castle.id:
			farms.append(f)
	for f in farms:
		var w := work_of(f)
		if w.farmers_left > 0:
			w.farmers_left = 0
			w.regrow = 0.0
			w.touched = true
			w.version += 1
		n += 1
	return n


## The farms of castle `castle` (its seeded ones and the test extras).
func farms_of_castle(castle: CastleSite) -> Array[FarmSite]:
	var out: Array[FarmSite] = []
	if castle == null:
		return out
	if sites != null:
		out.append_array(sites.farms_of(castle))
	for f in extra:
		if f.castle_id == castle.id:
			out.append(f)
	return out


## The farm styles of castle `castle`'s farms (its start stock, Phase 29).
func styles_of(castle: CastleSite) -> Array:
	var out := []
	for f in farms_of_castle(castle):
		if f.def != null:
			out.append(f.def)
	return out


## Brings every farm of castle `castle` to hour `now` (before the castle
## eats, Phase 29: far farms' carts deliver first).
func advance_farms_of(castle: CastleSite, now: float) -> void:
	for f in farms_of_castle(castle):
		work_of(f).advance(now, is_live(f.id))


## Farm id -> farmers left of every farm of castle `castle` (worked out
## from the seed and saves for farms not looked at yet).
func farmers_of(castle: CastleSite) -> Dictionary:
	var out := {}
	if castle == null:
		return out
	if sites != null:
		for f in sites.farms_of(castle):
			out[f.id] = work_of(f).farmers_left
	for f in extra:
		if f.castle_id == castle.id:
			out[f.id] = work_of(f).farmers_left
	return out


## The field plot whose square holds `pos` (x, z) with `pos` at most
## `above` m over its ground (`ground`: the terrain height there): [site,
## plot index], or [] (a dragon's mouth over a field, Session._feed).
func plot_at(pos: Vector3, ground: float, above: float = 2.5) -> Array:
	if pos.y - ground > above:
		return []
	var near: Array[FarmSite] = _near(pos, sites.reach() if sites != null else FarmSites.YARD * 2.0)
	for f in near:
		if sites != null and not f.plots_laid:
			sites.plots_of(f)
		var local := f.to_local(pos)
		for p in f.plots:
			if absf(local.x - p.local.x) <= p.size * 0.5 and absf(local.z - p.local.z) <= p.size * 0.5:
				return [f, p.index]
	return []


## Adds the touched farms' records to farms.json's content (`out`, already
## holding the pens' records: the keys are merged per farm).
func add_to_save(out: Dictionary) -> void:
	for id: StringName in _saved:
		_merge(out, String(id), _saved[id])
	for id: StringName in works:
		var w: FarmWork = works[id]
		if w.differs():
			_merge(out, String(id), w.to_save())


## Takes farms.json's content (each farm's record on first look).
func from_save(data: Dictionary) -> void:
	for id: Variant in data:
		if not data[id] is Dictionary:
			continue
		var rec: Dictionary = data[id]
		if not SAVE_KEYS.any(func(k: String) -> bool: return rec.has(k)):
			continue
		var fid := StringName(str(id))
		if works.has(fid):
			(works[fid] as FarmWork).from_save(rec)
		else:
			_saved[fid] = rec


static func _merge(out: Dictionary, id: String, rec: Dictionary) -> void:
	var into: Dictionary = out.get(id, {})
	for k: Variant in rec:
		if k in SAVE_KEYS:
			into[k] = rec[k]
	out[id] = into


func _near(from: Vector3, radius: float) -> Array[FarmSite]:
	var out: Array[FarmSite] = []
	if sites != null:
		out = sites.near(from, radius)
	for f in extra:
		if CastleSites.flat(f.centre, from) <= radius:
			out.append(f)
	return out
