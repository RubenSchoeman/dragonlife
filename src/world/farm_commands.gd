class_name FarmCommands
extends RefCounted
## Debug console commands for farms: list them, go to one, describe one.
## `get_subject` returns whatever the player controls (dragon, human or free
## camera); `teleport` moves it. See docs/design/farms.md.

## How far `farms` and `farm info` look by default (m).
const LOOK := 6000.0
## Where `tpfarm` puts you.
const PLACES: Array[StringName] = [&"yard", &"barn", &"house", &"field", &"gate", &"above"]
const FARM_USAGE := "farm info [id]"


static func register(world: World, get_subject: Callable, teleport: Callable) -> void:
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
		if a.is_empty() or a[0] != "info":
			return "usage: " + FARM_USAGE
		var site := _pick(world, get_subject, a[1] if a.size() >= 2 else "nearest")
		if site == null:
			return "No such farm within %.0f m" % LOOK
		return info(world, site, _here(get_subject)),
		FARM_USAGE + ": style, castle, buildings, pens, plots and state (default: the nearest farm)")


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


static func _pick(world: World, get_subject: Callable, which: String) -> FarmSite:
	if which == "nearest" or which == "":
		return world.farm_sites().nearest(_here(get_subject), LOOK)
	return world.farm_sites().by_id(StringName(which))


static func _here(get_subject: Callable) -> Vector3:
	return (get_subject.call() as Node3D).global_position
