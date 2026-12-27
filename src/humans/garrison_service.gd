class_name GarrisonService
extends RefCounted
## The castles' humans on the server: a castle within ENTER m of a player
## has its garrison spawned (footmen on courtyard spots, archers on the wall
## walk: HumanDef.post, catapults on their spots with footmen posted beside
## them as crew, the stable's horses at their stalls: TameBrain), up to CAP live humans for the whole server, nearest
## castles first. Beyond LEAVE m of every player the live humans are folded
## back into the counts (a hurt one comes back whole). A garrison human's
## death lowers its castle's count at once. Plain class over a FaunaSim
## (FaunaService runs it). See docs/design/humans.md, "Garrison".

const ENTER := 600.0
const LEAVE := 900.0
const CAP := 60

var sim: FaunaSim
var sites: CastleSites
## Sites checked as well (tests).
var extra: Array[CastleSite] = []
## The wild animals' spawner: a stray horse becomes one of its cell's
## animals (null in tests: strays stay).
var spawner: FaunaSpawner
## Off: no new garrisons spawn (live ones stay until folded or killed).
var enabled := true
## site id -> CastleGarrison (made on first look; full unless changed).
var garrisons := {}
## site id -> {creature id: role} of its live humans.
var _live := {}
## site id -> courtyard spot indices in a seeded order.
var _orders := {}
## site id -> save record not yet applied (the castle not looked at yet).
var _saved := {}
## site id -> FarmStore: the castle's store, filled by its farms' carts
## (Phase 28; made on first look with its start stock, Phase 29; saved as
## the record's "store" once its goods changed).
var stores := {}
## site id -> CastleFood: how well its people are fed (Phase 29; saved as
## "fed" and "ate_at").
var foods := {}
## A castle's farm styles: call(castle site) -> Array of FarmDef (its
## farms'; unset or none: CastleFood.PLAIN_STOCK) for its start stock.
var farm_styles := Callable()
## Brings a castle's farms to the clock before it eats: call(castle site,
## clock hour) (FarmWorkService.advance_farms_of; unset: nothing).
var farms_advance := Callable()
## Castles cleared since the last `take_cleared` (site ids; FaunaService
## gives the XP and the message).
var _cleared: Array[StringName] = []
## Castles emptied (last soldier dead, farmers left) since the last
## `take_emptied`.
var _emptied: Array[StringName] = []
## A castle's farms: call(castle site) -> {farm id: farmers left}
## (FarmWorkService.farmers_of; unset in tests without farms: none, so the
## last soldier's death clears a castle as before Phase 28).
var farms := Callable()
## A farm's road to its castle: call(farm id) -> PackedVector3Array, the
## farm's end first (FaunaService.farm_road; unset or empty: recruits are
## counted at once).
var farm_road := Callable()
## Recruits walking from a farm: creature id -> {"castle", "role", "farm"}.
var recruits := {}
## Recruits sent and arrived (or counted at once) so far (tests, console).
var recruits_sent := 0
var recruits_joined := 0
## Castles whose farms an old save's rule left with farmers though the
## castle was cleared (castles.json format 4: "farms_emptied"; taken by
## FaunaService once after loading).
var farms_to_empty: Array[StringName] = []
## Castles told empty (told again only after being held once more).
var was_empty := {}
## The players' positions at the last `update` (recruits walk near them).
var _viewers: Array[Vector3] = []

## A recruit's party id (Creature.raid): it marches home by HumanBrain._raid.
const RECRUIT := -1000000
## A castle eats once this many in-game hours (Phase 29)...
const FOOD_EVERY := 1.0
## ...and at most this many in-game days back (a castle not looked at for
## longer only eats the last ones).
const MAX_BACK := 10.0


func _init(p_sim: FaunaSim, p_sites: CastleSites = null) -> void:
	sim = p_sim
	sites = p_sites


## The garrison of a castle (full until something happens to it).
func garrison_of(site: CastleSite) -> CastleGarrison:
	if not garrisons.has(site.id):
		var g := CastleGarrison.of(site)
		if _saved.has(site.id):
			g.from_save(_saved[site.id])
			_saved.erase(site.id)
		garrisons[site.id] = g
		sim.castle_losses[site.id] = g.lost()
	return garrisons[site.id]


## castles.json's content: only castles that differ from the seed.
func to_save() -> Dictionary:
	var out := {}
	for id: StringName in _saved:
		out[String(id)] = _saved[id]
	for id: StringName in garrisons:
		var g: CastleGarrison = garrisons[id]
		if g.differs():
			out[String(id)] = g.to_save()
	for id: StringName in stores:
		var st: FarmStore = stores[id]
		if st.touched or st.coin_differs():
			var record: Dictionary = out.get(String(id), {})
			if st.touched:
				record["store"] = st.to_save()
			if st.coin_differs():
				record["coin"] = st.coin
			out[String(id)] = record
	for id: StringName in foods:
		var record: Dictionary = out.get(String(id), {})
		(foods[id] as CastleFood).to_save(record)
		if not record.is_empty():
			out[String(id)] = record
	return out


## The store of castle `id`: made with its start stock (CastleDef.
## start_food_days of its full garrison's food in its farms' crops; a
## saved record replaces it).
func store_of(id: StringName) -> FarmStore:
	if not stores.has(id):
		var site := find(id)
		var cap := site.def.store_capacity if site != null and site.def != null else 300
		var coin := site.def.start_coin if site != null and site.def != null else 0
		var st := FarmStore.new(cap, coin)
		if site != null and site.def != null:
			var styles: Array = farm_styles.call(site) if farm_styles.is_valid() else []
			var stock := CastleFood.start_stock(CastleFood.need_of(site.def.garrison),
					site.def.start_food_days, CastleFood.stock_weights(styles))
			var keys := stock.keys()
			# By name: StringNames sort by where they sit in memory, not by name.
			keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
			for g: StringName in keys:
				st.add(g, float(stock[g]))
		st.touched = false
		stores[id] = st
	return stores[id]


## How well castle `id`'s people are fed.
func food_of(id: StringName) -> CastleFood:
	if not foods.has(id):
		foods[id] = CastleFood.new()
	return foods[id]


## Food value castle `id` wants in store (prices): CastleFood.WANT_DAYS of
## its full garrison's need (a castle short of people still stocks up for
## the recruits to come).
func food_want(id: StringName) -> float:
	var site := find(id)
	if site == null:
		return StoreWants.FOOD_WANT
	return CastleFood.full_need(garrison_of(site)) * CastleFood.WANT_DAYS


## Castle `id`'s economy for its client record (Phase 29 task 4):
## {"store": {good: units}, "coin": n, "fed": 0..1, "want": food value
## wanted}, from which a client works out the same prices as the server.
func econ_record(id: StringName) -> Dictionary:
	var st := store_of(id)
	return {"store": st.to_save(), "coin": st.coin, "fed": snappedf(food_of(id).fed, 0.0001),
			"want": snappedf(food_want(id), 0.01)}


## Changes whenever econ_record(id) may have (store, purse or fed): both
## counters only grow, so their sum does too.
func econ_version(id: StringName) -> int:
	return store_of(id).version + food_of(id).version


## Every castle looked at eats for the whole FOOD_EVERY hours since its
## last meal up to clock hour `now` (Phase 29).
func eat_all(now: float) -> void:
	for id: StringName in _saved.keys():
		var s := find(id)
		if s != null:
			garrison_of(s)
	for id: StringName in garrisons:
		eat(id, now)


## Castle `id` eats up to hour `now`: once an hour since `ate_at` (at most
## MAX_BACK days back), its farms brought to the clock first (their carts
## deliver before the soldiers eat). The first look only sets `ate_at`; a
## cleared or empty castle eats nothing and its `fed` stays. Returns the
## hours eaten.
func eat(id: StringName, now: float) -> int:
	var food := food_of(id)
	if food.ate_at == -INF or now < food.ate_at:
		food.ate_at = now
		return 0
	var hours := floori((now - food.ate_at) / FOOD_EVERY)
	if hours < 1:
		return 0
	food.ate_at += float(hours) * FOOD_EVERY
	var g: CastleGarrison = garrisons.get(id)
	var need := CastleFood.need_per_day(g) if g != null else 0.0
	if need <= 0.0:
		return 0
	var site := find(id)
	if site != null and farms_advance.is_valid():
		farms_advance.call(site, now)
	var st := store_of(id)
	var step := FOOD_EVERY / 24.0
	var n := mini(hours, ceili(MAX_BACK * 24.0 / FOOD_EVERY))
	for i in n:
		food.ease(CastleFood.eat(st, step, need), step)
	return n


## A farm's load ([[good, units], ...]) into castle `id`'s store; returns
## the units that went in (a full store turns the rest away).
func store_add(id: StringName, load: Array) -> float:
	var st := store_of(id)
	var n := 0.0
	for e: Array in load:
		n += st.add(StringName(e[0]), float(e[1]))
	return n


## Castle `id` buys a farm's load (Phase 29): each good at the castle's
## sell price, priced before the load goes in, while its purse lasts; units
## it cannot pay for go in all the same (a levy in kind). Units a full store
## turns away are neither taken nor paid. Returns [coin paid, units unpaid].
func buy_load(id: StringName, load: Array) -> Array:
	var st := store_of(id)
	var list := StoreWants.price_list(st, StoreWants.of_castle(), food_want(id))
	var paid := 0
	var unpaid := 0
	for e: Array in load:
		var g := StringName(e[0])
		var took := floori(st.add(g, float(e[1])) + FarmStore.DUST)
		var price := int((list.get(g, {}) as Dictionary).get("sell", 0))
		var r := Rent.pay_for(took, price, st.coin)
		st.pay(int(r[0]))
		paid += int(r[0])
		unpaid += took - int(r[1])
	return [paid, unpaid]


## A farm's rent of `n` coins into castle `id`'s purse (taken even when it
## is empty or cleared: its lord's coffers outlive its soldiers).
func rent_in(id: StringName, n: int) -> void:
	store_of(id).receive(n)


## Takes castles.json's content (applied to each castle on first look).
func from_save(data: Dictionary) -> void:
	for id: Variant in data:
		if data[id] is Dictionary and data[id].get("store", null) is Dictionary:
			var st := store_of(StringName(str(id)))
			st.from_save(data[id]["store"])
		if data[id] is Dictionary and data[id].has("coin"):
			store_of(StringName(str(id))).coin_from_save(data[id]["coin"])
		if data[id] is Dictionary and (data[id].has("fed") or data[id].has("ate_at")):
			food_of(StringName(str(id))).from_save(data[id])
		if data[id] is Dictionary and data[id].get("garrison", null) is Dictionary:
			var sid := StringName(str(id))
			var counts := {}
			for role: Variant in data[id]["garrison"]:
				counts[str(role)] = int(data[id]["garrison"][role])
			_saved[sid] = {"garrison": counts}
			if data[id].get("cleared", false) == true:
				_saved[sid]["cleared"] = true
			else:
				for k in ["regrow", "levy"]:
					if data[id].has(k):
						_saved[sid][k] = float(data[id][k])
			if data[id].get("farms_emptied", false) == true and not farms_to_empty.has(sid):
				farms_to_empty.append(sid)
			if garrisons.has(sid):
				(garrisons[sid] as CastleGarrison).from_save(_saved[sid])
				_saved.erase(sid)
	_update_losses()


func find(id: StringName) -> CastleSite:
	for s in extra:
		if s.id == id:
			return s
	return sites.by_id(id) if sites != null else null


## Live humans of a castle (creature id -> role).
func live_of(id: StringName) -> Dictionary:
	return _live.get(id, {})


func live_count() -> int:
	var n := 0
	for id: StringName in _live:
		n += (_live[id] as Dictionary).size()
	return n


## Ids of the castles with live humans.
func live_castles() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in _live:
		out.append(id)
	return out


## Spawns and folds garrisons for players at `viewers`.
func update(viewers: Array[Vector3]) -> void:
	_viewers = viewers
	release_strays()
	_update_recruits(viewers)
	check_ruins()
	var dist := {}  # id -> [site, distance to the nearest player]
	for v in viewers:
		for s in _near(v, LEAVE):
			var d := CastleSites.flat(s.centre, v)
			if not dist.has(s.id) or d < float(dist[s.id][1]):
				dist[s.id] = [s, d]
	var wanted: Array = []
	for id: StringName in dist:
		var d := float(dist[id][1])
		if (enabled and d <= ENTER) or (_live.has(id) and d <= LEAVE):
			wanted.append(dist[id])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
	var keep := {}
	for e: Array in wanted:
		keep[(e[0] as CastleSite).id] = true
	for id: StringName in _live.keys():
		if not keep.has(id):
			fold(id, true)
		else:
			_prune(id)
	if enabled:
		var budget := CAP - live_count()
		for e: Array in wanted:
			if budget <= 0:
				break
			budget -= _spawn_missing(e[0], budget)
	_update_losses()


## A creature died: if it was a live garrison human, its castle has one
## fewer. Returns true when it was.
func died(c: Creature) -> bool:
	if recruits.has(c.id):
		recruits.erase(c.id)  # killed on the way: nothing gained
		return true
	var live: Dictionary = _live.get(c.castle, {})
	if not live.has(c.id):
		# A garrison horse that lost its rider has no castle any more.
		var from := _stray_castle(c.id)
		if from == &"":
			return false
		_release(from, c.id)
		return true
	var role: StringName = live[c.id]
	var id := c.castle
	live.erase(c.id)
	var g: CastleGarrison = garrisons.get(id)
	if g != null:
		g.died(role)
		_check_ruin(id)
	_update_losses()
	return true


## `days` of in-game time pass for every castle short of people and still
## held (also those saved but not looked at yet, when their site is known):
## each regrows `CastleGarrison.groups()` humans a day. Those near a
## player spawn on the next `update`. Returns {site id: roles added}.
func regrow(days: float) -> Dictionary:
	var out := {}
	if days <= 0.0:
		return out
	for id: StringName in _saved.keys():
		var s := find(id)
		if s != null:
			garrison_of(s)
	for id: StringName in garrisons:
		var added := _regrow_one(id, garrisons[id], days)
		if not added.is_empty():
			out[id] = added
	if not out.is_empty():
		_update_losses()
	return out


## `days` of regrowth and levy at castle `site` only (console `farm
## regrow`). Returns the roles counted at once (walking recruits are in
## `recruits`).
func regrow_castle(site: CastleSite, days: float) -> Array[StringName]:
	var added := _regrow_one(site.id, garrison_of(site), maxf(days, 0.0))
	_update_losses()
	return added


## Regrowth and levy go at the castle's food ratio (CastleFood.
## regrow_ratio: a starving castle at a quarter pace).
func _regrow_one(id: StringName, g: CastleGarrison, days: float) -> Array[StringName]:
	days *= food_of(id).regrow_ratio()
	var added := g.grow(days)
	added.append_array(_levy(id, g, days))
	return added


# --- Empty, cleared and recruits (Phase 28) ------------------------------------

## Farm id -> farmers left of castle `id`'s farms ({} without farms).
func farmers_of(id: StringName) -> Dictionary:
	if not farms.is_valid():
		return {}
	var site := find(id)
	return farms.call(site) if site != null else {}


## Whether a farm of castle `id` still has a farmer.
func farms_held(id: StringName) -> bool:
	var f := farmers_of(id)
	for fid: StringName in f:
		if int(f[fid]) > 0:
			return true
	return false


## The farms of castle `id` that send recruits (at least FarmWork.KEEP
## farmers), in id order.
func levy_farms(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var f := farmers_of(id)
	for fid: StringName in f:
		if int(f[fid]) >= FarmWork.KEEP:
			out.append(fid)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Every empty castle checked again: one whose farms have no farmer left
## is a ruin for good (a farmer's death; called on every update).
func check_ruins() -> void:
	for id: StringName in garrisons:
		if (garrisons[id] as CastleGarrison).is_empty():
			_check_ruin(id)


## After a death at castle `id`: cleared when nobody is left there nor on
## its farms; emptied (told once) when only farmers are left.
func _check_ruin(id: StringName) -> void:
	var g: CastleGarrison = garrisons.get(id)
	if g == null or g.cleared or not g.has_humans() or g.humans_left() > 0:
		return
	if g.check_cleared(farms_held(id)):
		_on_cleared(id)
	elif not _emptied.has(id) and not was_empty.has(id):
		was_empty[id] = true
		_emptied.append(id)
		print("[castle] %s is empty: its farms will send new soldiers" % id)


## Castles emptied since the last call (each once until held again).
func take_emptied() -> Array[StringName]:
	var out := _emptied
	_emptied = []
	return out


## Role -> recruits of castle `id` on their way.
func pending_of(id: StringName) -> Dictionary:
	var out := {}
	for cid: int in recruits:
		var r: Dictionary = recruits[cid]
		if r["castle"] == id:
			out[r["role"]] = int(out.get(r["role"], 0)) + 1
	return out


## `days` of levy at castle `id`: the recruits due (CastleGarrison.levy_due
## with its farms of at least FarmWork.KEEP farmers) go: counted at once
## when no player is near the castle or the farm, else walking from the
## farm. Returns the roles counted at once.
func _levy(id: StringName, g: CastleGarrison, days: float) -> Array[StringName]:
	var out: Array[StringName] = []
	if g.humans_left() > 0:
		was_empty.erase(id)
	var pending := pending_of(id)
	if g.cleared or g.next_levy(pending) == &"":
		g.levy = 0.0
		return out
	var from := levy_farms(id)
	var n := g.levy_due(days, from.size(), pending)
	for i in n:
		var role := g.next_levy(pending)
		if role == &"":
			break
		var farm := from[(recruits_sent + i) % from.size()]
		if send_recruit(id, farm, role) == null:
			if g.join(role):
				out.append(role)
				recruits_joined += 1
		else:
			pending[role] = int(pending.get(role, 0)) + 1
	recruits_sent += n
	return out


## A recruit of `role` for castle `id` from farm `farm_id`: walking up the
## farm's road when a player is near the castle or the farm (returned),
## else null (the caller counts it at once).
func send_recruit(id: StringName, farm_id: StringName, role: StringName) -> Creature:
	var site := find(id)
	var def := FaunaDef.find(role)
	if site == null or not def is HumanDef or not farm_road.is_valid():
		return null
	var line: PackedVector3Array = farm_road.call(farm_id)
	if line.size() < 2:
		return null
	var near := false
	for v in _viewers:
		if CastleSites.flat(site.centre, v) <= ENTER or CastleSites.flat(line[0], v) <= ENTER:
			near = true
			break
	if not near or live_count() + recruits.size() >= CAP:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, recruits_sent, 0x7ec2])
	var at := line[0] + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
	var ahead := line[1] - line[0]
	var c := sim.spawn(def, rng.randf_range(def.scale_min, def.scale_max), at, sim.new_group(), atan2(-ahead.x, -ahead.z))
	c.castle = id
	c.raid = RECRUIT
	c.raid_home = true
	c.raid_to = site.centre
	c.home = site.centre
	c.state = Creature.State.PATROL
	RoadFollow.start_line(c, line, 1.5, false)
	recruits[c.id] = {"castle": id, "role": role, "farm": farm_id}
	print("[castle] a %s walks from %s to %s" % [role, farm_id, id])
	return c


## Recruits in their castle join it (a courtyard spot as home); with no
## player within LEAVE of one or its castle it is counted at once.
func _update_recruits(viewers: Array[Vector3]) -> void:
	for cid: int in recruits.keys():
		var r: Dictionary = recruits[cid]
		var c := sim.get_creature(cid)
		var site := find(r["castle"])
		if c == null or site == null:
			recruits.erase(cid)  # gone without dying (commands)
			continue
		var near := false
		for v in viewers:
			if CastleSites.flat(site.centre, v) <= LEAVE or CastleSites.flat(c.position, v) <= LEAVE:
				near = true
				break
		var arrived := site.covers(c.position.x, c.position.z)
		if near and not arrived:
			continue
		recruits.erase(cid)
		var g := garrison_of(site)
		if g.cleared or not g.join(r["role"]):
			sim.remove(cid)
			continue
		recruits_joined += 1
		if arrived and near:
			if not _live.has(site.id):
				_live[site.id] = {}
			(_live[site.id] as Dictionary)[cid] = r["role"]
			home_from_raid(site, c)
			print("[castle] a %s joined %s" % [r["role"], site.id])
		else:
			sim.remove(cid)
	_update_losses()


## Castles cleared since the last call (each once).
func take_cleared() -> Array[StringName]:
	var out := _cleared
	_cleared = []
	return out


## Its last human died: the stable's horses run off wild (the live ones
## leave on the next update, the rest are gone) and it is told once.
func _on_cleared(id: StringName) -> void:
	var live: Dictionary = _live.get(id, {})
	for cid: int in live:
		var c := sim.get_creature(cid)
		if c != null and live[cid] == CastleGarrison.HORSE and c.castle == id:
			MountRules.go_wild(c, sim.new_group())
	var g: CastleGarrison = garrisons.get(id)
	if g != null:
		var spare := g.count(CastleGarrison.HORSE)
		for cid: int in live:
			if live[cid] == CastleGarrison.HORSE:
				spare -= 1
		for i in maxi(spare, 0):
			g.died(CastleGarrison.HORSE)
	release_strays()
	print("[castle] %s cleared: a ruin for good" % id)
	_cleared.append(id)


## Live garrison horses that went wild (their rider died, or was snatched
## off) leave their castle for good: one fewer in its stable, and the
## horse a wild one in the spawner's cell where it is now (emptied with it;
## out of every active cell it is removed). Called on every update.
func release_strays() -> void:
	for id: StringName in _live.keys():
		var live: Dictionary = _live[id]
		for cid: int in live.keys():
			var c := sim.get_creature(cid)
			if c != null and c.castle != id:
				_release(id, cid)
				c.cell = FaunaSpawner.cell_of(c.position)
				if spawner != null and not spawner.active.has(c.cell):
					sim.remove(c.id)


## A human player takes stable horse `c` (RideService): it leaves its
## castle for good, one fewer in the stable (regrowth brings another).
func take(c: Creature) -> void:
	var id := c.castle
	c.castle = &""
	if (_live.get(id, {}) as Dictionary).has(c.id):
		_release(id, c.id)


## The castle whose live list holds `cid` though the creature left it.
func _stray_castle(cid: int) -> StringName:
	for id: StringName in _live:
		if (_live[id] as Dictionary).has(cid):
			var c := sim.get_creature(cid)
			if c == null or c.castle != id:
				return id
	return &""


func _release(id: StringName, cid: int) -> void:
	var live: Dictionary = _live.get(id, {})
	var role: StringName = live.get(cid, &"")
	live.erase(cid)
	var g: CastleGarrison = garrisons.get(id)
	if g != null and role != &"":
		g.died(role)
	_update_losses()


## Folds a castle's live humans back into its counts (removed, no corpses);
## `keep_raiders`: those out on a raid (and their horses) stay.
func fold(id: StringName, keep_raiders: bool = false) -> void:
	release_strays()
	var live: Dictionary = _live.get(id, {})
	for cid: int in live.keys():
		var c := sim.get_creature(cid)
		if keep_raiders and c != null and c.raid != 0:
			continue
		sim.remove(cid)
		live.erase(cid)
	if live.is_empty():
		_live.erase(id)


# --- Raids ---------------------------------------------------------------------

## Sends a raid party of `size` from `site` to the nest `nest_id` at
## `nest_pos` (docs/design/raids.md, "March and attack"): its roles by
## RaidRules.party_roles; a live human of a role that is free (not crew,
## not out already) goes first, the rest are spawned at the yard side of
## the gate, riders on stable horses while there are some (live horses not
## ridden first). All are tagged with the party (`party`, a new group) and
## head for the nest. Within CAP. Returns the raiders (not their horses).
func send_raid(site: CastleSite, party: int, nest_id: int, nest_pos: Vector3, size: int) -> Array[Creature]:
	var out: Array[Creature] = []
	var g := garrison_of(site)
	if not _live.has(site.id):
		_live[site.id] = {}
	var live: Dictionary = _live[site.id]
	var free := {}  # role -> [live creatures free to go]
	var have := {}  # role -> live count
	for cid: int in live:
		var c := sim.get_creature(cid)
		if c == null:
			continue
		var role: StringName = live[cid]
		have[role] = int(have.get(role, 0)) + 1
		if c.def is HumanDef and c.raid == 0 and c.post_of == 0 and c.state != Creature.State.FLEE:
			if not free.has(role):
				free[role] = []
			free[role].append(c)
	var available := {}
	for role in g.roles():
		available[role] = (free.get(role, []) as Array).size() + maxi(g.count(role) - int(have.get(role, 0)), 0)
	var roles := RaidRules.party_roles(g.roles(), available, size)
	var group := sim.new_group()
	var l := site.layout()
	var gate := l.gate - l.gate_out * (site.def.tower_size * 0.5 + 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, party, 0x4a1d])
	var budget := CAP - live_count()
	for role in roles:
		var c: Creature = null
		var list: Array = free.get(role, [])
		if not list.is_empty():
			c = list.pop_front()
		elif budget > 0:
			var def := FaunaDef.find(role)
			var local := gate + Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0)) \
					- l.gate_out * rng.randf_range(0.0, 4.0)
			var p := site.transform() * local
			p = Vector3(p.x, site.base, p.z)
			var out_dir := site.transform().basis * l.gate_out
			c = sim.spawn(def, rng.randf_range(def.scale_min, def.scale_max), p, group, atan2(-out_dir.x, -out_dir.z))
			c.castle = site.id
			live[c.id] = role
			budget -= 1
			if (def as HumanDef).mounted and budget > 0:
				_horse_for(site, c, live, budget, rng)
				if c.mount_id != 0:
					budget -= 1
		if c == null:
			break
		c.group = group
		c.raid = party
		c.raid_nest = nest_id
		c.raid_to = nest_pos
		c.raid_home = false
		c.home = nest_pos
		c.alarm_id = 0
		c.state = Creature.State.PATROL
		c.goal = Vector3.INF
		var horse := sim.get_creature(c.mount_id) if c.mount_id != 0 else null
		if horse != null:
			horse.raid = party
		out.append(c)
	if live.is_empty():
		_live.erase(site.id)
	_update_losses()
	return out


## A stable horse for raider `c` spawned at the gate: a live one standing
## in its stall first, else a new one while the stable has more horses than
## are live.
func _horse_for(site: CastleSite, c: Creature, live: Dictionary, budget: int, rng: RandomNumberGenerator) -> void:
	var steed := FaunaDef.find((c.def as HumanDef).mount_fauna)
	if steed == null:
		return
	var horses := 0
	for cid: int in live:
		if live[cid] != CastleGarrison.HORSE:
			continue
		horses += 1
		var h := sim.get_creature(cid)
		if h != null and h.mount_id == 0 and h.castle == site.id:
			h.position = c.position
			h.yaw = c.yaw
			h.state = Creature.State.IDLE
			sim.mount(c, h)
			return
	if horses >= garrison_of(site).count(CastleGarrison.HORSE) or budget <= 0:
		return
	var horse := sim.spawn(steed, rng.randf_range(steed.scale_min, steed.scale_max), c.position, sim.new_group(), c.yaw)
	horse.castle = site.id
	live[horse.id] = CastleGarrison.HORSE
	sim.mount(c, horse)


## A raider of `site` back home: no longer on the raid; it lives in the
## courtyard again (folded with the rest when nobody is near).
func home_from_raid(site: CastleSite, c: Creature) -> void:
	for x: Creature in [c, sim.get_creature(c.mount_id) if c.mount_id != 0 else null]:
		if x == null:
			continue
		x.raid = 0
		x.raid_nest = 0
		x.raid_to = Vector3.INF
		x.raid_home = false
		x.goal = Vector3.INF
		RoadFollow.stop(x)
	# A courtyard spot (an archer too: the walls are no way up from the yard).
	var spots := site.layout().spots
	var p := site.centre
	if not spots.is_empty():
		p = site.transform() * spots[c.id % spots.size()]
	c.home = Vector3(p.x, site.base, p.z)
	c.state = Creature.State.PATROL


## Folds raider `c` (and its horse) back into its castle's counts at once:
## it is home (removed; nobody saw it go).
func fold_raider(c: Creature) -> void:
	var live: Dictionary = _live.get(c.castle, {})
	if c.mount_id != 0:
		live.erase(c.mount_id)
		sim.remove(c.mount_id)
	live.erase(c.id)
	sim.remove(c.id)
	if live.is_empty():
		_live.erase(c.castle)


## Back to full strength (the missing spawn on the next update if near).
func fill(site: CastleSite) -> void:
	garrison_of(site).fill()
	_update_losses()


## Strikes the humans of `site` that are counted but not live off its
## counts (console `castle clear`). Returns how many.
func drop_unspawned(site: CastleSite) -> int:
	var g := garrison_of(site)
	var have := {}
	var live: Dictionary = _live.get(site.id, {})
	for cid: int in live:
		have[live[cid]] = int(have.get(live[cid], 0)) + 1
	var n := 0
	for role: StringName in g.full:
		if HumanDef.by_id(role) == null:
			continue
		while g.count(role) > int(have.get(role, 0)):
			g.died(role)
			n += 1
	_update_losses()
	return n


## Role -> humans of `site` counted but not live (free to go on a raid
## nobody sees; no catapults or horses).
func unspawned(site: CastleSite) -> Dictionary:
	var g := garrison_of(site)
	var out := {}
	for role: StringName in g.left:
		if role != CastleGarrison.CATAPULT and role != CastleGarrison.HORSE:
			out[role] = g.count(role)
	var live: Dictionary = _live.get(site.id, {})
	for cid: int in live:
		if out.has(live[cid]):
			out[live[cid]] = maxi(int(out[live[cid]]) - 1, 0)
	return out


## Raiders of `site` that fell where nobody saw (`roles`, one each) are
## struck off its counts; its last human gone, it is cleared.
func strike_off(site: CastleSite, roles: Array[StringName]) -> void:
	if roles.is_empty():
		return
	var g := garrison_of(site)
	for role in roles:
		g.died(role)
	_check_ruin(site.id)
	_update_losses()


## Nobody left (cleared, with no XP): the live humans go too.
func empty(site: CastleSite) -> void:
	fold(site.id)
	garrison_of(site).empty()
	_update_losses()


## Spawns the humans of `site` that should be live and are not, at most
## `budget`. Returns how many.
func _spawn_missing(site: CastleSite, budget: int) -> int:
	var g := garrison_of(site)
	if not _live.has(site.id):
		_live[site.id] = {}
	var live: Dictionary = _live[site.id]
	var have := {}
	for cid: int in live:
		have[live[cid]] = int(have.get(live[cid], 0)) + 1
	var made := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, live.size(), 0x6a2])
	var group := sim.new_group()
	var herd := 0
	var stall_skip := 0
	var fresh := {}
	for role in g.roles():
		var def := FaunaDef.find(role)
		var tame := role == CastleGarrison.HORSE and def != null
		if not (def is HumanDef or def is SiegeDef or tame):
			continue
		if tame and herd == 0:
			herd = sim.new_group()  # the stable's horses are a herd of their own
		if tame:
			# Ridden horses are out of the stable: the rest take its stalls.
			var ridden := 0
			for cid: int in live:
				var h := sim.get_creature(cid)
				if live[cid] == CastleGarrison.HORSE and h != null and h.mount_id != 0:
					ridden += 1
			have[role] = int(have.get(role, 0)) - ridden
			stall_skip = ridden
		var n := int(have.get(role, 0))
		var limit := g.count(role) - (stall_skip if tame else 0)
		var mounted := def is HumanDef and (def as HumanDef).mounted
		while n < limit and made < budget:
			var p := post(site, def, n)
			# Catapults face out of the castle, away from its middle.
			var out := p - site.centre
			var yaw := atan2(-out.x, -out.z) if def is SiegeDef else rng.randf() * TAU
			if mounted:
				yaw = atan2(-out.x, -out.z) + PI  # facing in, the gate's way does not matter
			var c := sim.spawn(def, rng.randf_range(def.scale_min, def.scale_max), p, 0 if def is SiegeDef else (herd if tame else group), yaw)
			c.castle = site.id
			live[c.id] = role
			fresh[c.id] = true
			n += 1
			made += 1
			# A mounted role takes a horse from the stable (none left: on foot).
			var steed := FaunaDef.find((def as HumanDef).mount_fauna) if mounted else null
			if steed != null and made < budget and int(have.get(CastleGarrison.HORSE, 0)) < g.count(CastleGarrison.HORSE):
				if herd == 0:
					herd = sim.new_group()
				var horse := sim.spawn(steed, rng.randf_range(steed.scale_min, steed.scale_max), p, herd, yaw)
				horse.castle = site.id
				live[horse.id] = CastleGarrison.HORSE
				fresh[horse.id] = true
				have[CastleGarrison.HORSE] = int(have.get(CastleGarrison.HORSE, 0)) + 1
				sim.mount(c, horse)
				c.home = Vector3(p.x, p.y, p.z)
				made += 1
	if live.is_empty():
		_live.erase(site.id)
	else:
		assign_crews(site.id, fresh)
	return made


## Posts footmen of a castle beside each live siege engine short of crew
## (those spawned just now, `fresh`, first; they are put at their spots).
func assign_crews(id: StringName, fresh: Dictionary = {}) -> void:
	var live: Dictionary = _live.get(id, {})
	var free: Array[Creature] = []
	var engines: Array[Creature] = []
	for cid: int in live:
		var c := sim.get_creature(cid)
		if c == null:
			continue
		if c.def is SiegeDef:
			engines.append(c)
		elif c.def is HumanDef and (c.def as HumanDef).role == &"footman" and c.post_of == 0:
			free.append(c)
	free.sort_custom(func(a: Creature, b: Creature) -> bool:
		return fresh.has(a.id) and not fresh.has(b.id))
	for e in engines:
		var have := 0
		for cid: int in live:
			var c := sim.get_creature(cid)
			if c != null and c.post_of == e.id:
				have += 1
		while have < (e.def as SiegeDef).crew and not free.is_empty():
			var man: Creature = free.pop_front()
			man.post_of = e.id
			if fresh.has(man.id):
				var spot := SiegeBrain.crew_spot(e.position, e.yaw, man.id % 2)
				man.position = Vector3(spot.x, e.position.y, spot.z)
				man.home = man.position
			have += 1


## Where the `n`th live human (or siege engine) of `def` stands at `site`
## (world).
func post(site: CastleSite, def: FaunaDef, n: int) -> Vector3:
	var l := site.layout()
	var local := Vector3.ZERO
	if def is SiegeDef and not l.catapult_spots.is_empty():
		local = l.catapult_spots[n % l.catapult_spots.size()]
	elif def.id == CastleGarrison.HORSE and not l.stable_spots.is_empty():
		local = TameBrain.stall(l, n)
	elif def is HumanDef and (def as HumanDef).post == HumanDef.POST_WALL and not l.wall_walk.is_empty():
		# Spread round the walls; a second round stands 2 m along.
		var k := l.wall_walk.size()
		var i := (n * maxi(k / 3, 1) + n / k) % k
		local = l.wall_walk[i]
		local.y = 0.0
		if n >= k:
			var along := Vector3(1, 0, 0) if absf(local.x) < absf(local.z) else Vector3(0, 0, 1)
			local += along * 2.0 * float(n / k)
	elif not l.spots.is_empty():
		var order := _order(site)
		var k := n % order.size()
		if def is HumanDef and (def as HumanDef).mounted:
			# Riders take the spots from the other end (footmen from the first;
			# by role name, so a castle's two mounted roles do not share one).
			k = (order.size() - 1 - n - (order.size() / 3 if (def as HumanDef).missile != &"" else 0)) % order.size()
			k = (k + order.size()) % order.size()
		local = l.spots[order[k]]
		if n >= order.size():
			local += Vector3(0.8, 0, 0.8) * float(n / order.size())
	var p := site.transform() * local
	return Vector3(p.x, site.base, p.z)


func _order(site: CastleSite) -> Array:
	if not _orders.has(site.id):
		var order := range(site.layout().spots.size())
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([site.layout_seed, 0x5b07])
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t: int = order[i]
			order[i] = order[j]
			order[j] = t
		_orders[site.id] = order
	return _orders[site.id]


## Forgets live ids that are gone from the sim without dying (commands).
func _prune(id: StringName) -> void:
	var live: Dictionary = _live.get(id, {})
	for cid: int in live.keys():
		if not sim.creatures.has(cid):
			live.erase(cid)


func _near(from: Vector3, radius: float) -> Array[CastleSite]:
	var out: Array[CastleSite] = []
	if sites != null:
		out = sites.near(from, radius)
	for s in extra:
		if CastleSites.flat(s.centre, from) <= radius:
			out.append(s)
	return out


func update_losses() -> void:
	_update_losses()


func _update_losses() -> void:
	for id: StringName in garrisons:
		sim.castle_losses[id] = (garrisons[id] as CastleGarrison).lost()
