extends Scenario
## Every dragon can nest in its own land's ancient tree (owner request
## 2026-12-30). On the full world: the nearest tree of every kind is scored,
## from its crown, for each species whose land it grows in (the survey works
## from the terrain formula, so no visit is needed); then an ice dragon flies
## to a giant fir's flat crown, lands and builds its nest there with the nest
## key. Full world, not a test level: it needs each kind standing in its real
## biome (volcanic highlands, swamps and coasts with no water near, which
## the test level's zones cannot copy).
## See docs/design/ancient_trees.md, "Nests in every kind's tree".
const TAGS := ["world"]

const DRAGON_TYPE := &"ice"
## Cells searched outward from the start for each kind.
const SEARCH := 24


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var d := dragon()
	var w := world()
	var nesting := main().session.nesting
	check(await wait_for_landing(60.0), "The dragon lands")

	var found := _find(w.ancient_trees(), d.global_position)
	for def: AncientTreeDef in ContentRegistry.all("ancient_trees"):
		check(found.has(def.id), "A %s in reach of the search" % def.id)
	for id: StringName in found:
		var site: AncientTreeSite = found[id]
		var spot := site.to_world(site.shape.floor_point()) + Vector3.UP * 0.5
		var tried := 0
		for species: DragonDef in ContentRegistry.all("dragons"):
			var def := NestDef.of(species.id)
			if not NestRules.wanted_biomes(def, species).has(site.biome):
				continue
			tried += 1
			var lines := NestRules.report(def, species, nesting.survey(def, spot))
			note("%s_%s" % [id, species.id], "\n".join(NestRules.describe(lines)))
			check(NestRules.quality(lines) >= 1.0, "A %s dragon may nest in a %s (%s, %s): %s" % [
					species.id, id, site.id, site.biome, "; ".join(NestRules.describe(lines))])
		check(tried > 0, "Some species lives in a %s's land (%s)" % [id, site.biome])

	# The owner's case: an ice dragon builds in a giant fir's crown.
	var fir: AncientTreeSite = found.get(&"giant_fir")
	if fir == null:
		return
	DebugConsole.execute("tptree %s crown" % fir.id)
	var t0 := game_msec()
	while not w.tree_layer.is_in(fir.id) and game_msec() - t0 < 90000:
		await wait_frames(10)
	await wait_for_area(fir.crown_point(), 4.0, 60.0)
	DebugConsole.execute("tptree %s crown" % fir.id)
	check(await wait_for_landing(30.0), "It lands on the giant fir's crown")
	var crown := fir.crown_point()
	check(absf(d.global_position.y - crown.y) < 2.0, "on the crown floor (%.1f, floor %.1f)" % [d.global_position.y, crown.y])
	var report := DebugConsole.execute("nest check")
	note("fir_report", report)
	check(report.contains("flat") and report.contains("Good enough"), "The fir's crown is flat and good enough (%s)" % report)
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built in the fir's crown (%s)" % "\n".join(nesting.current_message()))
	if nest != null:
		note("nest", nest.describe())
		check(absf(nest.position.y - crown.y) < 1.5, "on the crown floor (%.1f, floor %.1f)" % [nest.position.y, crown.y])


## The nearest site of each kind, searching cells outward.
func _find(sites: AncientTreeSites, from: Vector3) -> Dictionary:
	var want := ContentRegistry.all("ancient_trees").size()
	var out := {}
	var start := AncientTreeSites.cell_of(from.x, from.z)
	for ring in SEARCH:
		for cx in range(-ring, ring + 1):
			for cz in range(-ring, ring + 1):
				if maxi(absi(cx), absi(cz)) != ring:
					continue
				var s := sites.site_of(start + Vector2i(cx, cz))
				if s != null and not out.has(s.def.id):
					out[s.def.id] = s
		if out.size() == want:
			break
	return out
