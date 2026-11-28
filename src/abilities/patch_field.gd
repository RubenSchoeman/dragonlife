class_name PatchField
extends RefCounted
## Every ground patch in the world (PatchDef: frost, ice, mud, …). Plain
## rules, on every machine: the server's field is the truth; a client
## rebuilds its copy from the server's records (`set_records`) so the same
## queries (is this spot slowed, is there ice under it) run on the machine
## that moves a body. Patches are filed in a spatial hash so a query is one
## lookup. See docs/design/kin.md, "Part b".

## Hash cell size (m). A patch's radius is at most this.
const CELL := 8.0
## A query body's radius is at most this (m); patches are filed this much
## wider.
const SLACK := 2.0
## Patches at once; laying past it drops the oldest.
const MAX_PATCHES := 400
## Laying a kind within this share of its radius of a patch of the same
## kind feeds that one (it lasts longer) instead of adding one.
const MERGE_SHARE := 0.5
## Ice holds a body whose feet are no more than this under its top (m).
const ICE_DEPTH := 1.5
## Animals still see a body in a hiding patch (steam) from this near (m).
const HIDE_SEEN := 4.0

## Patch id -> PatchSpot.
var patches := {}
var max_patches := MAX_PATCHES
## Bumped on every change a client draws or needs.
var version := 0
## Counts for tests and the `patch` command: "laid", "fed", "cleared",
## "dropped" (oldest dropped at the limit), "ended".
var stats := {}

var _hash := {}  # Vector2i -> Array[int] of patch ids
var _next_id := 1
var _next_end := INF


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## Lays a patch of `def` with its foot at `at` (server). `water`: on the
## water surface. First takes away the patches `def` clears there; feeds a
## patch of the same kind within MERGE_SHARE of its radius instead of adding
## one. Returns the patch laid or fed.
func lay(def: PatchDef, at: Vector3, now: float, water := false, by := 0) -> PatchSpot:
	if not def.clears.is_empty():
		for s: PatchSpot in near(at, def.radius):
			if def.clears.has(s.def.id) and _flat_distance(s.position, at) <= def.radius + s.def.radius:
				_remove(s)
				_count("cleared")
	for s: PatchSpot in near(at, 0.0):
		if s.def == def and s.on_water == water and _flat_distance(s.position, at) <= def.radius * MERGE_SHARE \
				and absf(s.position.y - at.y) <= 2.0:
			s.ends = maxf(s.ends, now + def.seconds)
			s.by = by
			_next_end = minf(_next_end, s.ends)
			_count("fed")
			return s
	if patches.size() >= max_patches:
		_drop_oldest()
	var s := PatchSpot.new()
	s.id = _next_id
	_next_id += 1
	s.def = def
	s.position = at
	s.on_water = water
	s.by = by
	s.started = now
	s.ends = now + def.seconds
	_add(s)
	_count("laid")
	return s


## Takes away every patch ending by `now`.
func step(now: float) -> void:
	if now < _next_end:
		return
	_next_end = INF
	for s: PatchSpot in patches.values():
		if s.ends <= now:
			_remove(s)
			_count("ended")
		else:
			_next_end = minf(_next_end, s.ends)


## The patches a body of radius `r` (≤ SLACK) centred at `point` is in.
func at(point: Vector3, r: float = 0.0) -> Array[PatchSpot]:
	var out: Array[PatchSpot] = []
	for id: int in _hash.get(cell_of(point), []):
		var s: PatchSpot = patches[id]
		if s.covers(point, r):
			out.append(s)
	return out


## Patches filed in the cell of `point` and, for `reach` > 0, the cells
## within `reach` of it (each once).
func near(point: Vector3, reach: float) -> Array[PatchSpot]:
	var out: Array[PatchSpot] = []
	var seen := {}
	var lo := cell_of(point - Vector3(reach, 0.0, reach))
	var hi := cell_of(point + Vector3(reach, 0.0, reach))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for id: int in _hash.get(Vector2i(x, z), []):
				if not seen.has(id):
					seen[id] = true
					out.append(patches[id])
	return out


## The strongest slow on a body of radius `r` at `point` (1 = none).
func slow_at(point: Vector3, r: float = 0.0) -> float:
	var f := 1.0
	for s in at(point, r):
		f = minf(f, s.def.slow)
	return f


## The walkable patch (ice) under feet at `feet`, or null: within its
## radius across and no more than ICE_DEPTH under its top.
func ice_at(feet: Vector3) -> PatchSpot:
	for id: int in _hash.get(cell_of(feet), []):
		var s: PatchSpot = patches[id]
		if s.def.walkable and _flat_distance(s.position, feet) <= s.def.radius \
				and feet.y >= s.position.y - ICE_DEPTH and feet.y <= s.position.y + s.def.height:
			return s
	return null


## Whether no fire may catch at `point` (a patch there blocks fire).
func blocks_fire(point: Vector3) -> bool:
	for s in at(point, 0.5):
		if s.def.blocks_fire:
			return true
	return false


## Whether a body of radius `r` at `point` is hidden in a patch (steam).
func hides_at(point: Vector3, r: float = 0.0) -> bool:
	for s in at(point, r):
		if s.def.hides:
			return true
	return false


## Takes away every patch of a kind in `ids` (every kind when empty) within
## `radius` of `at`. Returns how many went.
func remove_near(at_point: Vector3, radius: float, ids: Array[StringName] = []) -> int:
	var out := 0
	for s: PatchSpot in near(at_point, radius):
		if (ids.is_empty() or ids.has(s.def.id)) and _flat_distance(s.position, at_point) <= radius + s.def.radius:
			_remove(s)
			out += 1
	return out


## Takes every patch away.
func clear() -> void:
	patches.clear()
	_hash.clear()
	_next_end = INF
	version += 1


## Patches within `reach` of `near_point` (INF: all) as records.
func records(now: float, near_point: Vector3 = Vector3.INF, reach: float = INF) -> Array:
	var out := []
	for s: PatchSpot in patches.values():
		if near_point == Vector3.INF or _flat_distance(s.position, near_point) <= reach:
			out.append(s.to_record(now))
	return out


## Client: the server's patches near this machine (records), on this
## machine's clock `now`. Replaces the copy.
func set_records(list: Array, now: float) -> void:
	patches.clear()
	_hash.clear()
	_next_end = INF
	for r: Variant in list:
		var s := PatchSpot.from_record(r, now) if r is Array else null
		if s != null:
			_add(s)
	version += 1


func describe() -> String:
	var kinds := {}
	for s: PatchSpot in patches.values():
		kinds[s.def.id] = int(kinds.get(s.def.id, 0)) + 1
	return "%d patches %s (limit %d); %s" % [patches.size(), str(kinds), max_patches, str(stats)]


# --- Inside -------------------------------------------------------------------

func _add(s: PatchSpot) -> void:
	patches[s.id] = s
	_next_id = maxi(_next_id, s.id + 1)
	_next_end = minf(_next_end, s.ends)
	var reach := s.def.radius + SLACK
	var lo := cell_of(s.position - Vector3(reach, 0.0, reach))
	var hi := cell_of(s.position + Vector3(reach, 0.0, reach))
	s.cells.clear()
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var c := Vector2i(x, z)
			s.cells.append(c)
			if not _hash.has(c):
				_hash[c] = []
			(_hash[c] as Array).append(s.id)
	version += 1


func _remove(s: PatchSpot) -> void:
	if not patches.has(s.id):
		return
	patches.erase(s.id)
	for c in s.cells:
		var ids: Array = _hash.get(c, [])
		ids.erase(s.id)
		if ids.is_empty():
			_hash.erase(c)
	version += 1


func _drop_oldest() -> void:
	var oldest: PatchSpot = null
	for s: PatchSpot in patches.values():
		if oldest == null or s.started < oldest.started:
			oldest = s
	if oldest != null:
		_remove(oldest)
		_count("dropped")


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _count(what: String) -> void:
	stats[what] = int(stats.get(what, 0)) + 1
