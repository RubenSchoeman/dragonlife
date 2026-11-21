class_name FarmCommands
extends RefCounted
## Debug console commands for farms: list them, go to one, describe one.
## `get_subject` returns whatever the player controls (dragon, human or free
## camera); `teleport` moves it. See docs/design/farms.md.

## How far `farms` and `farm info` look by default (m).
const LOOK := 6000.0
## Where `tpfarm` puts you.
const PLACES: Array[StringName] = [&"yard", &"barn", &"house", &"field", &"gate", &"above"]
const FARM_USAGE := "farm info|animals|produce [id] | farm take <pen> [n] [id] | farm fence break <pen> [id]"


static func register(world: World, get_subject: Callable, teleport: Callable, session: Session = null) -> void:
	DebugConsole.register("farms", func(a: PackedStringArray) -> String:
		var radius := a[0].to_float() if a.size() >= 1 and a[0].is_valid_float() else LOOK
		return list(world, _here(get_subject), radius),
		"farms [radius]: the farms near you, nearest first")

	DebugConsole.register("tpfarm", func(a: PackedStringArray) -> String:
		var args := Array(a)
		var place := &"yard"
		if not args.is_empty() and StringName(args[-1]) in PLACES:
			place = StringName(args.pop_back())
		var site := _pick(world, get_subject, args[0] if not args.is_empty() else "nearest")
		if site == null:
			return "usage: tpfarm [id|nearest] [%s] (no such farm within %.0f m)" % ["|".join(PLACES), LOOK]
		world.farm_layer.ensure(site.id)
		var pos := place_of(world, site, place)
		teleport.call(pos)
		return "Moved to %s of %s (%.0f %.0f %.0f)" % [place, site.id, pos.x, pos.y, pos.z],
		"tpfarm [id|nearest] [yard|barn|house|field|gate|above]: go to a farm (default: the nearest one's yard)")

	DebugConsole.register("farm", func(a: PackedStringArray) -> String:
		if a.is_empty():
			return "usage: " + FARM_USAGE
		match a[0]:
			"info", "animals", "produce":
				var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
				if site == null:
					return "No such farm within %.0f m" % LOOK
				if a[0] == "animals":
					return animals(session, site)
				if a[0] == "produce":
					return produce(session, site)
				return info(world, site, _here(get_subject))
			"take":
				if a.size() < 2 or not a[1].is_valid_int():
					return "usage: farm take <pen> [n] [id]"
				var n := a[2].to_int() if a.size() >= 3 and a[2].is_valid_int() else 1
				var which := a[3] if a.size() >= 4 else (a[2] if a.size() == 3 and not a[2].is_valid_int() else "nearest")
				var site := _pick(world, get_subject, which)
				if site == null:
					return "No such farm within %.0f m" % LOOK
				return take(session, site, a[1].to_int(), n)
			"fence":
				if a.size() < 3 or a[1] != "break" or not a[2].is_valid_int():
					return "usage: farm fence break <pen> [id]"
				var site := _pick(world, get_subject, a[3] if a.size() >= 4 else "nearest")
				if site == null:
					return "No such farm within %.0f m" % LOOK
				return break_pen(session, site, a[2].to_int())
		return "usage: " + FARM_USAGE,
		FARM_USAGE + ": style, castle, buildings, pens, plots and state; its pens' animals; break a pen's gate open (server; default: the nearest farm)")


## The farms within `radius` of `from`, nearest first.
static func list(world: World, from: Vector3, radius: float) -> String:
	var farms := world.farm_sites().near(from, radius)
	if farms.is_empty():
		return "No farm within %.0f m" % radius
	var lines := PackedStringArray(["%d farms within %.0f m:" % [farms.size(), radius]])
	for f in farms:
		var d := Vector2(f.centre.x - from.x, f.centre.z - from.z)
		lines.append("  %s  %s (%s)  %.0f m %s%s" % [f.id, f.def.id, f.biome, d.length(), CastleCommands.compass(d),
				"  [in scene]" if world.farm_layer.view_of(f.id) != null else ""])
	return "\n".join(lines)


## A point to stand at a farm (world frame): `yard` (the yard spot nearest
## the gate), `barn` / `house` (on its roof's ridge), `field` (the first
## plot), `gate` (the foot of the gate ramp), `above` (40 m over it).
static func place_of(world: World, site: FarmSite, place: StringName) -> Vector3:
	var xf := site.transform()
	var l := site.layout()
	match place:
		&"barn", &"house":
			var seg := l.barn if place == &"barn" else l.house
			if seg != null:
				var roof := FarmMeshes.roof_points(seg)
				return xf * ((roof[4] + roof[5]) * 0.5) + Vector3.UP * 2.0
		&"field":
			var plots := world.farm_sites().plots_of(site)
			if not plots.is_empty():
				return plots[0].centre + Vector3.UP * 2.0
		&"gate":
			var foot := xf * Vector3(0.0, 0.0, -site.footprint * 0.5 - site.ramp_size().x - 3.0)
			return Vector3(foot.x, world.shape.height_at(foot.x, foot.z) + 2.0, foot.z)
		&"above":
			return site.centre + Vector3.UP * 40.0
	var best := Vector3.ZERO
	var best_d := INF
	for p in l.spots:
		var d := p.distance_to(l.gate)
		if d < best_d:
			best_d = d
			best = p
	return xf * best + Vector3.UP * 1.5


static func info(world: World, site: FarmSite, from: Vector3) -> String:
	var l := site.layout()
	var plots := world.farm_sites().plots_of(site)
	var pens := PackedStringArray()
	for pen in l.pens:
		pens.append("%d %s (%.0f × %.0f m)" % [pen.heads, pen.kind, pen.rect.size.x, pen.rect.size.y])
	var crops := PackedStringArray()
	for crop: Variant in site.def.crop_weights:
		crops.append(String(crop))
	var view := world.farm_layer.view_of(site.id)
	var state := "not in the scene"
	if view != null:
		state = "solid, drawn" if view.is_drawn() else "solid, not drawn"
	return "\n".join(PackedStringArray([
		site.describe(),
		"  %.0f m away, yaw %.0f°, terrace top %.1f m (%.1f m on its low side), ramp %.0f m" % [
				CastleSites.flat(site.centre, from), rad_to_deg(site.yaw), site.base, site.base - site.ground_low, site.ramp_size().x],
		"  castle %s, %.0f m from its middle" % [site.castle_id, site.distance],
		"  pieces: %d (house, barn, well, %d fence, %d pen fence, %d pen gate)" % [l.segments.size(),
				l.of_kind(&"fence").size(), l.of_kind(&"pen_fence").size(), l.of_kind(&"pen_gate").size()],
		"  pens: %s" % (", ".join(pens) if not pens.is_empty() else "none"),
		"  plots: %d of %d (%s), farmers %d, yard spots %d" % [plots.size(), site.def.plots, ", ".join(crops), site.def.farmers, l.spots.size()],
		"  %s" % state]))


## A farm's pens: kind, heads left of full, how many are live (server).
static func animals(session: Session, site: FarmSite) -> String:
	var fa := _farm_animals(session)
	var h := fa.herds_of(site) if fa != null else told(session, site)
	if h == null:
		return "No word of this farm from the server"
	var live: Dictionary = fa.live_of(site.id) if fa != null else {}
	var lines := PackedStringArray(["%s (%s): %d animals left, %d live" % [site.id, site.def.id, h.total(), live.size()]])
	var l := site.layout()
	for i in l.pens.size():
		var pen := l.pens[i]
		var n := 0
		for cid: int in live:
			if int(live[cid]) == i:
				n += 1
		lines.append("  pen %d: %s %d/%d, %d live%s" % [i, pen.kind, h.count(pen.kind), int(h.full.get(pen.kind, 0)), n,
				" (broken open)" if FarmAnimalService.is_broken(site, pen) else ""])
	return "\n".join(lines)


## What each pen gives and how much is in stock now (server).
static func produce(session: Session, site: FarmSite) -> String:
	var fa := _farm_animals(session)
	var h := fa.herds_of(site) if fa != null else told(session, site)
	if h == null:
		return "No word of this farm from the server"
	var now := ProduceRules.hours_of(session.world.clock)
	var lines := PackedStringArray(["%s (%s) at hour %.1f:" % [site.id, site.def.id, now]])
	var l := site.layout()
	for i in l.pens.size():
		var kind := l.pens[i].kind
		var def := FaunaDef.find(kind)
		if not ProduceRules.gives(def):
			lines.append("  pen %d: %s give nothing but meat" % [i, kind])
			continue
		lines.append("  pen %d: %s %s %.2f of %.0f (one a head every %.0f h, %s)" % [i, kind, def.produce, h.stock(kind, now),
				ProduceRules.cap(def, h.count(kind)), def.produce_hours, "laid" if def.produce_by == FaunaDef.BY_SELF else "by a farmer"])
	return "\n".join(lines)


## Takes up to `n` units from pen `index` (the farmers' job from Phase 26).
static func take(session: Session, site: FarmSite, index: int, n: int) -> String:
	var fa := _farm_animals(session)
	if fa == null:
		return "Only the server keeps the farms' animals"
	var l := site.layout()
	if index < 0 or index >= l.pens.size():
		return "%s has pens 0..%d" % [site.id, l.pens.size() - 1]
	var kind := l.pens[index].kind
	var def := FaunaDef.find(kind)
	var got := fa.herds_of(site).take(kind, n, ProduceRules.hours_of(session.world.clock))
	return "Took %d %s from the %s pen of %s" % [got, def.produce if def != null and def.produce != &"" else &"nothing", kind, site.id]


## Breaks pen `index`'s gate (server only: not drawn, saved or sent until
## Phase 27): its animals go wild on the next update.
static func break_pen(session: Session, site: FarmSite, index: int) -> String:
	var fa := _farm_animals(session)
	if fa == null:
		return "Only the server keeps the farms' animals"
	var l := site.layout()
	if index < 0 or index >= l.pens.size():
		return "%s has pens 0..%d" % [site.id, l.pens.size() - 1]
	var pen := l.pens[index]
	for seg in pen.segments:
		if l.segments[seg].kind == &"pen_gate":
			site.set_broken(seg)
	fa.check_pens(site)
	return "Broke the gate of %s's %s pen: its animals run off wild" % [site.id, pen.kind]


## A client's view of a farm's herds from the server's record (none: an
## untouched farm, full).
static func told(session: Session, site: FarmSite) -> FarmHerds:
	if session == null or session.entities == null:
		return null
	var h := FarmHerds.of(site)
	var rec: Variant = session.entities.farms.get(site.id)
	if rec is Dictionary:
		h.from_save(rec)
	return h


static func _farm_animals(session: Session) -> FarmAnimalService:
	if session == null or session.fauna == null:
		return null
	return session.fauna.farm_animals


static func _pick(world: World, get_subject: Callable, which: String) -> FarmSite:
	if which == "nearest" or which == "":
		return world.farm_sites().nearest(_here(get_subject), LOOK)
	return world.farm_sites().by_id(StringName(which))


static func _here(get_subject: Callable) -> Vector3:
	return (get_subject.call() as Node3D).global_position
