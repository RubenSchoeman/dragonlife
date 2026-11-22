class_name FarmCommands
extends RefCounted
## Debug console commands for farms: list them, go to one, describe one.
## `get_subject` returns whatever the player controls (dragon, human or free
## camera); `teleport` moves it. See docs/design/farms.md.

## How far `farms` and `farm info` look by default (m).
const LOOK := 6000.0
## Where `tpfarm` puts you.
const PLACES: Array[StringName] = [&"yard", &"barn", &"house", &"field", &"gate", &"above"]
const FIELD_USAGE := "field <plot> <stage> [crop] [id] | field grow <hours> [id]"
const STORE_USAGE := "store [id] | store add|take <good> <units> [id]"
const FARM_USAGE := "farm info|animals|produce|walls [id] | farm take <pen> [n] [id] | farm fence break <pen> [id] | farm hit <segment|kind> <damage> [id] | farm break <segment|kind> [id] | farm alarm|sally [id] | farm cart [id] | farm rent [id] | farm regrow <days> [id]"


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
			"info", "animals", "produce", "walls":
				var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
				if site == null:
					return "No such farm within %.0f m" % LOOK
				if a[0] == "walls":
					return walls(session, site)
				if a[0] == "animals":
					return animals(session, site)
				if a[0] == "produce":
					return produce(session, site)
				var coin := coin_line(session, site)
				return info(world, site, _here(get_subject)) + ("\n  " + coin if coin != "" else "")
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
			"alarm", "sally":
				var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
				if site == null:
					return "No such farm within %.0f m" % LOOK
				if session == null or not session.is_server() or session.fauna.sallies == null:
					return "Only the server has sallies"
				var sallies := session.fauna.sallies
				if a[0] == "alarm":
					var id := sallies.alarm(site.id, session.server_seconds())
					if id == 0:
						return "%s raised the alarm; no sally went (%s)" % [site.id, sallies.describe(site.id)]
				return sallies.describe(site.id)
			"regrow":
				if a.size() < 2 or not a[1].is_valid_float():
					return "usage: farm regrow <days> [id]"
				var site := _pick(world, get_subject, a[2] if a.size() >= 3 else "nearest")
				if site == null:
					return "No such farm within %.0f m" % LOOK
				return regrow(session, world, site, a[1].to_float())
			"cart", "rent":
				var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
				if site == null:
					return "No such farm within %.0f m" % LOOK
				return cart(session, site) if a[0] == "cart" else pay_rent(session, site)
			"hit", "break":
				var need := 3 if a[0] == "hit" else 2
				if a.size() < need or (a[0] == "hit" and not a[2].is_valid_float()):
					return "usage: farm hit <segment|kind> <damage> [id] | farm break <segment|kind> [id]"
				var site := _pick(world, get_subject, a[need] if a.size() > need else "nearest")
				if site == null:
					return "No such farm within %.0f m" % LOOK
				return hit(session, site, a[1], a[2].to_float() if a[0] == "hit" else INF)
		return "usage: " + FARM_USAGE,
		FARM_USAGE + ": style, castle, buildings, pens, plots and state; its pens' animals; its buildings' damage; break a pen's gate open, hurt or break a building; raise the alarm (its castle sallies down the road), the sally out to it; send a load to the castle's store now (a live farmer carries it, else it is shipped at once; the castle pays for it); pay a day's rent to the castle now; let <days> of regrowth pass for the farm's castle and all its farms (soldiers, recruits from the farms, farmers, pen heads) (server; default: the nearest farm)")


	DebugConsole.register("fields", func(a: PackedStringArray) -> String:
		var site := _pick(world, get_subject, a[0] if a.size() >= 1 else "nearest")
		if site == null:
			return "No such farm within %.0f m" % LOOK
		return fields(session, site),
		"fields [id]: a farm's plots: crop, stage, hours left, water, job, who has it (default: the nearest farm)")

	DebugConsole.register("field", func(a: PackedStringArray) -> String:
		if a.size() >= 2 and a[0] == "grow" and a[1].is_valid_float():
			var site := _pick(world, get_subject, a[2] if a.size() >= 3 else "nearest")
			if site == null:
				return "No such farm within %.0f m" % LOOK
			return grow(session, site, a[1].to_float())
		if a.size() < 2 or not a[0].is_valid_int() or FieldRules.stage_of(a[1]) < 0:
			return "usage: " + FIELD_USAGE
		var crop := &""
		var which := "nearest"
		for extra in a.slice(2):
			if CropDef.by_id(StringName(extra)) != null:
				crop = StringName(extra)
			else:
				which = extra
		var site := _pick(world, get_subject, which)
		if site == null:
			return "No such farm within %.0f m" % LOOK
		return set_field(session, site, a[0].to_int(), FieldRules.stage_of(a[1]), crop),
		FIELD_USAGE + ": set a plot (server), or work a farm's fields that many in-game hours further")

	DebugConsole.register("farmers", func(a: PackedStringArray) -> String:
		var site := _pick(world, get_subject, a[0] if a.size() >= 1 else "nearest")
		if site == null:
			return "No such farm within %.0f m" % LOOK
		return farmers(session, site),
		"farmers [id]: a farm's farmers: how many, who is out and on what job")

	var store_cmd := func(a: PackedStringArray) -> String:
		if a.size() >= 1 and a[0] in ["add", "take"]:
			if a.size() < 3 or not a[2].is_valid_float():
				return "usage: " + STORE_USAGE
			var site := _pick(world, get_subject, a[3] if a.size() >= 4 else "nearest")
			if site == null:
				return "No such farm within %.0f m" % LOOK
			return store_change(session, site, StringName(a[1]), a[2].to_float() * (1.0 if a[0] == "add" else -1.0))
		var site := _pick(world, get_subject, a[0] if a.size() >= 1 else "nearest")
		if site == null:
			return "No such farm within %.0f m" % LOOK
		return store(session, site)
	DebugConsole.register("store", store_cmd,
		STORE_USAGE + ": what a farm's store holds; put goods in or take them out (server; default: the nearest farm)")
	DebugConsole.register("barn", store_cmd, "barn: another name for store (" + STORE_USAGE + ")")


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
	var fb := _buildings(session)
	if fb == null or not session.is_server():
		return "Only the server keeps the farms"
	var l := site.layout()
	if index < 0 or index >= l.pens.size():
		return "%s has pens 0..%d" % [site.id, l.pens.size() - 1]
	var pen := l.pens[index]
	for seg in pen.segments:
		if l.segments[seg].kind == &"pen_gate":
			fb.break_now(site, l.segments[seg])
	return "Broke the gate of %s's %s pen: its animals run off wild" % [site.id, pen.kind]


## Hurts a farm's segment (by index, or the first standing one of a kind:
## house, barn, well, fence, pen_fence, pen_gate) by `damage` (INF: breaks
## it). Server.
static func hit(session: Session, site: FarmSite, which: String, damage: float) -> String:
	var fb := _buildings(session)
	if fb == null or not session.is_server():
		return "Only the server keeps the farms"
	var l := site.layout()
	var seg: CastleSegment = null
	if which.is_valid_int():
		var i := which.to_int()
		if i < 0 or i >= l.segments.size():
			return "%s has segments 0..%d" % [site.id, l.segments.size() - 1]
		seg = l.segments[i]
	else:
		for s in l.segments:
			if String(s.kind) == which and not site.broken.has(s.index):
				seg = s
				break
		if seg == null:
			return "%s has no standing %s (house, barn, well, fence, pen_fence, pen_gate)" % [site.id, which]
	if damage == INF:
		fb.break_now(site, seg)
	else:
		fb.hit(site, seg, damage)
	return "%s %d of %s: %s" % [seg.kind, seg.index, site.id, _seg_state(fb.walls_of(site), seg)]


## A farm's damaged and broken segments.
static func walls(session: Session, site: FarmSite) -> String:
	var fb := _buildings(session)
	if fb == null:
		return "No word of this farm"
	var w: CastleWalls = fb.walls.get(site.id)
	if w == null or w.damage.is_empty():
		return "%s: every building whole (%d segments)" % [site.id, site.layout().segments.size()]
	var lines := PackedStringArray(["%s: %d broken" % [site.id, site.broken.size()]])
	var keys := w.damage.keys()
	keys.sort()
	for i: int in keys:
		var seg := site.layout().segments[i]
		lines.append("  %d %s: %s" % [i, seg.kind, _seg_state(w, seg)])
	return "\n".join(lines)


static func _seg_state(w: CastleWalls, seg: CastleSegment) -> String:
	if w.is_broken(seg):
		return "broken"
	return "%.0f of %.0f health" % [w.health_of(seg), seg.health]


static func _buildings(session: Session) -> FarmBuildingService:
	return session.farm_buildings if session != null else null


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



## The plots of a farm (Phase 26): crop, stage, hours to the next stage,
## water, the job it waits for and the farmer on it.
static func fields(session: Session, site: FarmSite) -> String:
	var w := _work(session, site)
	if w == null:
		return "No fields here"
	var now := ProduceRules.hours_of(session.world.clock)
	var lines := PackedStringArray(["%s (%s) at hour %.1f: %s" % [site.id, site.def.id, now, w.describe()]])
	for i in w.plots.size():
		var p := w.plots[i]
		var crop := CropDef.by_id(p.crop)
		var left := ""
		if crop != null and p.stage >= FieldRules.SOWN and p.stage <= FieldRules.GROWING:
			if crop.needs_water(p.stage) and not p.watered:
				left = ", waits for water"
			else:
				left = ", %.1f h to the next stage" % maxf(p.at + crop.hours_of(p.stage) - now, 0.0)
		elif crop != null and p.stage == FieldRules.RIPE:
			left = ", spoils in %.1f h" % maxf(p.at + crop.spoil_hours - now, 0.0)
		var job := FieldRules.job_of(p)
		var who := ""
		if w.claims.has("plot%d" % i):
			who = " (farmer %d)" % int(w.claims["plot%d" % i])
		var food := FieldRules.portions(p)
		lines.append("  plot %d: %s %s%s%s%s%s" % [i, FieldRules.STAGE_NAMES[p.stage], p.crop if p.crop != &"" else "-", left,
				", food %.1f" % food if food > 0.0 else "", ", wants %s" % job if job != FieldRules.NONE else "", who])
	return "\n".join(lines)


## Sets plot `index` of a farm (server).
static func set_field(session: Session, site: FarmSite, index: int, stage: int, crop: StringName) -> String:
	var fw := _farm_work(session)
	if fw == null:
		return "Only the server keeps the fields"
	var w := fw.work_of(site)
	if index < 0 or index >= w.plots.size():
		return "%s has plots 0..%d" % [site.id, w.plots.size() - 1]
	w.set_plot(index, stage, crop, ProduceRules.hours_of(session.world.clock))
	return "Plot %d of %s: %s" % [index, site.id, w.plots[index].describe()]


## Works a farm's fields `hours` further (server): every plot's times moved
## back, then worked out to now (its live farmers stop doing the jobs).
static func grow(session: Session, site: FarmSite, hours: float) -> String:
	var fw := _farm_work(session)
	if fw == null:
		return "Only the server keeps the fields"
	var w := fw.work_of(site)
	var before := w.describe()
	for p in w.plots:
		p.at -= hours
	w.live_at -= hours
	w.touched = true
	w.advance(ProduceRules.hours_of(session.world.clock), fw.is_live(site.id))
	return "%s, %.1f h on: %s (was %s)" % [site.id, hours, w.describe(), before]


## A farm's farmers: how many, and those out with their jobs.
static func farmers(session: Session, site: FarmSite) -> String:
	var w := _work(session, site)
	if w == null:
		return "No word of this farm"
	var lines := PackedStringArray(["%s: farmers %d/%d" % [site.id, w.farmers_left, w.farmers_full]])
	var fw := _farm_work(session)
	if fw == null:
		return lines[0]
	var live := fw.live_of(site.id)
	if live.is_empty():
		lines.append("  none out (%s)" % ("hiding" if w.hide_until > ProduceRules.hours_of(session.world.clock) else ("night" if FarmerBrain.is_night(ProduceRules.hours_of(session.world.clock)) else "nobody near")))
	for cid: int in live:
		var c := session.fauna.sim.get_creature(cid)
		if c == null:
			continue
		lines.append("  %d: %s, %s%s%s" % [cid, c.state_name(), c.job if c.job != &"" else "nothing to do",
				" %d" % c.job_index if c.job_index >= 0 else "", " carrying %s" % str(c.carry) if not c.carry.is_empty() else ""])
	return "\n".join(lines)


## What a farm's store holds: each good's units and food, total of
## capacity.
static func store(session: Session, site: FarmSite) -> String:
	var w := _work(session, site)
	if w == null:
		return "No word of this farm"
	var st := w.store
	var lines := PackedStringArray(["%s's store: %s units of %d, food %.0f, %d coin" % [site.id, FarmStore._n(st.total()), st.capacity, st.food_value(), st.coin]])
	var keys := st.goods.keys()
	keys.sort()
	for g: StringName in keys:
		var def := GoodDef.by_id(g)
		var food := def.value() * st.units(g) if def != null else 0.0
		lines.append("  %s %s%s" % [g, FarmStore._n(st.units(g)), " (food %.0f)" % food if food > 0.0 else " (not food)"])
	return "\n".join(lines)


## Puts `units` of `good` in a farm's store (taken out when negative;
## server).
static func store_change(session: Session, site: FarmSite, good: StringName, units: float) -> String:
	var fw := _farm_work(session)
	if fw == null:
		return "Only the server keeps the store"
	if not GoodDef.exists(good):
		return "No good '%s' (%s)" % [good, ", ".join(ContentRegistry.ids("goods"))]
	var w := fw.work_of(site)
	var moved := w.store_add(good, units) if units >= 0.0 else -w.store_take(good, -units)
	return "%s %s %s: %s" % ["Put in" if units >= 0.0 else "Took out", FarmStore._n(absf(moved)), good, w.store.describe()]


## `farm cart`: a load to the castle's store now: a live farmer takes it
## (its next free one), or with no farmer out it is shipped at once.
static func cart(session: Session, site: FarmSite) -> String:
	var fw := _farm_work(session)
	if fw == null:
		return "Only the server sends loads"
	var w := fw.work_of(site)
	if not w.ship.is_valid():
		return "%s has no castle store to send to" % site.id
	if not CarryRules.enough(w.store):
		return "%s's store holds too little for a load (%s; %.0f units at least)" % [site.id, w.store.describe(), CarryRules.MIN_UNITS]
	if fw.is_live(site.id):
		w.cart_wanted = true
		return "A farmer of %s will carry a load to %s (`castle store %s`)" % [site.id, site.castle_id, site.castle_id]
	var got := w.send_load(w.carried)
	return "Shipped %s from %s to %s (`castle store %s`)" % [str(got), site.id, site.castle_id, site.castle_id]


## The purse line of `farm info` (server; empty on clients).
static func coin_line(session: Session, site: FarmSite) -> String:
	var fw := _farm_work(session)
	return fw.work_of(site).describe_coin() if fw != null else ""


## `farm rent`: the farm pays a day's rent to its castle now (server).
static func pay_rent(session: Session, site: FarmSite) -> String:
	var fw := _farm_work(session)
	if fw == null:
		return "Only the server pays rent"
	var w := fw.work_of(site)
	if not w.pay_rent.is_valid():
		return "%s has no castle to pay rent to" % site.id
	var n := w.pay_day_rent(float(session.fauna.sim.hours.call()))
	var why := "" if n > 0 else (" (no farmer left)" if w.farmers_left <= 0 else " (an empty purse)")
	return "%s paid %d rent to %s%s; %s (`castle store %s`)" % [site.id, n, site.castle_id, why, w.describe_coin(), site.castle_id]


## `farm regrow <days>` (server): `days` of regrowth pass for the castle of
## `site` and every farm of it (the clock does not move): the castle's
## groups and levy (recruits walk up the roads when a player is near),
## each farm's farmers and pen heads.
static func regrow(session: Session, world: World, site: FarmSite, days: float) -> String:
	var fw := _farm_work(session)
	if fw == null:
		return "Only the server regrows farms"
	days = maxf(days, 0.0)
	var lines := PackedStringArray()
	var castle := world.castle_sites().by_id(site.castle_id)
	var g := session.fauna.garrisons
	if castle != null and g != null:
		var gar := g.garrison_of(castle)
		var walking := g.pending_of(castle.id)
		var added := g.regrow_castle(castle, days)
		var now_walking := g.pending_of(castle.id)
		var sent := 0
		for role: StringName in now_walking:
			sent += int(now_walking[role]) - int(walking.get(role, 0))
		var names := PackedStringArray()
		for r in added:
			names.append(String(r))
		lines.append("%.2f days at %s (%s): %s back, %d recruits walking\n  %s" % [days, castle.id, gar.state_name(),
				", ".join(names) if not names.is_empty() else "nobody", sent, gar.describe()])
	var farms: Array[FarmSite] = world.farm_sites().farms_of(castle) if castle != null else [site]
	var fa := session.fauna.farm_animals
	for f in farms:
		var w := fw.work_of(f)
		var men := w.regrow_farmers(days)
		var heads := {}
		if fa != null:
			var h := fa.herds_of(f)
			heads = h.regrow_heads(days)
		lines.append("  %s: %d farmers back (%d of %d), heads back %s" % [f.id, men, w.farmers_left, w.farmers_full, str(heads)])
	return "\n".join(lines)


## A farm's fields and farmers: the server's own, or a client's from the
## record (or worked out from the seed before one came).
static func _work(session: Session, site: FarmSite) -> FarmWork:
	if session == null:
		return null
	var fw := _farm_work(session)
	if fw != null:
		return fw.work_of(site)
	session.farm_fields(site)
	return session._client_fields.get(site.id)


static func _farm_work(session: Session) -> FarmWorkService:
	if session == null or session.fauna == null:
		return null
	return session.fauna.farm_work
