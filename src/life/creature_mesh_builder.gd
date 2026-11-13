class_name CreatureMeshBuilder
extends RefCounted
## Builds the low-poly, flat-shaded animal meshes in code from a FaunaDef, at
## scale 1. Quadrupeds: one body mesh (torso, neck, head, tail, feature) with
## the origin on the ground under the middle, plus one leg mesh hanging down
## from its hip at the origin. Fish: a body mesh centred on the origin and a
## tail fin that hinges at the origin. Forward is -Z. Meshes are cached by id.

static var _cache := {}


## {"body": Mesh, "leg": Mesh (quadruped), "tail": Mesh (fish),
## "hips": Array[Vector3] (quadruped), "tail_at": Vector3 (fish)}
static func build(def: FaunaDef) -> Dictionary:
	if _cache.has(def.id):
		return _cache[def.id]
	var out := _fish(def) if def.body == FaunaDef.FISH_BODY else _quadruped(def)
	_cache[def.id] = out
	return out


## Half the body's width (m at scale 1): how high a corpse on its side lies.
static func half_width(def: FaunaDef) -> float:
	if def.body == FaunaDef.FISH_BODY:
		return def.height * 0.25
	return maxf(def.height - def.leg_length, 0.2) * 0.4


static func _quadruped(def: FaunaDef) -> Dictionary:
	var st := _begin()
	var leg := def.leg_length
	var thick := maxf(def.height - leg, 0.2)
	var yc := leg + thick * 0.5
	var half := def.length * 0.5
	var bw := thick * 0.48
	var body := def.color_body
	var belly := def.color_belly
	var detail := def.color_detail
	var hs := def.head_size
	FloraMeshes._blob(st, Vector3(0.0, yc, 0.0), Vector3(bw, thick * 0.5, half * 0.62), body, 101, 0.1)
	FloraMeshes._blob(st, Vector3(0.0, yc - thick * 0.22, 0.0), Vector3(bw * 0.85, thick * 0.32, half * 0.5), belly, 102, 0.08)
	var chest := Vector3(0.0, yc + thick * 0.15, -half * 0.5)
	var head := Vector3(0.0, def.height + hs * 0.4, -half * 0.88)
	FloraMeshes._prism(st, chest, head, bw * 0.55, hs * 0.45, 5, body)
	FloraMeshes._blob(st, head, Vector3(hs * 0.55, hs * 0.55, hs * 0.7), body, 103, 0.08)
	FloraMeshes._prism(st, head + Vector3(0.0, -hs * 0.1, -hs * 0.4), head + Vector3(0.0, -hs * 0.25, -hs * 1.2), hs * 0.35, hs * 0.22, 5, belly)
	# Eyes: two dark dots.
	for side in [-1.0, 1.0]:
		FloraMeshes._blob(st, head + Vector3(side * hs * 0.45, hs * 0.15, -hs * 0.35), Vector3.ONE * hs * 0.12, Color(0.05, 0.05, 0.05), 104, 0.0)
	FloraMeshes._prism(st, Vector3(0.0, yc + thick * 0.3, half * 0.55), Vector3(0.0, yc + thick * 0.05, half * 0.8), bw * 0.25, bw * 0.1, 4, detail)
	match def.feature:
		&"antlers":
			for side in [-1.0, 1.0]:
				var base := head + Vector3(side * hs * 0.3, hs * 0.45, hs * 0.1)
				var top := base + Vector3(side * hs * 0.9, hs * 1.6, hs * 0.3)
				FloraMeshes._prism(st, base, top, hs * 0.08, hs * 0.04, 4, detail)
				FloraMeshes._prism(st, base.lerp(top, 0.5), base.lerp(top, 0.5) + Vector3(side * hs * 0.1, hs * 0.6, -hs * 0.5), hs * 0.06, hs * 0.03, 4, detail)
				FloraMeshes._prism(st, top, top + Vector3(side * hs * 0.4, hs * 0.3, hs * 0.4), hs * 0.05, hs * 0.02, 4, detail)
		&"horns":
			for side in [-1.0, 1.0]:
				var base := head + Vector3(side * hs * 0.3, hs * 0.45, hs * 0.1)
				var mid := base + Vector3(side * hs * 0.3, hs * 0.5, hs * 0.5)
				FloraMeshes._prism(st, base, mid, hs * 0.14, hs * 0.1, 5, detail)
				FloraMeshes._prism(st, mid, mid + Vector3(side * hs * 0.15, -hs * 0.2, hs * 0.5), hs * 0.1, hs * 0.03, 5, detail)
		&"tusks":
			for side in [-1.0, 1.0]:
				var base := head + Vector3(side * hs * 0.25, -hs * 0.3, -hs * 0.9)
				FloraMeshes._prism(st, base, base + Vector3(side * hs * 0.15, hs * 0.45, -hs * 0.25), hs * 0.07, hs * 0.02, 4, Color(0.92, 0.88, 0.78))
		&"ears":
			for side in [-1.0, 1.0]:
				var base := head + Vector3(side * hs * 0.25, hs * 0.4, hs * 0.2)
				FloraMeshes._prism(st, base, base + Vector3(side * hs * 0.2, hs * 1.6, hs * 0.3), hs * 0.16, hs * 0.08, 4, body)
	var legs := _begin()
	FloraMeshes._prism(legs, Vector3.ZERO, Vector3(0.0, -leg * 0.85, 0.0), bw * 0.32, bw * 0.2, 5, body)
	FloraMeshes._prism(legs, Vector3(0.0, -leg * 0.85, 0.0), Vector3(0.0, -leg, 0.0), bw * 0.2, bw * 0.22, 5, detail)
	var hips: Array[Vector3] = []
	for z in [-half * 0.45, half * 0.4]:
		for side in [-1.0, 1.0]:
			hips.append(Vector3(side * bw * 0.55, leg, z))
	return {"body": _end(st), "leg": _end(legs), "hips": hips}


static func _fish(def: FaunaDef) -> Dictionary:
	var st := _begin()
	var half := def.length * 0.5
	var h := def.height
	FloraMeshes._blob(st, Vector3(0.0, 0.05 * h, 0.0), Vector3(h * 0.22, h * 0.45, half * 0.85), def.color_body, 111, 0.06)
	FloraMeshes._blob(st, Vector3(0.0, -0.18 * h, -half * 0.1), Vector3(h * 0.18, h * 0.25, half * 0.6), def.color_belly, 112, 0.05)
	# Dorsal fin and eyes.
	FloraMeshes._tri(st, Vector3(0.0, h * 0.42, -half * 0.25), Vector3(0.0, h * 0.75, half * 0.1), Vector3(0.0, h * 0.4, half * 0.35), def.color_detail)
	FloraMeshes._tri(st, Vector3(0.0, h * 0.42, -half * 0.25), Vector3(0.0, h * 0.4, half * 0.35), Vector3(0.0, h * 0.75, half * 0.1), def.color_detail)
	for side in [-1.0, 1.0]:
		FloraMeshes._blob(st, Vector3(side * h * 0.17, h * 0.12, -half * 0.65), Vector3.ONE * h * 0.06, Color(0.05, 0.05, 0.05), 113, 0.0)
	var tail := _begin()
	var a := Vector3(0.0, 0.0, 0.0)
	var b := Vector3(0.0, h * 0.5, half * 0.55)
	var c := Vector3(0.0, -h * 0.5, half * 0.55)
	FloraMeshes._tri(tail, a, b, c, def.color_detail)
	FloraMeshes._tri(tail, a, c, b, def.color_detail)
	return {"body": _end(st), "tail": _end(tail), "tail_at": Vector3(0.0, 0.0, half * 0.8)}


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	return st


static func _end(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()
