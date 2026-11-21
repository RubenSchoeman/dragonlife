class_name FarmWorkService
extends RefCounted
## The farms' fields (and, from task 3, their farmers) on the server: each
## farm's FarmWork, made on first look from the seed and any saved record;
## once a second the farms within RANGE of a player are brought to the
## clock (their plots grow; with no live farmers the farmers' work is worked
## out too), so the farm state record sent to clients stays current. Farms
## further off wait until looked at. Plain class (FaunaService runs it). See
## docs/design/farms.md, "Phase 26".

## Farms this near a player (m) are kept current (EntitySync's castle range).
const RANGE := 1500.0

var sites: FarmSites
## Farms checked as well (tests).
var extra: Array[FarmSite] = []
## farm id -> FarmWork (made on first look).
var works := {}
## farm id -> save record not yet applied.
var _saved := {}
var _found := {}


func _init(p_sites: FarmSites = null) -> void:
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
		works[site.id] = w
	return works[site.id]


## Whether a farm's farmers are out and doing the jobs themselves (task 3).
func is_live(_id: StringName) -> bool:
	return false


## Brings the farms within RANGE of `viewers` to hour `now`.
func update(viewers: Array[Vector3], now: float) -> void:
	var seen := {}
	for v in viewers:
		for f in _near(v, RANGE):
			if seen.has(f.id):
				continue
			seen[f.id] = true
			work_of(f).advance(now, is_live(f.id))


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
		if not (rec.has("plots") or rec.has("farmers") or rec.has("barn")):
			continue
		var fid := StringName(str(id))
		if works.has(fid):
			(works[fid] as FarmWork).from_save(rec)
		else:
			_saved[fid] = rec


static func _merge(out: Dictionary, id: String, rec: Dictionary) -> void:
	var into: Dictionary = out.get(id, {})
	for k: Variant in rec:
		if k in ["plots", "farmers", "barn"]:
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
