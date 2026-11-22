class_name CastleCommands
extends RefCounted
## Debug console commands for castles: list them, go to one, describe one.
## `get_subject` returns whatever the player controls (dragon or free
## camera); `teleport` moves it. See docs/design/castles.md.

## How far `castles` and `castle info` look by default (m).
const LOOK := 6000.0
## Where `tpcastle` puts you.
const PLACES: Array[StringName] = [&"yard", &"wall", &"tower", &"gate", &"above", &"stable"]


static func register(world: World, get_subject: Callable, teleport: Callable, session: Session = null) -> void:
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
		return castle_command(world, get_subject, session, a),
		CASTLE_USAGE + "\n  info: style, pieces, spots and state (default: the nearest castle); walls: each segment's health;\n  hit/break: damage or break a segment of the nearest castle; clear: you kill every human of the nearest castle and its farmers (a ruin for good);\n  regrow [days]: let [1] in-game day of regrowth pass at the nearest castle (server);\n  store [id]: what the castle's store holds (its farms' carts fill it; server);\n  levy [id]: held / empty / cleared, its farms' farmers, the recruits on their way and when the next one comes (server);\n  food [id]: its soldiers' food a day, the food in store and how long it lasts, how well fed it is and its regrowth pace (server);\n  hunger <0..1> [id]: set how well fed it is (server)")


const CASTLE_USAGE := "castle info [id] | walls [id] | hit <segment> <amount> | break <segment|all> | clear | regrow [days] | store [empty] [id] | levy [id] | food [id] | hunger <0..1> [id]"


## The `castle` console command.
static func castle_command(world: World, get_subject: Callable, session: Session, a: PackedStringArray) -> String:
	if a.is_empty():
		return "usage: " + CASTLE_USAGE
	if a[0] == "info" or a[0] == "walls":
		var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
		if site == null:
			return "No such castle within %.0f m" % LOOK
		if a[0] == "walls":
			return walls_info(session, site)
		return info(world, site, _here(get_subject))
	if a[0] == "levy":
		var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
		if site == null:
			return "No such castle within %.0f m" % LOOK
		return levy_info(session, site)
	if a[0] == "food" or a[0] == "hunger":
		return food_command(world, get_subject, session, a)
	if a[0] == "store":
		var g := session.fauna.garrisons if session != null and session.fauna != null else null
		if g == null:
			return "server only"
		var which := a[a.size() - 1] if a.size() >= 2 and a[a.size() - 1] != "empty" else "nearest"
		var site := _pick(world, get_subject, which)
		if site == null:
			return "No such castle within %.0f m" % LOOK
		var st := g.store_of(site.id)
		if a.size() >= 2 and a[1] == "empty":
			for good: StringName in st.goods.keys():
				st.take(good, st.units(good))
		return "%s's store: %s" % [site.id, st.describe()]
	if a[0] == "hit" or a[0] == "break" or a[0] == "clear" or a[0] == "regrow":
		if session == null or not session.is_server():
			return "server only"
		var near := _pick(world, get_subject, "nearest")
		if near == null:
			return "No castle within %.0f m" % LOOK
		if a[0] == "clear":
			return clear_command(session, near)
		if a[0] == "regrow":
			return regrow_command(session, near, float(a[1]) if a.size() >= 2 and a[1].is_valid_float() else 1.0)
		return wall_command(session, near, a)
	return "usage: " + CASTLE_USAGE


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


## Each segment's health (`castle walls`).
static func walls_info(session: Session, site: CastleSite) -> String:
	var lines := PackedStringArray(["%s %s: %d segments, %d broken" % [site.def.id, site.id, site.layout().segments.size(), site.broken.size()]])
	var walls: CastleWalls = session.castle_walls.walls.get(site.id) if session != null and session.castle_walls != null else null
	for seg in site.layout().segments:
		var left := walls.health_of(seg) if walls != null else seg.health
		if site.is_broken(seg.index):
			left = 0.0
		lines.append("  %2d %-5s side %2d  %4.0f / %4.0f%s" % [seg.index, seg.kind, seg.side, left, seg.health, "  rubble" if site.is_broken(seg.index) else ""])
	return "\n".join(lines)


## `castle levy [id]` (server): whether it is held, empty or cleared, which
## farms send recruits, who is on the way, the next role and when.
## `castle food [id]` and `castle hunger <0..1> [id]` (server).
static func food_command(world: World, get_subject: Callable, session: Session, a: PackedStringArray) -> String:
	var g := session.fauna.garrisons if session != null and session.fauna != null else null
	if g == null:
		return "server only"
	var args := Array(a.slice(1))
	var level := -1.0
	if a[0] == "hunger":
		if args.is_empty() or not str(args[0]).is_valid_float():
			return "usage: castle hunger <0..1> [id]"
		level = clampf(float(args.pop_front()), 0.0, 1.0)
	var site := _pick(world, get_subject, args[0] if not args.is_empty() else "nearest")
	if site == null:
		return "No such castle within %.0f m" % LOOK
	var food := g.food_of(site.id)
	if level >= 0.0:
		food.set_fed(level)
		return "%s: %s" % [site.id, food.describe()]
	return food_info(g, site, ProduceRules.hours_of(world.clock))


## What `castle food` shows.
static func food_info(g: GarrisonService, site: CastleSite, now: float) -> String:
	var gar := g.garrison_of(site)
	var food := g.food_of(site.id)
	var st := g.store_of(site.id)
	var need := CastleFood.need_per_day(gar)
	var held := st.food_value()
	var lasts := "nobody eats" if need <= 0.0 else "%.1f days" % (held / need)
	var meal := "not yet" if food.ate_at == -INF else "%.1f h ago" % (now - food.ate_at)
	return "\n".join(PackedStringArray([
		"%s %s: %s, %d humans eat %.0f food a day" % [site.def.id, site.id, gar.state_name(), gar.humans_left(), need],
		"  food in store %.0f (lasts %s), wants %.0f; %s" % [held, lasts, g.food_want(site.id), st.describe()],
		"  %s; last meal %s" % [food.describe(), meal]]))


static func levy_info(session: Session, site: CastleSite) -> String:
	var g := session.fauna.garrisons if session != null and session.fauna != null else null
	if g == null:
		return "server only"
	var gar := g.garrison_of(site)
	var farms := g.farmers_of(site.id)
	var from := g.levy_farms(site.id)
	var parts := PackedStringArray()
	var ids := farms.keys()
	ids.sort()
	for fid: StringName in ids:
		parts.append("%s %d%s" % [fid, int(farms[fid]), "" if fid in from else " (too few)"])
	var pending := g.pending_of(site.id)
	var next := gar.next_levy(pending)
	var when := "nothing is short"
	if gar.cleared:
		when = "a ruin for good"
	elif next != &"" and from.is_empty():
		when = "no farm has %d farmers to spare" % FarmWork.KEEP
	elif next != &"":
		when = "next a %s in %.2f days (%.0f %% of the way)" % [next, (1.0 - gar.levy) / float(from.size()), gar.levy * 100.0]
	return "\n".join(PackedStringArray([
		"%s %s: %s, %d humans" % [site.def.id, site.id, gar.state_name(), gar.humans_left()],
		"  farms (farmers): %s" % (", ".join(parts) if not parts.is_empty() else "none"),
		"  recruits walking: %s" % (str(pending) if not pending.is_empty() else "none"),
		"  %s" % when,
		"  %s" % gar.describe()]))


## `castle clear` (server): the local player's dragon kills every live
## human of `site` and its farms' farmers (XP for each and for clearing it);
## those not spawned are struck off the counts first. Its garrison must be live (within
## GarrisonService.ENTER).
static func clear_command(session: Session, site: CastleSite) -> String:
	var g := session.fauna.garrisons if session.fauna != null else null
	if g == null or session.local_dragon == null:
		return "server with a dragon only"
	var live := g.live_of(site.id)
	var men: Array[int] = []
	for cid: int in live:
		var c := session.fauna.sim.get_creature(cid)
		if c != null and c.def is HumanDef:
			men.append(cid)
	if men.is_empty():
		return "No live humans at %s (come within %.0f m; `garrison`)" % [site.id, GarrisonService.ENTER]
	# Its farms' farmers go first (live ones killed, the rest struck off):
	# with farmers left it would only be empty (Phase 28).
	var fw := session.fauna.farm_work
	if fw != null:
		for fid: StringName in fw.farmers_of(site):
			for cid: int in fw.live_of(fid).keys():
				session.fauna.damage(cid, 1.0e6, -session.local_dragon.net_id)
		fw.empty_farms_of(site)
	var dropped := g.drop_unspawned(site)
	for cid in men:
		session.fauna.damage(cid, 1.0e6, -session.local_dragon.net_id)
	return "Killed %d humans of %s (%d more not spawned struck off): %s" % [men.size(), site.id, dropped,
			g.garrison_of(site).state_name()]


## `castle regrow [days]` (server): `days` of regrowth pass at `site` only
## (the clock does not move).
static func regrow_command(session: Session, site: CastleSite, days: float) -> String:
	var g := session.fauna.garrisons if session.fauna != null else null
	if g == null:
		return "server only"
	var gar := g.garrison_of(site)
	if gar.is_cleared():
		return "%s is cleared: a ruin for good, nobody comes back" % site.id
	var ratio := g.food_of(site.id).regrow_ratio()
	var added := gar.grow(maxf(days, 0.0) * ratio)
	g.update_losses()
	var names := PackedStringArray()
	for r in added:
		names.append(String(r))
	var hungry := " (hungry: × %.2f)" % ratio if ratio < 1.0 else ""
	return "%.2f days%s at %s: %s back%s\n  %s" % [days, hungry, site.id, ", ".join(names) if not names.is_empty() else "nobody",
			"; regrowing %d a day (%.0f %% to the next)" % [gar.groups(), gar.regrow * 100.0] if gar.regrowing() else "; full",
			gar.describe()]


## `castle hit <segment> <amount>` and `castle break <segment|all>` (server).
static func wall_command(session: Session, site: CastleSite, a: PackedStringArray) -> String:
	var segs := site.layout().segments
	var walls := session.castle_walls
	if a[0] == "break" and a.size() >= 2 and a[1] == "all":
		for seg in segs:
			walls.break_now(site, seg)
		return "Broke all %d segments of %s" % [segs.size(), site.id]
	if a.size() < 2 or not a[1].is_valid_int() or a[1].to_int() < 0 or a[1].to_int() >= segs.size():
		return "usage: castle hit <segment 0..%d> <amount> | break <segment|all>" % (segs.size() - 1)
	var seg := segs[a[1].to_int()]
	if a[0] == "break":
		walls.break_now(site, seg)
		return "Broke %s %d of %s (%d fell)" % [seg.kind, seg.index, site.id, int(walls.stats["fell"])]
	var amount := a[2].to_float() if a.size() >= 3 and a[2].is_valid_float() else 100.0
	var broke := walls.hit(site, seg, amount)
	return "%s %d of %s: %.0f / %.0f%s" % [seg.kind, seg.index, site.id, walls.walls_of(site).health_of(seg), seg.health, ", broken" if broke else ""]


static func _garrison(def: CastleDef) -> String:
	var parts := PackedStringArray()
	for role: Variant in def.garrison:
		parts.append("%d %s" % [int(def.garrison[role]), role])
	return ", ".join(parts) if not parts.is_empty() else "none"


static func _line(world: World, s: CastleSite, from: Vector3) -> String:
	var d := Vector2(s.centre.x - from.x, s.centre.z - from.z)
	var view := world.castle_layer.view_of(s.id)
	return "%s  %s (%s)  %.0f m %s%s" % [s.id, s.def.id, s.biome, d.length(), compass(d),
			"  [in scene]" if view != null else ""]


## Compass way of a flat offset (-z is north).
static func compass(d: Vector2) -> String:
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
