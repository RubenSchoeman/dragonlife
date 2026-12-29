class_name CaveLevelLayout
extends RefCounted
## The rooms and tunnels of one cave test level, made from its number (the
## same on every machine). Plain class: CaveLevelShape and
## TerrainGraphBuilder turn it into terrain. See docs/design/cave_level.md.
##
## A room is an ellipsoid with a flat floor; a tunnel is a capsule from one
## room to another with a flat floor. Every room is reached from the hub by
## tunnels an adult can walk (`narrow` or wider); `crawl` tunnels are extra:
## shortcuts and dead-end dens only the small stages fit through.

## Tunnel width classes: radius (m). With the flat floor (FLOOR_CUT) a tunnel
## is 1.6 × radius high and wide at the floor.
##   crawl   1.6 m high: hatchlings and juveniles; adolescents and adults dig
##   narrow  3.2 m high: every stage walks, nobody flies
##   wide    7.2 m high: the young fly, an adult walks and hops
##   grand  14.4 m high, 18 m across: an adult flies (13 m wingspan)
const TUNNEL_RADIUS := {&"crawl": 1.0, &"narrow": 2.0, &"wide": 4.5, &"grand": 9.0}
## Classes of the tunnels that join the rooms (the first three use each once).
const WALK_CLASSES: Array[StringName] = [&"narrow", &"wide", &"grand"]
## A room's or tunnel's floor lies this far (× radius) below its middle.
const FLOOR_CUT := 0.6
## How much a wall wanders in and out (× radius), from CaveLevelShape.wobble.
const WOBBLE := 0.12

## Heights (m): room floors stay in [FLOOR_MIN, FLOOR_MAX], a pit's floor
## down to PIT_FLOOR_MIN; the flat surface is CaveLevelShape.SURFACE.
const FLOOR_MIN := 20.0
const PIT_FLOOR_MIN := 6.0
const FLOOR_MAX := 46.0
const HUB_FLOOR := 32.0
const HUB_RADII := Vector3(28.0, 11.0, 28.0)
## How far a pit's floor lies under its cavern's floor (m).
const PIT_DROP := 20.0
## Rooms joined to the hub (besides the hub, the pit and the dens).
const ROOMS := 8
const DENS := 3
## Clear rock kept between two rooms (m).
const ROOM_GAP := 10.0
## Rooms stay within this of the hub (x, z, m).
const REACH := 170.0
## The steepest a tunnel's floor runs (rise over run; about 24°).
const MAX_SLOPE := 0.45

## Each room: {name, kind (hub, cavern, chamber, pit, den), centre
## (Vector3), radii (Vector3), floor (y)}.
var rooms: Array[Dictionary] = []
## Each tunnel: {name, kind (a TUNNEL_RADIUS key, or shaft), from, to (room
## names; to "surface" for the shaft), a, b (Vector3 ends of its middle
## line), radius, flat (true = flat floor)}.
var tunnels: Array[Dictionary] = []
var level: int

var _rng := RandomNumberGenerator.new()


func _init(p_level: int = 1) -> void:
	level = p_level
	_rng.seed = hash("cave_level_%d" % level)
	_make()


## The room or tunnel called `item_name`, or {}.
func find(item_name: String) -> Dictionary:
	for r: Dictionary in rooms + tunnels:
		if r["name"] == item_name:
			return r
	return {}


## Rooms joined to `room_name` by a tunnel, by name.
func neighbours(room_name: String) -> PackedStringArray:
	var out := PackedStringArray()
	for t: Dictionary in tunnels:
		if t["from"] == room_name:
			out.append(t["to"])
		elif t["to"] == room_name:
			out.append(t["from"])
	return out


## The tunnels of a width class.
func tunnels_of(kind: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t: Dictionary in tunnels:
		if t["kind"] == kind:
			out.append(t)
	return out


## Bounds (min, max corners) of everything, for quick tests.
func bounds() -> AABB:
	var box := AABB(rooms[0]["centre"], Vector3.ZERO)
	for r: Dictionary in rooms:
		box = box.merge(AABB(r["centre"] - r["radii"], r["radii"] * 2.0))
	for t: Dictionary in tunnels:
		var lo: Vector3 = (t["a"] as Vector3).min(t["b"]) - Vector3.ONE * float(t["radius"])
		var hi: Vector3 = (t["a"] as Vector3).max(t["b"]) + Vector3.ONE * float(t["radius"])
		box = box.merge(AABB(lo, hi - lo))
	return box


func _make() -> void:
	_add_room("hub", &"hub", Vector3(0.0, HUB_FLOOR + HUB_RADII.y * FLOOR_CUT, 0.0), HUB_RADII)
	# Rooms joined to the hub and to each other as a tree.
	var classes := WALK_CLASSES.duplicate()
	_shuffle(classes)
	var made := 0
	var tries := 0
	while made < ROOMS and tries < 400:
		tries += 1
		var parent: Dictionary = rooms[_rng.randi_range(0, rooms.size() - 1)]
		var cavern := _rng.randf() < 0.4
		var radii := Vector3(_rng.randf_range(15.0, 22.0), _rng.randf_range(8.0, 10.5), _rng.randf_range(15.0, 22.0)) \
				if cavern else Vector3(_rng.randf_range(7.0, 11.0), _rng.randf_range(4.5, 6.5), _rng.randf_range(7.0, 11.0))
		var kind: StringName = classes[made] if made < classes.size() else WALK_CLASSES[_rng.randi_range(0, 2)]
		var spot := _spot_near(parent, radii, _rng.randf_range(25.0, 55.0))
		if spot == Vector3.INF:
			continue
		var r := _add_room("room_%d" % (made + 1), &"cavern" if cavern else &"chamber", spot, radii)
		_join(parent, r, kind)
		made += 1
	# Two loops: a crawl shortcut and a narrow one, between rooms not yet joined.
	for kind: StringName in [&"crawl", &"narrow"]:
		var best := []
		var best_d := INF
		for i in rooms.size():
			for j in range(i + 1, rooms.size()):
				var a: Dictionary = rooms[i]
				var b: Dictionary = rooms[j]
				if neighbours(a["name"]).has(b["name"]):
					continue
				var d := _gap(a, b)
				if d < best_d and d > 8.0 and _slope_ok(a, b, TUNNEL_RADIUS[kind]):
					best_d = d
					best = [a, b]
		if not best.is_empty():
			_join(best[0], best[1], kind)
	# A pit under a cavern (not the hub, where players spawn), reached by a
	# shaft down through its floor.
	var hosts := rooms.filter(func(r: Dictionary) -> bool: return r["kind"] == &"cavern")
	hosts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["floor"]) > float(b["floor"]))
	var pit_radii := Vector3(13.0, 6.0, 13.0)
	for over: Dictionary in hosts:
		var oc: Vector3 = over["centre"]
		var pit_floor := maxf(float(over["floor"]) - PIT_DROP, PIT_FLOOR_MIN)
		var pit_at := Vector3(oc.x, pit_floor + pit_radii.y * FLOOR_CUT, oc.z)
		if float(over["floor"]) - (pit_at.y + pit_radii.y) < 6.0 or not _fits(pit_at, pit_radii, over):
			continue
		var pit := _add_room("pit", &"pit", pit_at, pit_radii)
		pit["under"] = over["name"]
		_add_tunnel("drop", &"shaft", over["name"], "pit",
				Vector3(oc.x, float(over["floor"]) + 2.0, oc.z), pit_at, 5.0, false)
		break
	# Dens: small dead ends off rooms, through crawl tunnels.
	var dens := 0
	tries = 0
	while dens < DENS and tries < 200:
		tries += 1
		var parent: Dictionary = rooms[_rng.randi_range(0, rooms.size() - 1)]
		if parent["kind"] == &"den" or parent["kind"] == &"pit":
			continue
		var radii := Vector3(_rng.randf_range(3.0, 4.0), _rng.randf_range(1.8, 2.2), _rng.randf_range(3.0, 4.0))
		var spot := _spot_near(parent, radii, _rng.randf_range(10.0, 20.0))
		if spot == Vector3.INF:
			continue
		dens += 1
		var r := _add_room("den_%d" % dens, &"den", spot, radii)
		_join(parent, r, &"crawl")
	# The way out: a shaft from the hub's roof up through the surface.
	var hub: Dictionary = rooms[0]
	var top := Vector3((hub["centre"] as Vector3).x + 10.0, (hub["centre"] as Vector3).y, (hub["centre"] as Vector3).z + 10.0)
	_add_tunnel("shaft", &"shaft", "hub", "surface", top, Vector3(top.x, CaveLevelShape.SURFACE + 6.0, top.z), 5.0, false)


## A free spot for a room of `radii` beside `parent`, `gap` m of rock
## between their walls, its floor no steeper away than MAX_SLOPE allows;
## Vector3.INF if none was found in a few tries.
func _spot_near(parent: Dictionary, radii: Vector3, gap: float) -> Vector3:
	var pc: Vector3 = parent["centre"]
	var pr: Vector3 = parent["radii"]
	for i in 12:
		var angle := _rng.randf() * TAU
		var dir := Vector2(cos(angle), sin(angle))
		var run := maxf(pr.x, pr.z) + maxf(radii.x, radii.z) + gap
		var at := Vector2(pc.x, pc.z) + dir * run
		if at.length() > REACH:
			continue
		var rise := clampf(_rng.randf_range(-1.0, 1.0) * gap * MAX_SLOPE, -14.0, 14.0)
		var floor_y := clampf(float(parent["floor"]) + rise, FLOOR_MIN, FLOOR_MAX)
		var spot := Vector3(at.x, floor_y + radii.y * FLOOR_CUT, at.y)
		if _fits(spot, radii, {}):
			return spot
	return Vector3.INF


## Whether a room at `centre` of `radii` keeps ROOM_GAP from every room but
## `skip`, and from every tunnel.
func _fits(centre: Vector3, radii: Vector3, skip: Dictionary) -> bool:
	var reach := maxf(radii.x, radii.z)
	for r: Dictionary in rooms:
		if not skip.is_empty() and r["name"] == skip["name"]:
			continue
		var rc: Vector3 = r["centre"]
		var rr: Vector3 = r["radii"]
		var d := Vector2(centre.x - rc.x, centre.z - rc.z).length()
		var dy := absf(centre.y - rc.y)
		if d < reach + maxf(rr.x, rr.z) + ROOM_GAP and dy < radii.y + rr.y + ROOM_GAP:
			return false
	for t: Dictionary in tunnels:
		# Outside the room grown by the tunnel's radius and some rock.
		var q := Geometry3D.get_closest_point_to_segment(centre, t["a"], t["b"])
		if ((q - centre) / (radii + Vector3.ONE * (float(t["radius"]) + 4.0))).length() < 1.0:
			return false
	return true


## Horizontal rock between two rooms' walls (m).
func _gap(a: Dictionary, b: Dictionary) -> float:
	var ac: Vector3 = a["centre"]
	var bc: Vector3 = b["centre"]
	var ar: Vector3 = a["radii"]
	var br: Vector3 = b["radii"]
	return Vector2(ac.x - bc.x, ac.z - bc.z).length() - maxf(ar.x, ar.z) * 0.8 - maxf(br.x, br.z) * 0.8


func _slope_ok(a: Dictionary, b: Dictionary, _radius: float) -> bool:
	return absf(float(a["floor"]) - float(b["floor"])) <= maxf(_gap(a, b), 1.0) * MAX_SLOPE


func _add_room(room_name: String, kind: StringName, centre: Vector3, radii: Vector3) -> Dictionary:
	var r := {"name": room_name, "kind": kind, "centre": centre, "radii": radii,
			"floor": centre.y - radii.y * FLOOR_CUT}
	rooms.append(r)
	return r


## A tunnel of `kind` between two rooms, from the rim of one's floor to the
## rim of the other's, its ends raised so its flat floor meets each floor
## (a tunnel from the middle would cut a sloping trench across the room).
func _join(a: Dictionary, b: Dictionary, kind: StringName) -> void:
	var radius: float = TUNNEL_RADIUS[kind]
	var lift := radius * FLOOR_CUT
	var n := tunnels.filter(func(t: Dictionary) -> bool: return t["kind"] == kind).size() + 1
	var ea := rim(a, b["centre"])
	var eb := rim(b, a["centre"])
	_add_tunnel("%s_%d" % [kind, n], kind, a["name"], b["name"],
			Vector3(ea.x, float(a["floor"]) + lift, ea.y), Vector3(eb.x, float(b["floor"]) + lift, eb.y), radius, true)


## Where a room's floor meets its wall toward `toward` (x, z), pulled in
## 1 m: the floor is the ellipsoid cut FLOOR_CUT below its middle.
static func rim(room: Dictionary, toward: Vector3) -> Vector2:
	var c: Vector3 = room["centre"]
	var radii: Vector3 = room["radii"]
	var dir := Vector2(toward.x - c.x, toward.z - c.z).normalized()
	var reach := 1.0 / Vector2(dir.x / radii.x, dir.y / radii.z).length()
	reach = reach * sqrt(1.0 - FLOOR_CUT * FLOOR_CUT) * (1.0 - WOBBLE) - 1.0
	return Vector2(c.x, c.z) + dir * maxf(reach, 0.0)


func _add_tunnel(tunnel_name: String, kind: StringName, from: String, to: String, a: Vector3, b: Vector3, radius: float, flat: bool) -> void:
	tunnels.append({"name": tunnel_name, "kind": kind, "from": from, "to": to, "a": a, "b": b,
			"radius": radius, "flat": flat})


func _shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var t: Variant = list[i]
		list[i] = list[j]
		list[j] = t
