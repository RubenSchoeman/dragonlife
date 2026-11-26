class_name CreatureMeshBuilder
extends RefCounted
## Builds the low-poly, flat-shaded animal meshes in code from a FaunaDef, at
## scale 1. Quadrupeds: one body mesh (torso, neck, head, tail, feature) with
## the origin on the ground under the middle, plus one leg mesh hanging down
## from its hip at the origin. Fish: a body mesh centred on the origin and a
## tail fin that hinges at the origin. Bipeds (humans): a body mesh (origin
## on the ground), a leg hanging from each hip, and a left and a right arm
## hanging from the shoulders, with the shield and the weapon in them.
## Forward is -Z, right is +X. Meshes are cached by id.

static var _cache := {}


## {"body": Mesh, "leg": Mesh (quadruped, biped), "tail": Mesh (fish),
## "hips": Array[Vector3] (quadruped, biped), "tail_at": Vector3 (fish),
## "arm_l", "arm_r": Mesh, "shoulders": [left, right], "hand": Vector3 (arm frame) and
## "bow": Mesh about the hand, an archer's (biped), "wings": [left, right]
## Mesh and "wing_at": [left, right] shoulder (bird; each wing hinges there);
## big cats add jointed legs and a tail (see _cat_limbs)}
static func build(def: FaunaDef) -> Dictionary:
	if _cache.has(def.id):
		return _cache[def.id]
	var out: Dictionary
	match def.body:
		FaunaDef.FISH_BODY: out = _fish(def)
		FaunaDef.BIPED: out = _biped(def)
		FaunaDef.CATAPULT: out = _catapult(def)
		FaunaDef.BIRD: out = _bird(def)
		_: out = _quadruped(def)
	_cache[def.id] = out
	return out


## Catapult geometry (m at scale 1; −Z is where it throws): the arm's
## pivot (the twisted rope bundle) and its length.
const CATAPULT_AXLE := Vector3(0.0, 0.8, 0.9)
const CATAPULT_ARM := 2.6


## A catapult: a frame on four wheels, two uprights with a padded stop beam,
## the rope bundle; the arm is its own mesh (lying back along +Z from the
## pivot at "axle", a cup at its end) for the view to swing.
## {"body", "arm", "axle"}.
static func _catapult(def: FaunaDef) -> Dictionary:
	var sd := def as SiegeDef
	var wood := def.color_body
	var dark := def.color_belly
	var iron := def.color_detail
	var rope := sd.color_rope if sd != null else Color(0.72, 0.62, 0.42)
	var st := _begin()
	# Side beams and cross beams.
	for x in [-0.8, 0.8]:
		FloraMeshes._prism(st, Vector3(x, 0.6, -2.2), Vector3(x, 0.6, 2.2), 0.13, 0.13, 4, wood)
	for z in [-2.0, -0.2, 1.9]:
		FloraMeshes._prism(st, Vector3(-0.9, 0.62, z), Vector3(0.9, 0.62, z), 0.1, 0.1, 4, dark)
	# Wheels with iron hubs.
	for x in [-1.0, 1.0]:
		for z in [-1.6, 1.6]:
			FloraMeshes._prism(st, Vector3(x - 0.08, 0.45, z), Vector3(x + 0.08, 0.45, z), 0.45, 0.45, 8, dark)
			FloraMeshes._prism(st, Vector3(x - 0.12, 0.45, z), Vector3(x + 0.12, 0.45, z), 0.1, 0.1, 6, iron)
	# Uprights, braces and the padded stop beam the arm strikes.
	for x in [-0.6, 0.6]:
		FloraMeshes._prism(st, Vector3(x, 0.6, 0.35), Vector3(x, 2.15, 0.35), 0.1, 0.09, 4, wood)
		FloraMeshes._prism(st, Vector3(x, 0.65, -1.0), Vector3(x, 1.9, 0.3), 0.07, 0.06, 4, dark)
	FloraMeshes._prism(st, Vector3(-0.72, 2.1, 0.35), Vector3(0.72, 2.1, 0.35), 0.12, 0.12, 4, wood)
	FloraMeshes._prism(st, Vector3(-0.3, 2.1, 0.42), Vector3(0.3, 2.1, 0.42), 0.13, 0.13, 6, rope.darkened(0.2))
	# The twisted rope bundle between the side beams, on iron plates.
	var axle := CATAPULT_AXLE
	FloraMeshes._prism(st, axle + Vector3(-0.78, 0.0, 0.0), axle + Vector3(0.78, 0.0, 0.0), 0.17, 0.17, 7, rope)
	for x in [-0.8, 0.8]:
		FloraMeshes._prism(st, axle + Vector3(x - 0.04, 0.0, 0.0), axle + Vector3(x + 0.04, 0.0, 0.0), 0.26, 0.26, 6, iron)
	# A winch at the back.
	FloraMeshes._prism(st, Vector3(-0.85, 0.75, 2.05), Vector3(0.85, 0.75, 2.05), 0.09, 0.09, 6, dark)
	# The arm: a tapering beam from the bundle back along +Z, the cup at its end.
	var arm := _begin()
	FloraMeshes._prism(arm, Vector3(0.0, 0.0, -0.15), Vector3(0.0, 0.0, CATAPULT_ARM), 0.11, 0.07, 4, wood)
	FloraMeshes._prism(arm, Vector3(0.0, 0.0, CATAPULT_ARM * 0.45), Vector3(0.0, 0.0, CATAPULT_ARM * 0.55), 0.09, 0.09, 4, iron)
	var cup := Vector3(0.0, 0.12, CATAPULT_ARM - 0.15)
	FloraMeshes._prism(arm, cup - Vector3(0.0, 0.1, 0.0), cup + Vector3(0.0, 0.12, 0.0), 0.2, 0.3, 7, dark)
	return {"body": _end(st), "arm": _end(arm), "axle": axle}


## Half the body's width (m at scale 1): how high a corpse on its side lies.
static func half_width(def: FaunaDef) -> float:
	if def.body == FaunaDef.FISH_BODY:
		return def.height * 0.25
	if def.body == FaunaDef.BIPED:
		return 0.12
	if def.body == FaunaDef.BIRD:
		return (def.height - def.leg_length) * 0.35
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
	var head := Vector3(0.0, def.height + hs * 0.4 + def.neck_rise, -half * 0.88)
	FloraMeshes._prism(st, chest, head, bw * 0.55, hs * 0.45, 5, body)
	FloraMeshes._blob(st, head, Vector3(hs * 0.55, hs * 0.55, hs * 0.7), body, 103, 0.08)
	FloraMeshes._prism(st, head + Vector3(0.0, -hs * 0.1, -hs * 0.4), head + Vector3(0.0, -hs * 0.25, -hs * 1.2), hs * 0.35, hs * 0.22, 5, belly)
	# Eyes: two dark dots.
	for side in [-1.0, 1.0]:
		FloraMeshes._blob(st, head + Vector3(side * hs * 0.45, hs * 0.15, -hs * 0.35), Vector3.ONE * hs * 0.12, Color(0.05, 0.05, 0.05), 104, 0.0)
	# The rump, where a tail is rooted (inside the body, so it is joined).
	var rump := Vector3(0.0, yc + thick * 0.2, half * 0.5)
	if def.feature != &"mane" and def.feature != &"cat":
		FloraMeshes._prism(st, rump, Vector3(0.0, yc + thick * 0.05, half * 0.8), bw * 0.25, bw * 0.1, 4, detail)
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
		&"mane":
			_mane(st, chest, head, rump, bw, hs, body, detail)
		&"udder":
			_cow(st, yc, thick, half, bw, head, hs, body, belly, detail)
		&"snout":
			_pig(st, yc, thick, half, bw, head, hs, body, detail)
		&"wool":
			_sheep(st, yc, thick, half, bw, head, hs, body, detail)
		&"cat":
			_cat(st, yc, thick, half, bw, head, hs, body, detail)
	if def.feature == &"cat":
		return _cat_limbs(def, st, yc, thick, half, bw, body, detail)
	# Each leg hangs from a hip inside the torso and its top reaches up into
	# it, so a swinging leg stays joined to the body (owner request
	# 2026-11-26: the hips were under the body's lowest line, which curves up
	# toward chest and rump, leaving a gap of 5-24 cm).
	var hip_y := yc - thick * HIP_DROP
	var hoof := leg * 0.15
	var legs := _begin()
	var leg_color := detail if def.feature == &"wool" else body
	FloraMeshes._prism(legs, Vector3(0.0, thick * 0.4, 0.0), Vector3(0.0, -hip_y + hoof, 0.0), bw * 0.32, bw * 0.2, 5, leg_color)
	FloraMeshes._prism(legs, Vector3(0.0, -hip_y + hoof, 0.0), Vector3(0.0, -hip_y, 0.0), bw * 0.2, bw * 0.22, 5, detail)
	var hips: Array[Vector3] = []
	for z in [-half * 0.42, half * 0.38]:
		for side in [-1.0, 1.0]:
			hips.append(Vector3(side * bw * 0.5, hip_y, z))
	return {"body": _end(st), "leg": _end(legs), "hips": hips}


## Where a quadruped's legs hang from, as a share of the torso's thickness
## below its middle: inside the body, so a swinging leg stays joined to it.
const HIP_DROP := 0.12
const CAT_HIP_DROP := HIP_DROP
## Share of a cat's leg (hip to ground) above the knee (elbow, hock).
const CAT_UPPER := 0.52


## A big cat's limbs (owner request 2026-11-26: the legs and tail were
## not joined to the body). Each leg hangs from a hip inside the torso, its
## top reaching up into it, in two parts that bend at the knee; the tail
## is its own two-part mesh rooted inside the rump. The view animates
## them (CatPose). Adds to the quadruped result: "leg_upper" (from the hip
## down to the knee), "knee" (the knee under the hip), "leg_lower" (from
## the knee to the paw on the ground), "tail_base" (from "tail_root"),
## "tail_joint" (where the tip part hinges, in the base's frame),
## "tail_tip". "leg" stays one whole leg and "body" has no tail (a carcass
## adds "tail_base" and "tail_tip" stiffly).
static func _cat_limbs(def: FaunaDef, st: SurfaceTool, yc: float, thick: float, half: float, bw: float, body: Color, detail: Color) -> Dictionary:
	var hip_y := yc - thick * CAT_HIP_DROP
	var top := Vector3(0.0, thick * 0.4, 0.0)
	var knee := Vector3(0.0, -hip_y * CAT_UPPER, 0.0)
	var foot := Vector3(0.0, -hip_y, 0.0)
	var upper := _begin()
	FloraMeshes._prism(upper, top, knee, bw * 0.4, bw * 0.24, 5, body)
	var lower := _begin()
	FloraMeshes._prism(lower, Vector3(0.0, bw * 0.12, 0.0), foot - knee + Vector3(0.0, bw * 0.12, 0.0), bw * 0.23, bw * 0.19, 5, body)
	FloraMeshes._blob(lower, foot - knee + Vector3(0.0, bw * 0.1, -bw * 0.08), Vector3(bw * 0.22, bw * 0.12, bw * 0.28), body, 141, 0.0)
	var whole := _begin()
	FloraMeshes._prism(whole, top, knee, bw * 0.4, bw * 0.24, 5, body)
	FloraMeshes._prism(whole, knee + Vector3(0.0, bw * 0.12, 0.0), foot + Vector3(0.0, bw * 0.12, 0.0), bw * 0.23, bw * 0.19, 5, body)
	FloraMeshes._blob(whole, foot + Vector3(0.0, bw * 0.1, -bw * 0.08), Vector3(bw * 0.22, bw * 0.12, bw * 0.28), body, 141, 0.0)
	var hips: Array[Vector3] = []
	for z in [-half * 0.42, half * 0.38]:
		for side in [-1.0, 1.0]:
			hips.append(Vector3(side * bw * 0.5, hip_y, z))
	# The tail: rooted inside the rump, out and down to about the hocks (the
	# base), then the tip, which curls up.
	var root := Vector3(0.0, yc + thick * 0.18, half * 0.5)
	var base_end := Vector3(0.0, -thick * 1.3, half * 0.6)
	var tip_end := Vector3(0.0, thick * 0.15, half * 0.55)
	var tail_base := _begin()
	FloraMeshes._prism(tail_base, Vector3(0.0, 0.0, -bw * 0.15), base_end, bw * 0.17, bw * 0.12, 5, body)
	var tail_tip := _begin()
	FloraMeshes._prism(tail_tip, Vector3.ZERO, tip_end, bw * 0.12, bw * 0.08, 5, body)
	FloraMeshes._prism(tail_tip, tip_end * 0.6, tip_end * 1.05, bw * 0.1, bw * 0.06, 5, detail)
	return {"body": _end(st), "leg": _end(whole), "hips": hips, "leg_upper": _end(upper), "leg_lower": _end(lower),
		"knee": knee, "tail_root": root, "tail_base": _end(tail_base), "tail_joint": base_end, "tail_tip": _end(tail_tip)}


## A horse's hair and ears: a ridge of hair along the top of the neck from
## the withers to the poll, a forelock, two upright ears, and a long tail
## hanging from the rump.
static func _mane(st: SurfaceTool, chest: Vector3, head: Vector3, rump: Vector3, bw: float, hs: float, body: Color, hair: Color) -> void:
	var neck_r := bw * 0.55
	var steps := 5
	for i in steps:
		var a := chest.lerp(head, float(i) / steps)
		var b := chest.lerp(head, float(i + 1) / steps)
		var up_a := Vector3(0.0, neck_r * 0.9 + hs * 0.05 * i, neck_r * 0.25)
		var up_b := Vector3(0.0, neck_r * 0.9 + hs * 0.05 * (i + 1), neck_r * 0.25)
		FloraMeshes._prism(st, a + up_a, b + up_b, hs * 0.14, hs * 0.12, 4, hair)
	FloraMeshes._prism(st, head + Vector3(0.0, hs * 0.5, -hs * 0.1), head + Vector3(0.0, hs * 0.2, -hs * 0.6), hs * 0.12, hs * 0.05, 4, hair)
	for side in [-1.0, 1.0]:
		var base := head + Vector3(side * hs * 0.28, hs * 0.45, hs * 0.15)
		FloraMeshes._prism(st, base, base + Vector3(side * hs * 0.1, hs * 0.6, hs * 0.05), hs * 0.1, hs * 0.03, 4, body)
	# Tail: from the rump, out and down to about the hocks.
	var root := rump
	var mid := root + Vector3(0.0, -bw * 0.45, bw * 0.8)
	FloraMeshes._prism(st, root, mid, bw * 0.14, bw * 0.2, 5, hair)
	FloraMeshes._prism(st, mid, mid + Vector3(0.0, -bw * 1.7, bw * 0.2), bw * 0.2, bw * 0.07, 5, hair)


## A cow: dark patches on the hide, an udder under the rump, ears out to
## the sides and two short pale horns.
static func _cow(st: SurfaceTool, yc: float, thick: float, half: float, bw: float, head: Vector3, hs: float, body: Color, belly: Color, patch: Color) -> void:
	for p: Array in [[Vector3(1.0, 0.15, -0.15), Vector3(0.12, 0.3, 0.32)], [Vector3(-1.0, 0.05, 0.25), Vector3(0.12, 0.34, 0.26)], [Vector3(1.0, 0.0, 0.4), Vector3(0.1, 0.24, 0.18)]]:
		var at: Vector3 = p[0]
		var r: Vector3 = p[1]
		FloraMeshes._blob(st, Vector3(at.x * bw * 0.93, yc + at.y * thick, at.z * half), Vector3(r.x * bw, r.y * thick, r.z * half), patch, 121, 0.05)
	FloraMeshes._blob(st, Vector3(0.0, yc - thick * 0.5, half * 0.32), Vector3(bw * 0.38, thick * 0.2, half * 0.14), belly.darkened(0.05), 122, 0.04)
	for side in [-1.0, 1.0]:
		var ear := head + Vector3(side * hs * 0.5, hs * 0.25, hs * 0.15)
		FloraMeshes._prism(st, ear, ear + Vector3(side * hs * 0.55, -hs * 0.05, hs * 0.05), hs * 0.16, hs * 0.08, 4, body)
		var base := head + Vector3(side * hs * 0.3, hs * 0.5, hs * 0.1)
		FloraMeshes._prism(st, base, base + Vector3(side * hs * 0.35, hs * 0.25, -hs * 0.05), hs * 0.08, hs * 0.03, 4, Color(0.88, 0.84, 0.72))
	# A dark nose on the muzzle.
	FloraMeshes._blob(st, head + Vector3(0.0, -hs * 0.25, -hs * 1.2), Vector3(hs * 0.3, hs * 0.2, hs * 0.1), Color(0.35, 0.25, 0.24), 123, 0.0)


## A pig: a flat round snout with nostrils, ears flopped forward, a curl of
## a tail.
static func _pig(st: SurfaceTool, yc: float, thick: float, half: float, bw: float, head: Vector3, hs: float, body: Color, detail: Color) -> void:
	var tip := head + Vector3(0.0, -hs * 0.2, -hs * 1.25)
	_disc(st, tip, Vector3.FORWARD, hs * 0.32, 8, detail)
	for side in [-1.0, 1.0]:
		FloraMeshes._blob(st, tip + Vector3(side * hs * 0.12, 0.0, -0.005), Vector3.ONE * hs * 0.06, Color(0.3, 0.15, 0.15), 124, 0.0)
		var ear := head + Vector3(side * hs * 0.35, hs * 0.45, hs * 0.0)
		FloraMeshes._prism(st, ear, ear + Vector3(side * hs * 0.25, hs * 0.15, -hs * 0.55), hs * 0.22, hs * 0.06, 4, body)
	# A stub from inside the rump out past its end, then the curl.
	var base := Vector3(0.0, yc + thick * 0.2, half * 0.5)
	var root := Vector3(0.0, yc + thick * 0.25, half * 0.66)
	FloraMeshes._prism(st, base, root, bw * 0.07, bw * 0.06, 4, detail)
	FloraMeshes._prism(st, root, root + Vector3(bw * 0.15, bw * 0.2, bw * 0.15), bw * 0.06, bw * 0.05, 4, detail)
	FloraMeshes._prism(st, root + Vector3(bw * 0.15, bw * 0.2, bw * 0.15), root + Vector3(-bw * 0.05, bw * 0.3, bw * 0.2), bw * 0.05, bw * 0.03, 4, detail)


## A big cat: two round ears and rosettes (dark spots) along the back and
## flanks (the tail and legs: _cat_limbs).
static func _cat(st: SurfaceTool, yc: float, thick: float, half: float, bw: float, head: Vector3, hs: float, body: Color, spots: Color) -> void:
	for side in [-1.0, 1.0]:
		FloraMeshes._blob(st, head + Vector3(side * hs * 0.38, hs * 0.5, hs * 0.15), Vector3(hs * 0.18, hs * 0.2, hs * 0.08), body, 131, 0.0)
	# The tail is its own mesh (_cat_limbs), so the view can swing it.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for i in 18:
		var z := rng.randf_range(-half * 0.5, half * 0.5)
		var a := rng.randf_range(-1.2, 1.2)
		# On the body's ellipsoid, which narrows toward chest and rump.
		var k := sqrt(maxf(1.0 - pow(z / (half * 0.62), 2.0), 0.0))
		var at := Vector3(sin(a) * bw * 0.98 * k, yc + cos(a) * thick * 0.48 * k, z)
		FloraMeshes._blob(st, at, Vector3.ONE * bw * 0.12, spots, 132 + i, 0.0)


## A sheep: a thick fleece over the body and neck, a dark face and ears.
static func _sheep(st: SurfaceTool, yc: float, thick: float, half: float, bw: float, head: Vector3, hs: float, wool: Color, face: Color) -> void:
	FloraMeshes._blob(st, Vector3(0.0, yc + thick * 0.05, 0.0), Vector3(bw * 1.25, thick * 0.62, half * 0.72), wool, 125, 0.16)
	FloraMeshes._blob(st, Vector3(0.0, yc + thick * 0.3, -half * 0.62), Vector3(bw * 0.8, thick * 0.45, half * 0.25), wool, 126, 0.14)
	FloraMeshes._blob(st, head + Vector3(0.0, -hs * 0.05, -hs * 0.2), Vector3(hs * 0.6, hs * 0.6, hs * 0.75), face, 127, 0.05)
	FloraMeshes._prism(st, head + Vector3(0.0, -hs * 0.15, -hs * 0.5), head + Vector3(0.0, -hs * 0.3, -hs * 1.25), hs * 0.38, hs * 0.24, 5, face)
	FloraMeshes._blob(st, head + Vector3(0.0, hs * 0.55, hs * 0.05), Vector3(hs * 0.5, hs * 0.3, hs * 0.5), wool, 128, 0.12)
	for side in [-1.0, 1.0]:
		var ear := head + Vector3(side * hs * 0.5, hs * 0.2, hs * 0.1)
		FloraMeshes._prism(st, ear, ear + Vector3(side * hs * 0.6, -hs * 0.15, hs * 0.1), hs * 0.16, hs * 0.07, 4, face)
		FloraMeshes._blob(st, head + Vector3(side * hs * 0.4, hs * 0.15, -hs * 0.65), Vector3.ONE * hs * 0.1, Color(0.85, 0.75, 0.4), 129, 0.0)


## A farm bird (a chicken): a round body with a pale breast, a neck and
## small head with a beak, comb and wattle (`color_detail`), a tail of
## feathers, two thin yellow legs (hips like a quadruped's: the view swings
## them in turn) and two wings, their own meshes hinged at the shoulders
## so the view can flap them.
static func _bird(def: FaunaDef) -> Dictionary:
	var st := _begin()
	var leg := def.leg_length
	var thick := maxf(def.height - leg, 0.1)
	var half := def.length * 0.5
	var hs := def.head_size
	var body := def.color_body
	var belly := def.color_belly
	var red := def.color_detail
	var horn := Color(0.92, 0.72, 0.22)
	var yc := leg + thick * 0.38
	FloraMeshes._blob(st, Vector3(0.0, yc, half * 0.1), Vector3(thick * 0.42, thick * 0.4, half * 0.8), body, 131, 0.08)
	FloraMeshes._blob(st, Vector3(0.0, yc - thick * 0.05, -half * 0.35), Vector3(thick * 0.36, thick * 0.36, half * 0.45), belly, 132, 0.06)
	var head := Vector3(0.0, def.height - hs * 0.6, -half * 0.65)
	FloraMeshes._prism(st, Vector3(0.0, yc + thick * 0.15, -half * 0.45), head, thick * 0.22, hs * 0.45, 5, body)
	FloraMeshes._blob(st, head, Vector3(hs * 0.5, hs * 0.6, hs * 0.6), body, 133, 0.05)
	FloraMeshes._prism(st, head + Vector3(0.0, -hs * 0.05, -hs * 0.45), head + Vector3(0.0, -hs * 0.15, -hs * 1.05), hs * 0.18, 0.0, 4, horn)
	FloraMeshes._prism(st, head + Vector3(0.0, hs * 0.45, hs * 0.2), head + Vector3(0.0, hs * 0.85, -hs * 0.25), hs * 0.12, hs * 0.06, 4, red)
	FloraMeshes._blob(st, head + Vector3(0.0, -hs * 0.45, -hs * 0.45), Vector3(hs * 0.12, hs * 0.22, hs * 0.12), red, 134, 0.0)
	for side in [-1.0, 1.0]:
		FloraMeshes._blob(st, head + Vector3(side * hs * 0.42, hs * 0.1, -hs * 0.2), Vector3.ONE * hs * 0.1, Color(0.05, 0.05, 0.05), 135, 0.0)
	# Tail feathers, up and back.
	var tail := Vector3(0.0, yc + thick * 0.1, half * 0.7)
	FloraMeshes._prism(st, tail, tail + Vector3(0.0, thick * 0.7, half * 0.35), thick * 0.2, thick * 0.08, 4, body.darkened(0.35))
	var legs := _begin()
	FloraMeshes._prism(legs, Vector3.ZERO, Vector3(0.0, -leg, 0.0), 0.014, 0.011, 4, horn)
	FloraMeshes._blob(legs, Vector3(0.0, -leg + 0.008, -0.025), Vector3(0.03, 0.008, 0.045), horn, 136, 0.0)
	var hips: Array[Vector3] = [Vector3(-thick * 0.16, leg, half * 0.05), Vector3(thick * 0.16, leg, half * 0.05)]
	# Wings: a flat-ish blob hanging back from each shoulder.
	var wings: Array = []
	var wing_at: Array = []
	for side in [-1.0, 1.0]:
		var w := _begin()
		FloraMeshes._blob(w, Vector3(side * thick * 0.1, -thick * 0.12, half * 0.42), Vector3(thick * 0.08, thick * 0.26, half * 0.55), body.darkened(0.15), 137, 0.05)
		wings.append(_end(w))
		wing_at.append(Vector3(side * thick * 0.4, yc + thick * 0.15, -half * 0.3))
	return {"body": _end(st), "leg": _end(legs), "hips": hips, "wings": wings, "wing_at": wing_at}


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


## Torso and the parts above the hips of a human (see HumanDef).
static func _biped(def: FaunaDef) -> Dictionary:
	var h := def as HumanDef
	if h == null:
		h = HumanDef.new()
	var leg := def.leg_length
	var hs := def.head_size * 0.5
	var head_y := def.height - hs
	var shoulder_y := head_y - hs - 0.07
	var tunic := def.color_body
	var trousers := def.color_belly
	var metal := def.color_detail
	var skin := h.color_skin
	var leather := h.color_wood.darkened(0.35)
	var st := _begin()
	# Hips, torso (wider at the chest), belt, neck, head.
	FloraMeshes._blob(st, Vector3(0.0, leg, 0.0), Vector3(0.17, 0.1, 0.11), trousers, 201, 0.04)
	FloraMeshes._prism(st, Vector3(0.0, leg - 0.02, 0.0), Vector3(0.0, shoulder_y, 0.0), 0.16, 0.2, 6, tunic)
	FloraMeshes._blob(st, Vector3(0.0, shoulder_y, 0.0), Vector3(0.24, 0.07, 0.12), tunic, 202, 0.03)
	if h.mail:
		FloraMeshes._prism(st, Vector3(0.0, leg + 0.12, 0.0), Vector3(0.0, shoulder_y + 0.01, 0.0), 0.175, 0.215, 6, metal.darkened(0.15))
	if h.plate:
		# A tabard skirt below a breastplate, and pauldrons.
		FloraMeshes._prism(st, Vector3(0.0, leg + 0.14, 0.0), Vector3(0.0, leg - 0.24, 0.0), 0.19, 0.22, 6, tunic)
		FloraMeshes._prism(st, Vector3(0.0, leg + 0.1, 0.0), Vector3(0.0, shoulder_y + 0.02, 0.0), 0.19, 0.23, 6, metal)
		for side in [-1.0, 1.0]:
			FloraMeshes._blob(st, Vector3(side * 0.25, shoulder_y - 0.01, 0.0), Vector3(0.1, 0.075, 0.1), metal.darkened(0.08), 213, 0.03)
	FloraMeshes._prism(st, Vector3(0.0, leg + 0.04, 0.0), Vector3(0.0, leg + 0.1, 0.0), 0.18, 0.18, 6, leather)
	FloraMeshes._prism(st, Vector3(0.0, shoulder_y - 0.02, 0.0), Vector3(0.0, head_y - hs * 0.6, 0.0), 0.06, 0.055, 5, skin)
	FloraMeshes._blob(st, Vector3(0.0, head_y, 0.0), Vector3(hs * 0.9, hs, hs * 0.95), skin, 203, 0.05)
	FloraMeshes._blob(st, Vector3(0.0, head_y - hs * 0.15, -hs * 0.9), Vector3.ONE * hs * 0.18, skin.darkened(0.1), 204, 0.0)
	for side in [-1.0, 1.0]:
		FloraMeshes._blob(st, Vector3(side * hs * 0.38, head_y + hs * 0.12, -hs * 0.8), Vector3.ONE * hs * 0.11, Color(0.05, 0.05, 0.05), 205, 0.0)
	match h.helmet:
		&"kettle":
			FloraMeshes._blob(st, Vector3(0.0, head_y + hs * 0.3, 0.0), Vector3(hs * 1.05, hs * 0.85, hs * 1.08), metal, 211, 0.03)
			_disc(st, Vector3(0.0, head_y + hs * 0.25, 0.0), Vector3.UP, hs * 1.7, 9, metal.darkened(0.1))
		&"great":
			# A flat-topped cylinder over the whole head, a dark eye slit.
			FloraMeshes._prism(st, Vector3(0.0, head_y - hs * 1.05, 0.0), Vector3(0.0, head_y + hs * 1.08, 0.0), hs * 1.12, hs * 1.1, 8, metal)
			_disc(st, Vector3(0.0, head_y + hs * 1.08, 0.0), Vector3.UP, hs * 1.1, 8, metal.darkened(0.1))
			FloraMeshes._blob(st, Vector3(0.0, head_y + hs * 0.15, -hs * 1.1), Vector3(hs * 0.75, hs * 0.07, hs * 0.08), Color(0.04, 0.04, 0.04), 214, 0.0)
		&"cap":
			FloraMeshes._blob(st, Vector3(0.0, head_y + hs * 0.35, 0.0), Vector3(hs * 1.02, hs * 0.75, hs * 1.05), metal, 212, 0.03)
		&"straw":
			# A wide flat brim and a low crown, straw-yellow.
			var straw := Color(0.86, 0.76, 0.45)
			_disc(st, Vector3(0.0, head_y + hs * 0.45, 0.0), Vector3.UP, hs * 2.3, 10, straw)
			FloraMeshes._prism(st, Vector3(0.0, head_y + hs * 0.4, 0.0), Vector3(0.0, head_y + hs * 1.15, 0.0), hs * 0.95, hs * 0.8, 8, straw.darkened(0.08))
			_disc(st, Vector3(0.0, head_y + hs * 1.15, 0.0), Vector3.UP, hs * 0.8, 8, straw.lightened(0.05))
		&"hood":
			FloraMeshes._blob(st, Vector3(0.0, head_y + hs * 0.2, hs * 0.15), Vector3(hs * 1.0, hs * 0.95, hs * 1.0), tunic.darkened(0.15), 206, 0.06)
			FloraMeshes._prism(st, Vector3(0.0, head_y + hs * 0.6, hs * 0.6), Vector3(0.0, head_y - hs * 0.3, hs * 1.5), hs * 0.4, hs * 0.1, 4, tunic.darkened(0.15))
		_:
			FloraMeshes._blob(st, Vector3(0.0, head_y + hs * 0.35, hs * 0.15), Vector3(hs * 0.88, hs * 0.65, hs * 0.9), h.color_hair, 207, 0.08)
	# A leg: thigh, shin, boot with its toe forward.
	var legs := _begin()
	# Plate: steel thighs and greaves, steel shoes.
	var shin := metal if h.plate else trousers.darkened(0.06)
	var foot := metal.darkened(0.2) if h.plate else leather
	FloraMeshes._prism(legs, Vector3.ZERO, Vector3(0.0, -leg * 0.5, 0.0), 0.085, 0.07, 5, metal.darkened(0.08) if h.plate else trousers)
	FloraMeshes._prism(legs, Vector3(0.0, -leg * 0.5, 0.0), Vector3(0.0, -leg * 0.88, 0.0), 0.075 if h.plate else 0.07, 0.065 if h.plate else 0.06, 5, shin)
	FloraMeshes._prism(legs, Vector3(0.0, -leg * 0.88, 0.0), Vector3(0.0, -leg + 0.04, 0.0), 0.065, 0.07, 5, foot)
	FloraMeshes._blob(legs, Vector3(0.0, -leg + 0.045, -0.05), Vector3(0.065, 0.045, 0.12), foot, 208, 0.0)
	var hips: Array[Vector3] = [Vector3(-0.09, leg, 0.0), Vector3(0.09, leg, 0.0)]
	# Arms: sleeve, forearm, hand at (0, -arm, 0).
	var arm := shoulder_y - leg - 0.02
	var arm_l := _begin()
	var arm_r := _begin()
	# A mounted human with a weapon for on foot: a second right arm holding it.
	var arm_f: SurfaceTool = _begin() if h.foot_weapon != &"" else null
	for a in ([arm_l, arm_r, arm_f] if arm_f != null else [arm_l, arm_r]):
		FloraMeshes._prism(a, Vector3.ZERO, Vector3(0.0, -arm * 0.48, 0.0), 0.065, 0.055, 5, metal.darkened(0.08) if h.plate else tunic)
		var forearm := metal if h.plate else (metal.darkened(0.15) if h.mail else skin)
		FloraMeshes._prism(a, Vector3(0.0, -arm * 0.48, 0.0), Vector3(0.0, -arm * 0.9, 0.0), 0.055 if h.plate else 0.05, 0.045 if h.plate else 0.042, 5, forearm)
		FloraMeshes._blob(a, Vector3(0.0, -arm, 0.0), Vector3.ONE * 0.05, metal.darkened(0.2) if h.plate else skin, 209, 0.0)
	var hand := Vector3(0.0, -arm, 0.0)
	if h.shield:
		var at := Vector3(0.0, -arm * 0.7, -0.08)
		_disc(arm_l, at + Vector3(0.0, 0.0, 0.01), Vector3.FORWARD, 0.31, 9, metal.darkened(0.2))
		# A knight's shield shows its colours (the tabard's).
		_disc(arm_l, at, Vector3.FORWARD, 0.28, 9, tunic if h.plate else h.color_wood)
		FloraMeshes._blob(arm_l, at + Vector3(0.0, 0.0, -0.05), Vector3(0.07, 0.07, 0.04), metal, 210, 0.0)
	var shoulders: Array[Vector3] = [Vector3(-0.25, shoulder_y - 0.02, 0.0), Vector3(0.25, shoulder_y - 0.02, 0.0)]
	var out := {"hips": hips, "shoulders": shoulders, "hand": hand}
	if h.weapon == &"bow":
		# Its own mesh about the hand, so the view keeps it upright however
		# the arm turns (hanging or held out to shoot).
		var bow := _begin()
		_weapon(bow, h.weapon, Vector3.ZERO, metal, h.color_wood)
		out["bow"] = _end(bow)
	else:
		_weapon(arm_r, h.weapon, hand, metal, h.color_wood)
	if arm_f != null:
		_weapon(arm_f, h.foot_weapon, hand, metal, h.color_wood)
		out["arm_r_foot"] = _end(arm_f)
	out["body"] = _end(st)
	out["leg"] = _end(legs)
	out["arm_l"] = _end(arm_l)
	out["arm_r"] = _end(arm_r)
	return out


## The weapon in a hand at `hand` (arm frame): it points forward and a
## little down while the arm hangs, so a raised arm holds it over the head.
static func _weapon(st: SurfaceTool, weapon: StringName, hand: Vector3, metal: Color, wood: Color) -> void:
	var dir := Vector3(0.0, -0.25, -1.0).normalized()
	match weapon:
		&"spear":
			var shaft := Vector3(0.0, 0.05, -1.0).normalized()
			FloraMeshes._prism(st, hand - shaft * 0.7, hand + shaft * 1.5, 0.022, 0.02, 4, wood)
			FloraMeshes._prism(st, hand + shaft * 1.5, hand + shaft * 1.78, 0.045, 0.0, 4, metal)
		&"pitchfork":
			# A long wooden shaft held as a spear, a crossbar and three iron tines.
			var shaft := Vector3(0.0, 0.05, -1.0).normalized()
			FloraMeshes._prism(st, hand - shaft * 0.6, hand + shaft * 1.2, 0.022, 0.02, 4, wood)
			var bar := hand + shaft * 1.2
			FloraMeshes._prism(st, bar + Vector3(-0.12, 0.0, 0.0), bar + Vector3(0.12, 0.0, 0.0), 0.015, 0.015, 4, metal.darkened(0.3))
			for x in [-0.11, 0.0, 0.11]:
				FloraMeshes._prism(st, bar + Vector3(x, 0.0, 0.0), bar + Vector3(x, 0.0, 0.0) + shaft * 0.35, 0.012, 0.004, 3, metal.darkened(0.3))
		&"lance":
			# Held level from the hand: a thick butt, a cone guard over the
			# hand, a long tapering shaft and a steel point (3.65 m in all).
			var shaft := Vector3(0.0, 0.02, -1.0).normalized()
			FloraMeshes._prism(st, hand - shaft * 0.9, hand + shaft * 2.5, 0.035, 0.02, 5, wood)
			FloraMeshes._prism(st, hand + shaft * 0.1, hand + shaft * 0.42, 0.13, 0.03, 7, metal)
			FloraMeshes._prism(st, hand + shaft * 2.5, hand + shaft * 2.75, 0.035, 0.0, 4, metal)
		&"axe":
			FloraMeshes._prism(st, hand - dir * 0.08, hand + dir * 0.65, 0.025, 0.022, 4, wood)
			var head := hand + dir * 0.58
			FloraMeshes._prism(st, head + Vector3(0.0, 0.0, 0.0), head + Vector3(0.0, 0.18, 0.04), 0.06, 0.1, 4, metal)
		&"crossbow":
			# A stock pointing forward from the hand, a short bow across
			# its front end and the string drawn back to the nut.
			var stock := Vector3(0.0, 0.0, -1.0)
			FloraMeshes._prism(st, hand - stock * 0.2, hand + stock * 0.5, 0.03, 0.025, 4, wood)
			var front := hand + stock * 0.45
			FloraMeshes._prism(st, front + Vector3(-0.3, 0.0, 0.06), front, 0.018, 0.022, 4, metal.darkened(0.1))
			FloraMeshes._prism(st, front, front + Vector3(0.3, 0.0, 0.06), 0.022, 0.018, 4, metal.darkened(0.1))
			FloraMeshes._prism(st, front + Vector3(-0.3, 0.0, 0.06), hand + stock * 0.1, 0.004, 0.004, 3, Color(0.9, 0.88, 0.8))
			FloraMeshes._prism(st, hand + stock * 0.1, front + Vector3(0.3, 0.0, 0.06), 0.004, 0.004, 3, Color(0.9, 0.88, 0.8))
		&"bow":
			# A bow held upright by its grip (the middle of the stave, in the
			# hand); the limbs curve back toward the archer and the string
			# runs between their tips, 0.18 m behind the hand.
			var up := Vector3.UP
			var points: Array[Vector3] = []
			for i in 7:
				var a := lerpf(-1.0, 1.0, i / 6.0)
				points.append(hand + up * a * 0.65 + Vector3(0.0, 0.0, 0.18 * a * a))
			for i in 6:
				FloraMeshes._prism(st, points[i], points[i + 1], 0.02, 0.02, 4, wood)
			FloraMeshes._prism(st, points[0], points[6], 0.005, 0.005, 3, Color(0.9, 0.88, 0.8))
		_:
			FloraMeshes._prism(st, hand - dir * 0.1, hand + dir * 0.06, 0.025, 0.025, 4, wood.darkened(0.3))
			FloraMeshes._prism(st, hand + dir * 0.06 + Vector3(-0.1, 0.0, 0.0), hand + dir * 0.06 + Vector3(0.1, 0.0, 0.0), 0.022, 0.022, 4, metal.darkened(0.2))
			FloraMeshes._prism(st, hand + dir * 0.07, hand + dir * 0.85, 0.035, 0.008, 4, metal.lightened(0.15))


## A flat round plate (both faces) centred on `at`, facing `normal`.
static func _disc(st: SurfaceTool, at: Vector3, normal: Vector3, radius: float, sides: int, color: Color) -> void:
	var u := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := normal.cross(u)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var pa := at + (u * cos(a) + v * sin(a)) * radius
		var pb := at + (u * cos(b) + v * sin(b)) * radius
		FloraMeshes._tri(st, at, pa, pb, color)
		FloraMeshes._tri(st, at, pb, pa, color.darkened(0.1))


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	return st


static func _end(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	return st.commit()
