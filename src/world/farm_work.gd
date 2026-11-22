class_name FarmWork
extends RefCounted
## One farm's fields and farmers (beside FarmHerds for its pens): each
## plot's state (seeded, then grown by the clock and worked by farmers),
## how many farmers it has, and the barn's store of what they brought in
## (FarmStore, Phase 27). A farm nobody touched (no farmer, dragon
## or command changed a plot) is worked out again from the seed and the
## clock on every machine, so it is not saved. Plain class. See
## docs/design/farms.md, "Phase 26".

## A farm with at least this many farmers regrows the rest (one an in-game
## day) and sends its castle recruits (Phase 28; FarmHerds: heads a pen).
const KEEP := 2

var farm_id := &""
var plots: Array[PlotState] = []
var farmers_full := 0
var farmers_left := 0
## The barn's store (its capacity from the style).
var store := FarmStore.new(120)
## A farmer, a dragon or a command changed a plot (saved from then on).
var touched := false
## Goes up on every change that clients see.
var version := 0
## The last hour its farmers were out (live): the off-screen work-out does
## no job before it. Not saved (a restart forgets it: harmless).
var live_at := -INF
## Farmers who ran indoors from a dragon stay in until this hour (server
## only, not saved).
var hide_until := -INF
## The load hour of the last load to the castle (CarryRules; saved once a
## load went). -INF until the farm is first brought to the clock.
var carried := -INF
## Progress toward the next farmer regrown (0..1; saved "farmer_regrow").
var regrow := 0.0
## A load is wanted now, whatever the hour (console; a live farmer takes it).
var cart_wanted := false
## Sends a load ([[good, units], ...]) to the castle's store (set by
## FarmWorkService on the server; unset: no loads leave).
var ship := Callable()
## Live farmers' claims: "plot<i>", "pen<i>" or "cart" -> creature id
## (server only, not saved), so two never take the same job.
var claims := {}
## Seeds and the crop weights of its style.
var _seed := 0
var _weights := {}


## A farm's work as the seed gives it: its plots at their starting states,
## every farmer there. `plot_count` is how many plots its layout has.
static func of(site: FarmSite, plot_count: int) -> FarmWork:
	var w := FarmWork.new()
	w.farm_id = site.id
	w._seed = site.layout_seed
	if site.def != null:
		w._weights = site.def.crop_weights
		w.farmers_full = site.def.farmers
		w.store.capacity = site.def.store_capacity
		w.store.start_coin = maxi(site.def.start_coin, 0)
		w.store.coin = w.store.start_coin
	w.farmers_left = w.farmers_full
	for i in plot_count:
		w.plots.append(FieldRules.seeded(hash([w._seed, i, 0x51e1d]), w.picker(i)))
	return w


## The crop plot `index` is sown with on cycle `cycle` (a Callable for
## FieldRules: pick.call(cycle)).
func picker(index: int) -> Callable:
	return func(cycle: int) -> StringName:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([_seed, index, cycle, 0xc209])
		return FieldRules.pick_crop(_weights, rng.randf())


## Brings every plot to hour `now`. `live`: its farmers are spawned and do
## the jobs themselves (the plots only grow); else their work is worked out
## too and the harvests go to the store. True when any plot changed.
func advance(now: float, live: bool = false) -> bool:
	var slow := 0.0 if live else FieldRules.slowness(plots.size(), farmers_left)
	if live:
		live_at = now
	var before := look_key()
	if carried == -INF:
		carried = now  # first look: no loads from before it
	elif not live and ship.is_valid() and farmers_left > 0:
		# The loads since the last one (none while its farmers were out):
		# the fields up to each load hour first, so a load takes what was
		# in the store then.
		for h in CarryRules.hours_between(maxf(carried, live_at), now):
			_grow(h, slow)
			send_load(h)
	_grow(now, slow)
	var changed := look_key() != before
	if changed:
		version += 1
	return changed


func _grow(now: float, slow: float) -> void:
	for i in plots.size():
		for got: Array in FieldRules.advance(plots[i], now, picker(i), slow, live_at):
			store_add(got[0], int(got[1]), false)


## The load of load hour `hour` (off-screen: shipped at once). Takes it out
## of the store and ships it; returns it (empty: too little, or no castle
## to ship to). `carried` becomes `hour` either way.
func send_load(hour: float) -> Array:
	carried = maxf(carried, hour)
	var got := take_load()
	if not got.is_empty():
		ship.call(got)
	return got


## Takes a load out of the store (CarryRules.load) for a farmer to carry;
## empty when the store holds too little or no castle takes loads.
func take_load() -> Array:
	if not ship.is_valid():
		return []
	var got := CarryRules.load(store)
	if not got.is_empty():
		touched = true
		version += 1
	return got


## A farmer does `job` on plot `index` at hour `now`; the harvest goes to
## the store (`to_barn`; a live farmer carries it there instead). Returns
## the harvest ([good, units] or empty).
func work(index: int, job: StringName, now: float, to_barn: bool = true) -> Array:
	if index < 0 or index >= plots.size():
		return []
	var s := plots[index]
	if FieldRules.job_of(s) != job:
		return []
	var got := FieldRules.work(s, job, now, picker(index))
	if not got.is_empty() and to_barn:
		store_add(got[0], int(got[1]))
	touched = true
	version += 1
	return got


## Claims job `key` for creature `id`; false when another holds it.
func claim(key: String, id: int) -> bool:
	if claims.has(key) and int(claims[key]) != id:
		return false
	claims[key] = id
	return true


## Whether job `key` is free for creature `id`.
func is_free(key: String, id: int) -> bool:
	return not claims.has(key) or int(claims[key]) == id


## Drops every claim of creature `id`.
func release(id: int) -> void:
	for key: String in claims.keys():
		if int(claims[key]) == id:
			claims.erase(key)


## A dragon eats up to `n` portions of plot `index`; returns how many.
func eat(index: int, n: float, now: float) -> float:
	if index < 0 or index >= plots.size():
		return 0.0
	var took := FieldRules.eat(plots[index], n, now)
	if took > 0.0:
		touched = true
		version += 1
	return took


## Sets a plot (console).
func set_plot(index: int, stage: int, crop: StringName, now: float) -> void:
	if index < 0 or index >= plots.size():
		return
	var s := plots[index]
	s.stage = clampi(stage, FieldRules.STUBBLE, FieldRules.RIPE)
	if s.stage == FieldRules.PLOUGHED:
		s.crop = &""
	elif crop != &"":
		s.crop = crop
	elif s.crop == &"":
		s.crop = picker(index).call(s.cycle)
	s.at = now
	s.watered = false
	s.eaten = 0.0
	touched = true
	version += 1


## Puts goods in the store; returns the units that went in (a full store
## turns the rest away). `touch` false: the off-screen work-out's, which
## the seed and the clock give again (the farm stays untouched).
func store_add(good: StringName, units: float, touch: bool = true) -> float:
	if good == &"" or units <= 0.0:
		return 0.0
	var took := store.add(good, units)
	if took > 0.0:
		touched = touched or touch
		version += 1
	return took


## Puts `n` coins in the purse (taken out when negative, no further than it
## holds); returns the change. Touches the farm (saved).
func coin_add(n: int) -> int:
	var change := n if n >= 0 else -mini(-n, store.coin)
	if change == 0:
		return 0
	store.coin += change
	touched = true
	version += 1
	return change


## Takes goods out of the store (console; Phase 28's carts); returns units.
func store_take(good: StringName, units: float) -> float:
	var took := store.take(good, units)
	if took > 0.0:
		touched = true
		version += 1
	return took


## A dragon eats up to `portions` off the most filling edible good in the
## store: [good, portions eaten] (FarmStore.bite).
func store_bite(portions: float) -> Array:
	var got := store.bite(portions)
	if float(got[1]) > 0.0:
		touched = true
		version += 1
	return got


## `days` of in-game time pass: with at least KEEP farmers left and some
## missing, one comes back a day. Returns how many came back.
func regrow_farmers(days: float) -> int:
	if farmers_left < KEEP or farmers_left >= farmers_full:
		regrow = 0.0
		return 0
	if days <= 0.0:
		return 0
	regrow += days
	var n := 0
	while regrow >= 1.0 and farmers_left < farmers_full:
		regrow -= 1.0
		farmers_left += 1
		n += 1
	if farmers_left >= farmers_full:
		regrow = 0.0
	touched = true
	if n > 0:
		version += 1
	return n


## One farmer gone (killed).
func farmer_died() -> void:
	farmers_left = maxi(farmers_left - 1, 0)
	touched = true
	version += 1


## What a plot looks like (crop, stage, eaten): FieldView redraws on change.
static func key_of(s: PlotState) -> String:
	return "%s:%d:%d" % [s.crop, s.stage, floori(s.eaten)]


## Every plot's look in one string.
func look_key() -> String:
	var parts := PackedStringArray()
	for s in plots:
		parts.append(key_of(s))
	return ",".join(parts)


## Whether it is saved (see `touched`).
func differs() -> bool:
	return touched


## {"plots": [[crop, stage, at, watered, eaten, cycle], ...], "farmers": n,
## "store": {good: units}, "carried": hour} (farms.json, beside FarmHerds'
## keys).
func to_save() -> Dictionary:
	var p: Array = []
	for s in plots:
		p.append(s.to_save())
	var out := {"plots": p, "farmers": farmers_left, "store": store.to_save()}
	if carried > -INF:
		out["carried"] = snappedf(carried, 0.001)
	if regrow > 0.0:
		out["farmer_regrow"] = snappedf(regrow, 0.0001)
	if store.coin_differs():
		out["coin"] = store.coin
	return out


## Takes a saved record (missing keys keep the seed's). Plots beyond the
## layout's are dropped; farmers are capped at full.
func from_save(data: Dictionary) -> void:
	var p: Variant = data.get("plots", null)
	if p is Array:
		touched = true
		for i in mini((p as Array).size(), plots.size()):
			if p[i] is Array:
				plots[i].from_save(p[i])
	if data.has("farmers"):
		touched = true
		farmers_left = clampi(int(data["farmers"]), 0, farmers_full)
	var b: Variant = data.get("store", null)
	if b is Dictionary:
		touched = true
		store.from_save(b)
	if data.has("coin"):
		touched = true
		store.coin_from_save(data["coin"])
	if data.has("carried"):
		carried = float(data["carried"])
	regrow = clampf(float(data.get("farmer_regrow", 0.0)), 0.0, 0.9999)
	version += 1


func describe() -> String:
	var counts := {}
	for s in plots:
		var k := FieldRules.STAGE_NAMES[s.stage]
		counts[k] = int(counts.get(k, 0)) + 1
	var parts := PackedStringArray()
	for k: String in FieldRules.STAGE_NAMES:
		if counts.has(k):
			parts.append("%s %d" % [k, counts[k]])
	var last := ", last load at day %d %02d:00" % [floori(carried / 24.0), floori(fposmod(carried, 24.0))] if carried > -INF else ""
	return "%d plots (%s), farmers %d/%d, store %s%s" % [plots.size(), ", ".join(parts), farmers_left, farmers_full, store.describe(), last]
