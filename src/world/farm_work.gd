class_name FarmWork
extends RefCounted
## One farm's fields and farmers (beside FarmHerds for its pens): each
## plot's state (seeded, then grown by the clock and worked by farmers),
## how many farmers it has, and the barn's tally of what they brought in
## (the store Phase 27 builds on). A farm nobody touched (no farmer, dragon
## or command changed a plot) is worked out again from the seed and the
## clock on every machine, so it is not saved. Plain class. See
## docs/design/farms.md, "Phase 26".

var farm_id := &""
var plots: Array[PlotState] = []
var farmers_full := 0
var farmers_left := 0
## Good id -> units in the barn.
var barn := {}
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
## Live farmers' claims: "plot<i>" or "pen<i>" -> creature id (server
## only, not saved), so two never take the same job.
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
## too and the harvests go to the barn. True when any plot changed.
func advance(now: float, live: bool = false) -> bool:
	var slow := 0.0 if live else FieldRules.slowness(plots.size(), farmers_left)
	if live:
		live_at = now
	var changed := false
	for i in plots.size():
		var s := plots[i]
		var before := key_of(s)
		for got: Array in FieldRules.advance(s, now, picker(i), slow, live_at):
			add_to_barn(got[0], int(got[1]), false)
		if key_of(s) != before:
			changed = true
	if changed:
		version += 1
	return changed


## A farmer does `job` on plot `index` at hour `now`; the harvest goes to
## the barn (`to_barn`; a live farmer carries it there instead). Returns
## the harvest ([good, units] or empty).
func work(index: int, job: StringName, now: float, to_barn: bool = true) -> Array:
	if index < 0 or index >= plots.size():
		return []
	var s := plots[index]
	if FieldRules.job_of(s) != job:
		return []
	var got := FieldRules.work(s, job, now, picker(index))
	if not got.is_empty() and to_barn:
		add_to_barn(got[0], int(got[1]))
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


## Adds a harvest to the barn. `touch` false: the off-screen work-out's,
## which the seed and the clock give again (the farm stays untouched).
func add_to_barn(good: StringName, units: int, touch: bool = true) -> void:
	if good == &"" or units <= 0:
		return
	barn[good] = int(barn.get(good, 0)) + units
	touched = touched or touch
	version += 1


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
## "barn": {good: n}} (farms.json, beside FarmHerds' keys).
func to_save() -> Dictionary:
	var p: Array = []
	for s in plots:
		p.append(s.to_save())
	var b := {}
	for good: StringName in barn:
		b[String(good)] = int(barn[good])
	return {"plots": p, "farmers": farmers_left, "barn": b}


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
	var b: Variant = data.get("barn", null)
	if b is Dictionary:
		touched = true
		barn.clear()
		for good: Variant in b:
			if int(b[good]) > 0:
				barn[StringName(str(good))] = int(b[good])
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
	return "%d plots (%s), farmers %d/%d" % [plots.size(), ", ".join(parts), farmers_left, farmers_full]
