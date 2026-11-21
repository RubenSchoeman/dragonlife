class_name RoadCommands
extends RefCounted
## Debug console commands for roads: list them, go to one, describe one,
## and (server) send a human walking along one. `get_subject` returns
## whatever the player controls; `teleport` moves it.
## See docs/design/farms.md, "As built — Phase 24".

## How far `roads` looks by default (m), and `tproad` / `road` for the
## nearest road.
const LOOK := 3000.0
const NEAREST := 1500.0
## Where `tproad` puts you along the road (or a share 0..1 of its length).
const PLACES: Array[StringName] = [&"a", &"b", &"middle"]
const ROAD_USAGE := "road info [id] | road walk <role> [run] [id]"
## Metres between samples when `road info` measures slopes and water.
const PROBE := 2.0


static func register(world: World, get_subject: Callable, teleport: Callable, session: Session = null) -> void:
	DebugConsole.register("roads", func(a: PackedStringArray) -> String:
		var radius := a[0].to_float() if a.size() >= 1 and a[0].is_valid_float() else LOOK
		return list(world, _here(get_subject), radius),
		"roads [radius]: the roads near you, nearest first")

	DebugConsole.register("tproad", func(a: PackedStringArray) -> String:
		var args := Array(a)
		var share := 0.5
		if not args.is_empty() and (StringName(args[-1]) in PLACES or String(args[-1]).is_valid_float()):
			share = share_of(String(args.pop_back()))
		var r := _pick(world, get_subject, args[0] if not args.is_empty() else "nearest")
		if r == null:
			return "usage: tproad [id|nearest] [a|b|middle|<0..1>] (no such road within %.0f m)" % NEAREST
		world.road_net().route_of(r)
		if not r.has_way():
			return "Road %s has no way over the land" % r.id
		var pos := place_of(r, share) + Vector3.UP * 2.0
		teleport.call(pos)
		return "Moved to %.0f %% along %s (%.0f %.0f %.0f)" % [share * 100.0, r.id, pos.x, pos.y, pos.z],
		"tproad [id|nearest] [a|b|middle|<0..1>]: go onto a road (default: the middle of the nearest)")

	DebugConsole.register("road", func(a: PackedStringArray) -> String:
		if a.is_empty():
			return "usage: " + ROAD_USAGE
		match a[0]:
			"info":
				var r := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
				if r == null:
					return "No such road within %.0f m" % NEAREST
				return info(world, r, _here(get_subject))
			"walk":
				return walk(world, session, get_subject, Array(a.slice(1)))
		return "usage: " + ROAD_USAGE,
		ROAD_USAGE + ": describe a road; (server) put a human at its end nearer you, walking (or running) it to the other")


## The roads within `radius` of `from`, nearest first.
static func list(world: World, from: Vector3, radius: float) -> String:
	var roads := world.road_net().near(from, radius)
	if roads.is_empty():
		return "No road within %.0f m" % radius
	var lines := PackedStringArray(["%d roads within %.0f m:" % [roads.size(), radius]])
	for r in roads:
		var mid := (r.a_point + r.b_point) * 0.5
		var d := Vector2(mid.x - from.x, mid.z - from.z)
		var way := "not routed"
		if r.routed:
			way = "%.0f m" % r.length() if r.has_way() else "no way"
		lines.append("  %s  %s, %s, %.0f m off (its middle %s)" % [r.id, r.kind, way, RoadNet.distance_to(r, from), CastleCommands.compass(d)])
	return "\n".join(lines)


## 0..1 along a road from a word: `a` 0, `b` 1, `middle` 0.5, or a number.
static func share_of(word: String) -> float:
	match word:
		"a":
			return 0.0
		"b":
			return 1.0
		"middle":
			return 0.5
	return clampf(word.to_float(), 0.0, 1.0)


## The point `share` of the way along a routed road's drawn line, on the ground.
static func place_of(r: RoadEdge, share: float) -> Vector3:
	var line := r.drawn_line()
	if line.size() < 2:
		return r.a_point
	return RoadFollow.point_along(line, 0, 0.0, RoadFollow.left_along(line, 0, 0.0) * clampf(share, 0.0, 1.0))


static func info(world: World, r: RoadEdge, from: Vector3) -> String:
	world.road_net().route_of(r)
	var lines := PackedStringArray([r.describe(),
			"  %.0f m off, %.1f m wide, ends %s and %s" % [RoadNet.distance_to(r, from), r.width(), r.a, r.b]])
	if r.has_way():
		var m := measure(world.shape, r.drawn_line())
		lines.append("  steepest %.0f %% over %.0f m, lowest %.1f m over the sea" % [m.slope * 100.0, PROBE * 2.0, m.lowest])
	var view := world.road_layer.view_of(r.id) if world.road_layer != null else null
	lines.append("  pieces %d of %d built" % [view.built_count(), view.piece_count()] if view != null else "  not in the scene")
	return "\n".join(lines)


## The steepest rise over 2 × PROBE m along a line and its lowest ground
## over the sea: {slope, lowest}.
static func measure(shape: TerrainShape, line: PackedVector3Array) -> Dictionary:
	var total := RoadFollow.left_along(line, 0, 0.0)
	var slope := 0.0
	var lowest := INF
	var prev := Vector3.INF
	var d := 0.0
	while d <= total:
		var p := RoadFollow.point_along(line, 0, 0.0, d)
		var h := shape.height_at(p.x, p.z)
		lowest = minf(lowest, h - TerrainShape.SEA_LEVEL)
		if prev != Vector3.INF:
			slope = maxf(slope, absf(h - prev.y) / (PROBE * 2.0))
		prev = Vector3(p.x, h, p.z)
		d += PROBE * 2.0
	return {"slope": slope, "lowest": lowest}


## `road walk <role> [run] [id]`: a human of `role` at the end of the road
## nearer you, walking it to the other end (server).
static func walk(world: World, session: Session, get_subject: Callable, args: Array) -> String:
	if session == null or not session.is_server() or session.fauna.sim == null:
		return "Only the server sends humans along roads"
	var def := HumanDef.by_id(StringName(args[0])) if not args.is_empty() else null
	if def == null:
		return "usage: road walk <%s> [run] [id]" % "|".join(ContentRegistry.ids("humans"))
	var rest := args.slice(1)
	var run := false
	if not rest.is_empty() and rest[0] == "run":
		run = true
		rest = rest.slice(1)
	var r := _pick(world, get_subject, rest[0] if not rest.is_empty() else "nearest")
	if r == null:
		return "No such road within %.0f m" % NEAREST
	world.road_net().route_of(r)
	if not r.has_way():
		return "Road %s has no way over the land" % r.id
	var here := _here(get_subject)
	var from := r.a if here.distance_to(r.a_foot) <= here.distance_to(r.b_foot) else r.b
	var line := RoadFollow.line_from(r, from)
	var p := line[0]
	var dir := line[1] - line[0]
	var c := session.fauna.spawn(def, 1.0, p, session.fauna.sim.new_group(), atan2(-dir.x, -dir.z))
	RoadFollow.start(c, r, from, run)
	return "A %s (#%d) %s from %s to %s along %s (%.0f m)" % [def.display_name, c.id, "runs" if run else "walks", from, r.b if from == r.a else r.a, r.id, RoadFollow.left_along(line, 0, 0.0)]


static func _pick(world: World, get_subject: Callable, which: String) -> RoadEdge:
	if which == "nearest" or which == "":
		var near := world.road_net().near(_here(get_subject), NEAREST)
		return near[0] if not near.is_empty() else null
	return world.road_net().by_id(StringName(which))


static func _here(get_subject: Callable) -> Vector3:
	return (get_subject.call() as Node3D).global_position
