class_name CastleGround
extends RefCounted
## Where creatures stand on a castle: the plinth's top inside the footprint,
## the top of a wall, tower or the keep where one stands (so a creature
## beside it meets a cliff and is blocked, and one already up on a wall walks
## along it), and a ramp down from the gate to the ground outside. Elsewhere
## the terrain. A broken segment's rubble is stood on instead. Plain class, used by WorldCreatureTerrain for every animal
## and human. See docs/design/humans.md, "Brain".

## The gate ramp falls this much per metre (gentler than
## CreatureMotion.MAX_SLOPE, so humans walk up it).
const RAMP_SLOPE := 0.8
## The ramp is at least this long (m) and at most RAMP_MAX.
const RAMP_MIN := 2.0
const RAMP_MAX := 12.0
## Boxes starting this high or more over the plinth (the gate's lintel) are
## walked under, not on.
const OVERHEAD := 1.0

## Where the castles stand (null: only `extra`).
var sites: CastleSites
## Sites checked as well (tests).
var extra: Array[CastleSite] = []


func _init(p_sites: CastleSites = null) -> void:
	sites = p_sites


## The castle whose footprint or gate ramp covers (x, z), or null.
func site_at(x: float, z: float) -> CastleSite:
	if sites != null:
		var s := sites.site_of(CastleSites.cell_of(x, z))
		if s != null and s.covers(x, z, RAMP_MAX):
			return s
	for s in extra:
		if s.covers(x, z, RAMP_MAX):
			return s
	return null


## Standing height at (x, z) where the terrain is at `ground`.
func height_at(x: float, z: float, ground: float) -> float:
	var s := site_at(x, z)
	return ground if s == null else stand(s, x, z, ground)


## Standing height on castle `s` at (x, z), the terrain being at `ground`.
static func stand(s: CastleSite, x: float, z: float, ground: float) -> float:
	var local := Vector2(x - s.centre.x, z - s.centre.z).rotated(-s.yaw)
	var half := s.footprint * 0.5
	if absf(local.x) > half or absf(local.y) > half:
		return maxf(ground, _ramp(s, local, ground))
	var top := 0.0
	for seg in s.layout().segments:
		var b := seg.bounds
		if local.x < b.position.x or local.x > b.end.x or local.y < b.position.z or local.y > b.end.z:
			continue
		for box in (s.rubble(seg) if s.broken.has(seg.index) else seg.boxes):
			if box.position.y >= OVERHEAD:
				continue
			if local.x >= box.position.x and local.x <= box.end.x and local.y >= box.position.z and local.y <= box.end.z:
				top = maxf(top, box.end.y)
	return s.base + top


## The ramp's length (m) and how far it falls (m) for castle `s`.
static func ramp_size(s: CastleSite) -> Vector2:
	var drop := maxf(s.base - s.ground_low, 0.0)
	return Vector2(clampf(drop / RAMP_SLOPE, RAMP_MIN, RAMP_MAX), drop)


## The ramp in the castle's frame: [outward unit (x z), along unit, start
## distance from the middle, width, length, drop].
static func ramp_frame(s: CastleSite) -> Dictionary:
	var l := s.layout()
	var size := ramp_size(s)
	var out := l.gate_out
	return {"out": out, "along": Vector3(absf(out.z), 0.0, absf(out.x)), "start": s.footprint * 0.5,
			"width": s.def.gate_width, "length": size.x, "drop": size.y}


## Height of the ramp's top at local (x, z) (-INF off the ramp).
static func _ramp(s: CastleSite, local: Vector2, _ground: float) -> float:
	var f := ramp_frame(s)
	var out: Vector3 = f["out"]
	var along: Vector3 = f["along"]
	var p := Vector3(local.x, 0.0, local.y)
	var d := p.dot(out) - float(f["start"])
	if d < 0.0 or d > float(f["length"]) or absf(p.dot(along)) > float(f["width"]) * 0.5:
		return -INF
	return s.base - float(f["drop"]) * d / float(f["length"])
