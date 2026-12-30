extends SceneTree
## Spike: how flat is each ancient tree kind's crown floor? For every kind,
## samples the floor on a 1 m grid round the trunk axis (tree frame) and
## scores each spot with the nest survey's flatness (`NestSurvey.flatness_at`).
## Run: .tools/godot/godot --headless --path . -s spikes/crown_flat.gd

var _done := false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	for id in ["great_oak", "elder_oak", "giant_fir", "banyan", "baobab", "bald_cypress", "ashen_giant"]:
		var def := root.get_node("ContentRegistry").get_def("ancient_trees", StringName(id)) as AncientTreeDef
		var shape := AncientTreeShape.new(def)
		var sdf := func(p: Vector3) -> float: return shape.sdf(p)
		var fy := shape.crown_floor()
		var spots := 0
		var good := 0
		var best := INF
		var best_at := Vector3.ZERO
		var heights := PackedFloat32Array()
		var r := int(def.floor_radius + 4.0)
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				if Vector2(x, z).length() > def.floor_radius + 4.0:
					continue
				var top := Vector3(x, fy + 6.0, z)
				var y := NestSurvey.floor_or_nan(sdf, Vector3(x, fy + 1.0, z))
				if is_nan(y) or absf(y - fy) > 3.0:
					continue
				var spot := Vector3(x, y, z)
				if not shape.in_crown(spot + Vector3.UP * 0.5):
					continue
				spots += 1
				heights.append(y - fy)
				var f := NestSurvey.flatness_at(sdf, spot)
				if f <= 1.5:
					good += 1
				if f < best:
					best = f
					best_at = spot
		var lo := INF
		var hi := -INF
		for h in heights:
			lo = minf(lo, h)
			hi = maxf(hi, h)
		print("%-13s floor %.1f  r %.0f  fork_r %.1f  leader %.0f  spots %d  flat<=1.5: %d  best %.2f at (%.0f %.1f %.0f)  height range %.1f..%.1f" % [
			id, fy, def.floor_radius, def.fork_radius, def.leader_height, spots, good, best,
			best_at.x, best_at.y - fy, best_at.z, lo, hi])
		for side in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
			var fp := shape.floor_point(side)
			var y := NestSurvey.floor_or_nan(sdf, fp + Vector3.UP)
			print("    floor_point %s: (%.1f %.1f %.1f) floor %.2f flatness %.2f" % [side, fp.x, fp.y, fp.z, y - fy, NestSurvey.flatness_at(sdf, Vector3(fp.x, y, fp.z))])
	return true
