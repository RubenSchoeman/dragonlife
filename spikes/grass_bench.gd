extends Scenario
## Grass spike: times TerrainShape.sample + biome classify per point (the
## grass map's cost) and finds forest near the start.
## Run: tools/run_scenario.sh spikes/grass_bench


func run() -> void:
	var shape := world().shape
	var biomes := world().biomes
	var n := 20000
	var t := Time.get_ticks_usec()
	var forest := 0
	for i in n:
		var x := float(i % 141) * 2.0 + 300.0
		var z := float(i / 141) * 2.0 - 200.0
		var s := shape.sample(x, z)
		var b := biomes.classify(s[0], s[1], s[2], s[3])
		if b != null and b.id == &"forest":
			forest += 1
	var us := float(Time.get_ticks_usec() - t) / n
	note("sample_us", us)
	check(us < 50.0, "a sample should take well under 50 us")
	var p := dragon().global_position
	note("start", p)
	note("start_biome", world().biome_at(p.x, p.z).id)
	var found := []
	for r in range(0, 3000, 100):
		for a in 16:
			var q := Vector2(p.x, p.z) + Vector2.from_angle(a * TAU / 16.0) * r
			if world().biome_at(q.x, q.y).id == &"forest":
				found.append(q)
		if found.size() > 3:
			break
	note("forest", found)
