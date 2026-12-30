extends Scenario
## Spike: can each species nest in the ancient trees of its own biomes? For
## every tree within RANGE cells of the world's middle, scores the crown spot
## (AncientTreeShape.floor_point) for each species whose home biomes hold the
## tree's biome, and counts the failures by the requirement that failed.
## Run: tools/run_scenario.sh spikes/tree_nest_stats [--seed=<n>] [--range=6]

func timeout_seconds() -> float:
	return 600.0


func run() -> void:
	var w := world()
	var trees := w.ancient_trees()
	var nesting: NestService = main().session.nesting
	var range_cells := int(Cmdline.user_args().get("range", "6"))
	var stats := {}
	for cx in range(-range_cells, range_cells + 1):
		for cz in range(-range_cells, range_cells + 1):
			var site := trees.site_of(Vector2i(cx, cz))
			if site == null:
				continue
			var spot := site.to_world(site.shape.floor_point())
			for species: DragonDef in ContentRegistry.all("dragons"):
				if not species.home_biomes.has(site.biome):
					continue
				var def := ContentRegistry.get_def("nests", species.id) as NestDef
				var s: NestSurvey = nesting.survey(def, spot + Vector3.UP * 0.5)
				var key := "%s/%s" % [site.def.id, species.id]
				var st: Dictionary = stats.get(key, {"trees": 0, "ok": 0, "fails": {}})
				st["trees"] += 1
				var ok := true
				var why := PackedStringArray()
				for line: Dictionary in NestRules.report(def, species, s):
					if line["score"] < 0.5:
						ok = false
						st["fails"][line["name"]] = int(st["fails"].get(line["name"], 0)) + 1
						why.append("%s: %s" % [line["name"], line["text"]])
				if ok:
					st["ok"] += 1
				else:
					print("[spike] %s %s %s fails: %s" % [site.id, key, site.foot.round(), "; ".join(why)])
				stats[key] = st
	for key in stats:
		print("[spike] %-22s %d trees, %d nestable, fails %s" % [key, stats[key]["trees"], stats[key]["ok"], stats[key]["fails"]])
		note(key, stats[key])
	check(not stats.is_empty(), "trees found")
