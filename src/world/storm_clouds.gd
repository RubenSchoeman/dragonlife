class_name StormClouds
extends RefCounted
## A storm's clouds, from its seed (plain, unit-tested; drawn by CloudLayer).
## In storm space (x along the travel, front positive; z across; the middle
## at 0): a grid of the def's cells over the footprint, each with a dark
## shelf (the thick base, closed round the foot of its tower), a tower in a
## share of them (most at the front: the moving wall), ragged scud under the
## front. The same on every machine. See docs/design/storms.md, "Clouds".

## Cells whose middle is weaker than this hold nothing.
const MIN_STRENGTH := 0.25
## A cell's shelf closes round its tower's foot: at least this many times the
## tower's width, and this deep for its width.
const FOOT_WIDTH := 1.2
const FOOT_DEPTH := 0.9


## The clouds of `state` (blobs not filled), centres in storm space.
static func specs(state: StormState) -> Array[CloudSpec]:
	var out: Array[CloudSpec] = []
	var def := state.def
	if def == null:
		return out
	var shelf := ContentRegistry.get_def("clouds", def.shelf) as CloudDef
	var tower := ContentRegistry.get_def("clouds", def.tower) as CloudDef
	var scud := ContentRegistry.get_def("clouds", def.scud) as CloudDef
	var na := ceili(state.length / def.cell)
	var nc := ceili(state.width / def.cell)
	var half := Vector2(na, nc) * def.cell * 0.5
	for i in na:
		for j in nc:
			var mid := Vector2((i + 0.5) * def.cell, (j + 0.5) * def.cell) - half
			var strength := state.footprint(mid)
			if strength < MIN_STRENGTH:
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector3i(i, j, state.storm_seed))
			# How far to the front, -1 back .. 1 front.
			var front := clampf(mid.x / (state.length * 0.5), -1.0, 1.0)
			var low: CloudSpec = null
			if shelf != null:
				low = _spec(shelf, mid, def.cell * 0.3, rng, Vector2i(i, j))
				out.append(low)
			var tower_chance := lerpf(def.tower_back, def.tower_front, smoothstep(-0.3, 0.7, front)) * strength
			if tower != null and rng.randf() < tower_chance:
				var column := _spec(tower, mid, def.cell * 0.25, rng, Vector2i(i, j))
				out.append(column)
				if low != null:
					low.center.x = column.center.x
					low.center.z = column.center.z
					low.width = maxf(low.width, column.width * FOOT_WIDTH)
					low.depth = maxf(low.depth, low.width * FOOT_DEPTH)
			if scud != null and front > 0.45 and rng.randf() < 0.6:
				out.append(_spec(scud, mid + Vector2(def.cell * 0.35, 0.0), def.cell * 0.3, rng, Vector2i(i, j)))
	return out


static func _spec(def: CloudDef, mid: Vector2, slack: float, rng: RandomNumberGenerator, cell: Vector2i) -> CloudSpec:
	var s := CloudSpec.new()
	s.cell = cell
	s.def = def
	s.width = rng.randf_range(def.width.x, def.width.y)
	s.depth = s.width * def.depth_ratio * rng.randf_range(0.85, 1.15)
	s.tall = rng.randf_range(def.tall.x, def.tall.y)
	s.center = Vector3(mid.x + rng.randf_range(-slack, slack), rng.randf_range(def.base_height.x, def.base_height.y),
			mid.y + rng.randf_range(-slack, slack))
	s.yaw = rng.randf() * TAU
	s.shape_seed = rng.randi()
	# Tops lean forward, the way the storm travels (local +x).
	s.wind_angle = 0.0
	return s
