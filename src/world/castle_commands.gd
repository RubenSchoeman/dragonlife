class_name CastleCommands
extends RefCounted
## Debug console commands for castles: list them, go to one, describe one.
## `get_subject` returns whatever the player controls (dragon or free
## camera); `teleport` moves it. See docs/design/castles.md.

## How far `castles` and `castle info` look by default (m).
const LOOK := 6000.0
## Where `tpcastle` puts you.
const PLACES: Array[StringName] = [&"yard", &"wall", &"tower", &"gate", &"above", &"stable"]


static func register(world: World, get_subject: Callable, teleport: Callable) -> void:
	DebugConsole.register("castles", func(a: PackedStringArray) -> String:
		var radius := a[0].to_float() if a.size() >= 1 and a[0].is_valid_float() else LOOK
		var from := _here(get_subject)
		var list := world.castle_sites().near(from, radius)
		if list.is_empty():
			return "No castle within %.0f m" % radius
		var lines := PackedStringArray(["%d castles within %.0f m:" % [list.size(), radius]])
		for s in list:
			lines.append("  %s" % _line(world, s, from))
		return "\n".join(lines),
		"castles [radius]: the castles near you, nearest first")

	DebugConsole.register("tpcastle", func(a: PackedStringArray) -> String:
		var args := Array(a)
		var place := &"yard"
		if not args.is_empty() and StringName(args[-1]) in PLACES:
			place = StringName(args.pop_back())
		var site := _pick(world, get_subject, args[0] if not args.is_empty() else "nearest")
		if site == null:
			return "usage: tpcastle [id|nearest] [%s] (no such castle within %.0f m)" % ["|".join(PLACES), LOOK]
		world.castle_layer.ensure(site.id)
		var pos := place_of(world, site, place)
		teleport.call(pos)
		return "Moved to %s of %s (%.0f %.0f %.0f)" % [place, site.id, pos.x, pos.y, pos.z],
		"tpcastle [id|nearest] [yard|wall|tower|gate|above|stable]: go to a castle (default: the nearest one's courtyard)")

	DebugConsole.register("castle", func(a: PackedStringArray) -> String:
		if a.is_empty() or a[0] != "info":
			return "usage: castle info [id]"
		var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
		if site == null:
			return "No such castle within %.0f m" % LOOK
		return info(world, site, _here(get_subject)),
		"castle info [id]: style, pieces, spots and state of a castle (default: the nearest)")


## A point to stand at a castle (world frame): `yard` (the courtyard just
## inside the gate), `wall` (a wall piece's top), `tower` (a corner tower's
## top), `gate` (outside the gate, on the ground), `above` (60 m over it),
## `stable` (the courtyard spot farthest from the stable).
static func place_of(world: World, site: CastleSite, place: StringName) -> Vector3:
	var xf := site.transform()
	var l := site.layout()
	match place:
		&"wall":
			return xf * l.wall_walk[0] + Vector3.UP * 2.0
		&"tower":
			return xf * l.of_kind(&"tower")[0].top_middle() + Vector3.UP * 2.0
		&"gate":
			var out := xf * (l.gate + l.gate_out * (site.def.tower_size + 8.0))
			return Vector3(out.x, maxf(world.shape.height_at(out.x, out.z), site.base) + 2.0, out.z)
		&"above":
			return site.centre + Vector3.UP * 60.0
		&"stable":
			if not l.stable_spots.is_empty():
				var far := TameBrain.refuge(site, xf * l.stable_spots[0])
				return far + Vector3.UP * 1.5
	# The courtyard spot nearest the gate.
	var best := Vector3.ZERO
	var best_d := INF
	for p in l.spots:
		var d := p.distance_to(l.gate)
		if d < best_d:
			best_d = d
			best = p
	return xf * best + Vector3.UP * 1.5


static func info(world: World, site: CastleSite, from: Vector3) -> String:
	var l := site.layout()
	var kinds := PackedStringArray()
	for kind: StringName in [&"wall", &"tower", &"gate", &"keep"]:
		kinds.append("%d %s" % [l.of_kind(kind).size(), kind])
	var view := world.castle_layer.view_of(site.id)
	var state := "not in the scene"
	if view != null:
		state = "solid, drawn" if view.is_drawn() else "solid, not drawn"
	return "\n".join(PackedStringArray([
		site.describe(),
		"  %.0f m away, yaw %.0f°, plinth top %.1f m, gate on side %d" % [
				CastleSites.flat(site.centre, from), rad_to_deg(site.yaw), site.base, l.gate_side],
		"  pieces: %s (%d)" % [", ".join(kinds), l.segments.size()],
		"  courtyard spots %d, catapult spots %d, wall-walk spots %d, stable spots %d" % [l.spots.size(), l.catapult_spots.size(), l.wall_walk.size(), l.stable_spots.size()],
		"  garrison %s, catapults %d, stable %d" % [_garrison(site.def), site.def.catapults, site.def.stable],
		"  %s" % state]))


static func _garrison(def: CastleDef) -> String:
	var parts := PackedStringArray()
	for role: Variant in def.garrison:
		parts.append("%d %s" % [int(def.garrison[role]), role])
	return ", ".join(parts) if not parts.is_empty() else "none"


static func _line(world: World, s: CastleSite, from: Vector3) -> String:
	var d := Vector2(s.centre.x - from.x, s.centre.z - from.z)
	var view := world.castle_layer.view_of(s.id)
	return "%s  %s (%s)  %.0f m %s%s" % [s.id, s.def.id, s.biome, d.length(), _compass(d),
			"  [in scene]" if view != null else ""]


## Compass way of a flat offset (-z is north).
static func _compass(d: Vector2) -> String:
	if d.length() < 1.0:
		return "here"
	const NAMES := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var a := fposmod(atan2(d.x, -d.y), TAU)
	return NAMES[int(round(a / (TAU / 8.0))) % 8]


static func _pick(world: World, get_subject: Callable, which: String) -> CastleSite:
	if which == "nearest" or which == "":
		return world.castle_sites().nearest(_here(get_subject), LOOK)
	return world.castle_sites().by_id(StringName(which))


static func _here(get_subject: Callable) -> Vector3:
	return (get_subject.call() as Node3D).global_position
