class_name DragonMeshBuilder
extends RefCounted
## Builds the dragon's skinned low-poly mesh for a DragonRig: one surface,
## vertex colours, flat normals. A vertex follows one bone, or two at a leg
## joint and under a scale. Scales come last in the arrays, so a second index
## array without them is the far detail level (one draw call either way).
## Use `build()` for a mesh or `build_arrays()` for the raw arrays.
## See docs/design/dragon.md, "Scales and closed legs".

const SIDES := 6
## Sides of a leg's tube.
const LEG_SIDES := 5
## Two sets of scales, both built: small ones drawn near, bigger ones at
## middle distance (the same surface; each detail level is an index array).
## Per set: scales across the back and flanks (over the tube's four upper
## faces) in one row (the next row has one fewer, half a scale round, so
## they stagger); how far a scale's tip stands off the body (share of the
## body's radius there); most rows on one spine segment (rows are rounded
## from the segment's length against a scale's width × SCALE_ROW_LENGTH);
## scales round a shin in one row, and rows on each shin.
const SCALES_NEAR := {"across": 8, "lift": 0.1, "rows": 4, "shin_across": 6, "shin_rows": 3}
const SCALES_MID := {"across": 6, "lift": 0.15, "rows": 3, "shin_across": 5, "shin_rows": 2}
## How long a row is against a scale's width, and how far a scale's tip
## reaches over the row behind it (share of a row: past the next row's
## roots, between its points).
const SCALE_ROW_LENGTH := 0.9
const SCALE_OVERLAP := 0.45
## A set of scales is dropped from about the distance where its lift is
## 1 / SCALE_LOD_FACTOR pixels: Godot switches at about key × viewport width
## / 1.5 metres, the key being this many times the lift (`mid_lod_key`,
## `scale_lod_key`). Measured at 1280 px wide (see docs/design/dragon.md).
const SCALE_LOD_FACTOR := 0.64
## The same for the near level's small scales: lower, so they give way to
## the bigger ones nearer (an adult's at about 20 m at 1280 px) and the
## middle level lasts (to about 40 m).
const NEAR_LOD_FACTOR := 0.4
## Whether new dragon meshes get scales (console `scales on|off`).
static var scales_enabled := true

var _rig: DragonRig
var _def: DragonDef
## Parts torn off (a dead dragon): shape -> how many are gone.
var _missing := {}
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
## Spine rings and their stations, and each leg's rings, kept for the scales.
var _spine_rings: Array = []
var _spine_stations: Array = []
## Leg -> [rings, stations] of its tube.
var _leg_tubes := {}


## `missing`: parts torn off a dead dragon (shape -> how many, see
## PartRules.missing): horns and claws are left out, a lost scale is a bare
## patch on the flank.
static func build(rig: DragonRig, def: DragonDef, missing: Dictionary = {}, scales: bool = scales_enabled) -> ArrayMesh:
	var parts := build_parts(rig, def, missing, scales)
	var arrays: Array = parts["arrays"]
	var plain: int = parts["plain_vertices"]
	var mid: int = parts["mid_vertices"]
	var total: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var lods := {}
	if plain < total:
		# Vertices: skin, middle scales, near scales. Near: skin and near
		# scales; middle: skin and middle scales; far: the skin alone.
		var all := PackedInt32Array()
		all.resize(total)
		for i in total:
			all[i] = i
		arrays[Mesh.ARRAY_INDEX] = all.slice(0, plain) + all.slice(mid)
		lods[mid_lod_key(def)] = all.slice(0, mid)
		lods[scale_lod_key(def)] = all.slice(0, plain)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	return mesh


## Mesh arrays (see Mesh.ArrayType): vertices, normals, colours, bones, weights.
static func build_arrays(rig: DragonRig, def: DragonDef, missing: Dictionary = {}, scales: bool = scales_enabled) -> Array:
	return build_parts(rig, def, missing, scales)["arrays"]


## The eyes alone, skinned to the head bone like the body (DragonModel
## draws them with a material that glows in the dark).
static func build_eyes(rig: DragonRig, def: DragonDef) -> ArrayMesh:
	var b := DragonMeshBuilder.new()
	b._rig = rig
	b._def = def
	b._eyes()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b._verts
	arrays[Mesh.ARRAY_NORMAL] = b._normals
	arrays[Mesh.ARRAY_COLOR] = b._colors
	arrays[Mesh.ARRAY_BONES] = b._bones
	arrays[Mesh.ARRAY_WEIGHTS] = b._weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## {"arrays": mesh arrays, "plain_vertices": how many vertices come before
## the scales (all of them without scales), "mid_vertices": how many before
## the near scales (the skin and the middle scales)}.
static func build_parts(rig: DragonRig, def: DragonDef, missing: Dictionary = {}, scales: bool = scales_enabled) -> Dictionary:
	var b := DragonMeshBuilder.new()
	b._rig = rig
	b._def = def
	b._missing = missing
	b._spine()
	b._head_details()
	for i in DragonRig.LEGS.size():
		b._leg(DragonRig.LEGS[i], i >= int(missing.get(&"claw", 0)))
	b._bare_patches(int(missing.get(&"scale", 0)))
	b._wing(&"l", -1.0)
	b._wing(&"r", 1.0)
	var plain := b._verts.size()
	if scales:
		b._scales(SCALES_MID)
	var mid := b._verts.size()
	if scales:
		b._scales(SCALES_NEAR)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b._verts
	arrays[Mesh.ARRAY_NORMAL] = b._normals
	arrays[Mesh.ARRAY_COLOR] = b._colors
	arrays[Mesh.ARRAY_BONES] = b._bones
	arrays[Mesh.ARRAY_WEIGHTS] = b._weights
	return {"arrays": arrays, "plain_vertices": plain, "mid_vertices": mid}


## The LOD key of the far level (Godot: the size in model units that, once
## under the LOD threshold of a pixel on screen, lets it drop the scales):
## the middle scales' lift on the body, times SCALE_LOD_FACTOR. Smaller
## dragons drop them nearer.
static func scale_lod_key(def: DragonDef) -> float:
	return def.body_radius * float(SCALES_MID["lift"]) * SCALE_LOD_FACTOR


## The LOD key of the middle level (the small near scales give way to the
## bigger middle ones).
static func mid_lod_key(def: DragonDef) -> float:
	return def.body_radius * float(SCALES_NEAR["lift"]) * NEAR_LOD_FACTOR


## Tube from tail tip to snout, with a ridge of spikes along the back.
func _spine() -> void:
	var rig := _rig
	var r := _def.body_radius
	# Each station: [centre, half width, half height, bone].
	var stations: Array = []
	for i in range(DragonRig.TAIL_BONES, 0, -1):
		var bone := StringName("tail%d" % i)
		var t := float(i - 1) / (DragonRig.TAIL_BONES - 1)
		stations.append([rig.position_of(bone), lerpf(r * 0.62, r * 0.14, t), lerpf(r * 0.62, r * 0.14, t), bone])
	var hips := rig.position_of(&"hips")
	var chest := rig.position_of(&"chest")
	stations.append([hips, r * 0.92, r * 0.9, &"hips"])
	stations.append([hips.lerp(chest, 0.5) + Vector3(0.0, -0.05, 0.0) * _def.model_scale, r * 1.05, r * 1.0, &"hips"])
	stations.append([chest, r, r * 1.08, &"chest"])
	var neck_radius := [0.62, 0.48, 0.42]
	for i in DragonRig.NECK_BONES:
		var bone := StringName("neck%d" % (i + 1))
		stations.append([rig.position_of(bone), r * neck_radius[i], r * neck_radius[i] * 1.1, bone])
	var head := rig.position_of(&"head")
	var tip: Vector3 = rig.points[&"head_tip"]
	stations.append([head, r * 0.46, r * 0.42, &"head"])
	stations.append([head.lerp(tip, 0.32) + Vector3(0.0, 0.05, 0.0) * _def.model_scale, r * 0.52, r * 0.44, &"head"])
	stations.append([head.lerp(tip, 0.72) + Vector3(0.0, 0.04, 0.0) * _def.model_scale, r * 0.32, r * 0.24, &"head"])

	var rings: Array = []
	for i in stations.size():
		var prev: Vector3 = stations[maxi(i - 1, 0)][0]
		var next: Vector3 = stations[mini(i + 1, stations.size() - 1)][0]
		rings.append(_ring(stations[i][0], next - prev, stations[i][1], stations[i][2]))
	for i in stations.size() - 1:
		_tube(rings[i], rings[i + 1], stations[i][0], stations[i + 1][0], stations[i][3], stations[i + 1][3])
	_spine_rings = rings
	_spine_stations = stations
	var first: Array = stations[0]
	var last: Array = stations[stations.size() - 1]
	_cap(rings[0], rig.points[&"tail_tip"], first[0], first[3])
	_cap(rings[rings.size() - 1], tip, last[0], last[3])

	# Back ridge: one upright triangle between stations, tail to neck.
	for i in range(1, stations.size() - 4):
		var a: Vector3 = stations[i][0] + _up_of(rings[i]) * stations[i][2] * 0.95
		var b: Vector3 = stations[i + 1][0] + _up_of(rings[i + 1]) * stations[i + 1][2] * 0.95
		if _def.ridge_height <= 0.0:
			break
		var size := minf(a.distance_to(b) * 0.45, _def.ridge_height)
		var peak := a.lerp(b, 0.6) + (_up_of(rings[i]) + _up_of(rings[i + 1])).normalized() * size
		_tri2(a, b, peak, stations[i][3], stations[i + 1][3], stations[i + 1][3], _def.color_horn)
	_tail_tip(stations[0][0], rig.points[&"tail_tip"], first[3])


## The shape at the end of the tail (`DragonDef.tail_tip`).
func _tail_tip(last: Vector3, tip: Vector3, bone: StringName) -> void:
	var r := _def.body_radius
	var back := (tip - last).normalized()
	var side := Vector3.RIGHT
	var up := back.cross(side).normalized()
	match _def.tail_tip:
		&"spade":
			# Flat arrowhead lying across the tail.
			var base := last.lerp(tip, 0.4)
			var point := tip + back * r * 0.7
			for s: float in [-1.0, 1.0]:
				var wing := base + side * s * r * 0.55 + back * r * 0.1
				_tri2(base, wing, point, bone, bone, bone, _def.color_horn)
		&"fin":
			# Upright fin above and below the tip.
			var base := last.lerp(tip, 0.1)
			_tri2(base, tip + back * r * 0.5, tip + up * r * 1.1 - back * r * 0.1, bone, bone, bone, _def.color_wing)
			_tri2(base, tip + back * r * 0.5, tip - up * r * 0.7 - back * r * 0.1, bone, bone, bone, _def.color_wing.darkened(0.1))
		&"club":
			_prism(last.lerp(tip, 0.55), tip + back * r * 0.45, r * 0.42, r * 0.2, 5, bone, bone, _def.color_horn.darkened(0.2))
		&"spikes":
			var base := last.lerp(tip, 0.6)
			for s: float in [-1.0, 1.0]:
				_spike(base, base + (side * s * 0.8 + up * 0.5 + back * 0.3).normalized() * r * 0.8, r * 0.1, bone, _def.color_horn)
			_spike(base, base + (up + back * 0.4).normalized() * r * 0.8, r * 0.1, bone, _def.color_horn)


func _head_details() -> void:
	var head := _rig.position_of(&"head")
	var tip: Vector3 = _rig.points[&"head_tip"]
	var r := _def.body_radius
	var k := _def.model_scale
	var jaw := _rig.position_of(&"jaw")
	_prism(jaw + Vector3(0.0, -0.06, 0.1) * k, tip + Vector3(0.0, -0.1, 0.08) * k, r * 0.3, r * 0.12, 4, &"jaw", &"jaw", _def.color_belly)
	var horns_gone := int(_missing.get(&"horn", 0))
	for side: float in [-1.0, 1.0]:
		var base := head + Vector3(side * r * 0.3, r * 0.34, 0.05 * k)
		# The right horn goes first (the side that lies up on a dead dragon).
		if _def.horn_length > 0.0 and horns_gone < (1 if side > 0.0 else 2):
			var rise := _def.horn_rise
			var dir := Vector3(side * 0.21, lerpf(0.55, 0.97, rise), lerpf(0.81, 0.15, rise)).normalized()
			_spike(base, base + dir * _def.horn_length, r * 0.16 * clampf(_def.horn_length / 0.78, 0.8, 1.5), &"head", _def.color_horn)
		if _def.head_fins:
			# Swept-back fin behind each cheek.
			var cheek := head + Vector3(side * r * 0.42, 0.0, 0.1 * k)
			_tri2(cheek, cheek + Vector3(side * 0.5, 0.25, 0.55) * k, cheek + Vector3(side * 0.15, -0.15, 0.6) * k, &"head", &"head", &"head", _def.color_wing)


## The two eyes: small spikes on the head, a mesh of their own
## (`build_eyes`) so they can glow in the dark.
func _eyes() -> void:
	var head := _rig.position_of(&"head")
	var tip: Vector3 = _rig.points[&"head_tip"]
	var r := _def.body_radius
	var k := _def.model_scale
	for side: float in [-1.0, 1.0]:
		var eye := head.lerp(tip, 0.36) + Vector3(side * r * 0.47, r * 0.2, 0.0)
		_spike(eye, eye + Vector3(side * 0.07, 0.02, 0.0) * k, 0.085 * k, &"head", _def.color_eye)


## Where scales were torn off: dark bare patches on the right flank (the
## side that lies up on a dead dragon), in two rows from hips to chest.
func _bare_patches(count: int) -> void:
	var hips := _rig.position_of(&"hips")
	var chest := _rig.position_of(&"chest")
	var r := _def.body_radius
	var flesh := Color(0.42, 0.1, 0.1)
	for i in mini(count, 8):
		var t := (float(i / 2) + 0.5) / 4.0
		var low := i % 2 == 1
		var bulge := 1.0 - absf(2.0 * t - 1.0)
		var at := hips.lerp(chest, t) + Vector3(r * lerpf(0.96, 1.07, bulge) * (0.93 if low else 1.0), r * (-0.3 if low else 0.22), 0.0)
		var h := r * 0.24
		var bone := &"hips" if t < 0.5 else &"chest"
		var up := Vector3(-0.2 if not low else 0.25, 1.0, 0.0).normalized() * h
		var along := Vector3(0.0, 0.0, h * 1.2)
		_tri2(at - along, at + up, at + along, bone, bone, bone, flesh)
		_tri2(at - along, at + along, at - up, bone, bone, bone, flesh.darkened(0.15))


## One closed tube per leg: thigh, knee, shin, ankle, foot, toe. Rings are
## shared between segments, and the knee and ankle rings follow both bones
## by half, so the leg bends without a gap in every pose; both ends are
## capped. (Separate open prisms let you see into the leg at the joints.)
func _leg(leg: StringName, clawed: bool = true) -> void:
	var upper := StringName("leg_%s_upper" % leg)
	var lower := StringName("leg_%s_lower" % leg)
	var foot := StringName("leg_%s_foot" % leg)
	var top := _rig.position_of(upper)
	var knee := _rig.position_of(lower)
	var ankle := _rig.position_of(foot)
	var toe: Vector3 = _rig.points[StringName("leg_%s_toe" % leg)]
	var r := _def.body_radius
	var k := _def.model_scale
	var ball := ankle.lerp(toe, 0.62) + Vector3(0.0, 0.02, 0.0) * k
	# Each station: [centre, half width, half height, bone spec].
	var stations: Array = [
		[top + Vector3(0.0, 0.25, 0.0) * k, r * 0.46, r * 0.42, upper],
		[knee, r * 0.31, r * 0.3, [upper, lower, 0.5]],
		[ankle, r * 0.23, r * 0.22, [lower, foot, 0.5]],
		[ball, r * 0.25, r * 0.13, foot],
	]
	var rings: Array = []
	var v_prev := Vector3.ZERO
	for i in stations.size():
		var prev: Vector3 = stations[maxi(i - 1, 0)][0]
		var next: Vector3 = stations[mini(i + 1, stations.size() - 1)][0]
		var here: Vector3 = stations[i][0]
		# A joint ring lies across the average of the bone coming in and the
		# bone going out (not the chord from the station before to the one
		# after): at the hind heel's sharp V the chord tilted the ring so the
		# shin and foot both left it forward, and from behind you saw into
		# the leg through its open back.
		var along := (here - prev).normalized() + (next - here).normalized()
		if along.length_squared() < 0.0001:
			along = next - prev
		var ring := _leg_ring(here, along, stations[i][1] * signf(top.x), stations[i][2], v_prev)
		v_prev = ring[1]
		rings.append(ring[0])
	var skin := _def.color_body
	var colors := [skin, skin, skin.darkened(0.12), skin.darkened(0.25)]
	for i in stations.size() - 1:
		_band(rings[i], rings[i + 1], stations[i][0], stations[i + 1][0], stations[i][3], stations[i + 1][3], colors[i])
	# Top cap: a point up and in towards the body's middle, so the thigh
	# goes into the flank instead of standing out of it. Toe cap: blunt.
	_fan(rings[0], Vector3(top.x * 0.2, top.y + 0.25 * k + r * 0.4, top.z), stations[0][0], upper, skin)
	_fan(rings[rings.size() - 1], toe + Vector3(0.0, 0.0, -0.06) * k, ball, foot, colors[3])
	_leg_tubes[leg] = [rings, stations]
	if clawed:
		_spike(toe + Vector3(0.0, 0.06, 0.04) * k, toe + Vector3(0.0, -0.01, -r * 0.42), r * 0.1, foot, _def.color_horn)


## A ring of LEG_SIDES points round `center` across `along`, and the up-ish
## axis it used (a negative `half_width` mirrors it, for the left legs). `v_prev`: that axis on the ring before, so the rings never
## flip round as the leg turns from down to forward at the foot.
func _leg_ring(center: Vector3, along: Vector3, half_width: float, half_height: float, v_prev: Vector3) -> Array:
	var u := Vector3.RIGHT
	var v := along.normalized().cross(u).normalized()
	if v_prev != Vector3.ZERO and v.dot(v_prev) < 0.0:
		v = -v
	var out := PackedVector3Array()
	for i in LEG_SIDES:
		var a := TAU * (i + 0.5) / LEG_SIDES
		out.append(center + u * cos(a) * half_width + v * sin(a) * half_height)
	return [out, v]


## Joins two rings of any (equal) size; each side's corners follow its bone spec.
func _band(a: PackedVector3Array, b: PackedVector3Array, ca: Vector3, cb: Vector3, bone_a: Variant, bone_b: Variant, color: Color) -> void:
	var inside := ca.lerp(cb, 0.5)
	var n := a.size()
	for i in n:
		var j := (i + 1) % n
		var shade := color.darkened(0.07 * (i % 2))
		_tri(a[i], a[j], b[j], bone_a, bone_a, bone_b, shade, inside)
		_tri(a[i], b[j], b[i], bone_a, bone_b, bone_b, shade.darkened(0.03), inside)


## Closes a ring to a point; `center` lies inside.
func _fan(ring: PackedVector3Array, point: Vector3, center: Vector3, bone: Variant, color: Color) -> void:
	var n := ring.size()
	for i in n:
		_tri(ring[i], ring[(i + 1) % n], point, bone, bone, bone, color.darkened(0.06 * (i % 2)), center.lerp(point, 0.3))


func _wing(tag: StringName, side: float) -> void:
	var arm := StringName("wing_%s_arm" % tag)
	var fore := StringName("wing_%s_fore" % tag)
	var hand := StringName("wing_%s_hand" % tag)
	var shoulder := _rig.position_of(arm)
	var elbow := _rig.position_of(fore)
	var wrist := _rig.position_of(hand)
	var tip: Vector3 = _rig.points[StringName("wing_%s_tip" % tag)]
	var r := _def.body_radius
	var bone_color := _def.color_body.darkened(0.15)
	var radii := WingFold.BONE_RADII
	_prism(shoulder, elbow, r * radii[0], r * radii[1], 4, arm, fore, bone_color)
	_prism(elbow, wrist, r * radii[1], r * radii[2], 4, fore, hand, bone_color)
	_prism(wrist, tip, r * radii[2], r * radii[3], 4, hand, hand, bone_color)
	# The wrist claw points back along the forearm, a little to the leading
	# edge: forward when the wing is folded, not up.
	var claw := ((wrist - tip).normalized() * 0.8 + Vector3.FORWARD * 0.2).normalized()
	_spike(wrist, wrist + claw * 0.5 * _def.model_scale, r * 0.1, hand, _def.color_horn)

	# Membrane: trailing points behind the body, elbow, wrist and finger
	# (the last three on bones of their own, drawn in when the wing folds).
	var hips := _rig.position_of(&"hips")
	var body_edge := Vector3(side * r * 0.6, hips.y + r * 0.5, hips.z)
	var te := StringName("wing_%s_trail_e" % tag)
	var tw := StringName("wing_%s_trail_w" % tag)
	var tf := StringName("wing_%s_trail_f" % tag)
	var trail_elbow := _rig.position_of(te)
	var trail_wrist := _rig.position_of(tw)
	var trail_finger := _rig.position_of(tf)
	var c := _def.color_wing
	_tri2(shoulder, elbow, trail_elbow, arm, fore, te, c)
	_tri2(shoulder, trail_elbow, body_edge, arm, te, &"hips", c.darkened(0.1))
	_tri2(elbow, wrist, trail_wrist, fore, hand, tw, c.darkened(0.05))
	_tri2(elbow, trail_wrist, trail_elbow, fore, tw, te, c.darkened(0.14))
	_tri2(wrist, tip, trail_finger, hand, hand, tf, c)
	_tri2(wrist, trail_finger, trail_wrist, hand, tf, tw, c.darkened(0.1))

## Scales: staggered rows of pointed reptile scales over the back, flanks,
## neck and tail (points to the tail), and round each shin (points to the
## foot). One flat triangle each: the base on the skin, the point lifted off
## it and shaded, reaching between the points of the row behind. Built last
## (the far detail level leaves them out). `set`: SCALES_NEAR or SCALES_MID.
func _scales(set: Dictionary) -> void:
	var across_n: int = set["across"]
	var lift: float = set["lift"]
	var head := _spine_stations.size() - 3  # the head station: no scales on the head
	var row := 0
	for i in range(head - 1, -1, -1):
		# From the neck back to the tail tip; a scale's root is on the
		# head side of its segment (ring i + 1), its tip towards ring i.
		var a: PackedVector3Array = _spine_rings[i + 1]
		var b: PackedVector3Array = _spine_rings[i]
		var ca: Vector3 = _spine_stations[i + 1][0]
		var cb: Vector3 = _spine_stations[i][0]
		var strip_a := PackedVector3Array([a[5], a[0], a[1], a[2], a[3]])
		var strip_b := PackedVector3Array([b[5], b[0], b[1], b[2], b[3]])
		var width := a[0].distance_to(a[1]) * 4.0 / across_n
		var rows := clampi(roundi(ca.distance_to(cb) / (width * SCALE_ROW_LENGTH)), 1, int(set["rows"]))
		for j in rows:
			var across := across_n if row % 2 == 0 else across_n - 1
			var t0 := float(j) / rows
			var t1 := minf(float(j + 1 + SCALE_OVERLAP) / rows, 1.0)
			var shade := _def.color_body.darkened(0.08 if row % 2 == 0 else 0.0)
			for n in across:
				# Across the strip 0..4, centred on the back's middle (2).
				var u := 2.0 + (float(n) - (across - 1) * 0.5) * 4.0 / across_n
				var color := shade.lerp(_def.color_wing, 0.22) if absf(u - 2.0) < 3.0 / across_n else shade
				_scale(strip_a, strip_b, ca, cb, _spine_stations[i + 1][3], _spine_stations[i][3], u, 4.0 / across_n, t0, t1, color, lift)
			row += 1
	for leg: StringName in _leg_tubes:
		var rings: Array = _leg_tubes[leg][0]
		var stations: Array = _leg_tubes[leg][1]
		# Shin: knee ring (1) to ankle ring (2), one row round the leg.
		var ring_a: PackedVector3Array = rings[1]
		var ring_b: PackedVector3Array = rings[2]
		var closed_a := ring_a.duplicate()
		closed_a.append_array([ring_a[0], ring_a[1]])
		var closed_b := ring_b.duplicate()
		closed_b.append_array([ring_b[0], ring_b[1]])
		# Staggered rows round the leg (the ring wraps round once more).
		var shin_rows: int = set["shin_rows"]
		var w := float(LEG_SIDES) / int(set["shin_across"])
		var row_len := 0.92 / shin_rows
		for r in shin_rows:
			var t0 := 0.04 + r * row_len
			var t1 := minf(t0 + row_len * (1.0 + SCALE_OVERLAP), 0.98)
			for n in int(set["shin_across"]):
				_scale(closed_a, closed_b, stations[1][0], stations[2][0], stations[1][3], stations[2][3],
						(n + 0.5 + (r % 2) * 0.5) * w, w, t0, t1, _def.color_body.darkened(0.04 + 0.06 * (r % 2)), lift)


## One scale on the strip of faces between the point rows `a` (t = 0) and
## `b` (t = 1): centred `u` across (in faces), `w` faces wide, from `t0` to
## `t1`. Its corners blend the two rings' bones by how far along they lie.
func _scale(a: PackedVector3Array, b: PackedVector3Array, ca: Vector3, cb: Vector3, bone_a: Variant, bone_b: Variant,
		u: float, w: float, t0: float, t1: float, color: Color, lift_share: float) -> void:
	var c0 := ca.lerp(cb, t0)
	var c1 := ca.lerp(cb, t1)
	var left := _strip_point(a, b, u - w * 0.5, t0)
	var right := _strip_point(a, b, u + w * 0.5, t0)
	var tip := _strip_point(a, b, u, t1)
	var lift := _strip_point(a, b, u, t0).distance_to(c0) * lift_share
	# The base just off the skin (no flicker), the point well up.
	left += (left - c0).normalized() * lift * 0.1
	right += (right - c0).normalized() * lift * 0.1
	tip += (tip - c1).normalized() * lift
	var spec0: Variant = _blend(bone_a, bone_b, t0)
	var spec1: Variant = _blend(bone_a, bone_b, t1)
	_tri_colors(left, right, tip, spec0, spec0, spec1, [color, color.darkened(0.08), color.darkened(0.35)], c0.lerp(c1, 0.5))


## The point `u` faces across (0 = the first point of the rows) and `t` of
## the way from row `a` to row `b`.
func _strip_point(a: PackedVector3Array, b: PackedVector3Array, u: float, t: float) -> Vector3:
	var f := clampi(floori(u), 0, a.size() - 2)
	var s := u - f
	return a[f].lerp(a[f + 1], s).lerp(b[f].lerp(b[f + 1], s), t)


## The bone spec `t` of the way from spec `a` to spec `b` (two single bones,
## or a single bone and a half-and-half joint: the nearer bones win).
func _blend(a: Variant, b: Variant, t: float) -> Variant:
	if a is StringName and b is StringName:
		return a if a == b else [a, b, t]
	return a if t < 0.5 else b


## Ring of SIDES points around `center`, across the direction `along`.
func _ring(center: Vector3, along: Vector3, half_width: float, half_height: float) -> PackedVector3Array:
	var u := Vector3.RIGHT
	var v := along.normalized().cross(u).normalized()
	if v.y < 0.0:
		v = -v
	var out := PackedVector3Array()
	for i in SIDES:
		var a := TAU * (i + 0.5) / SIDES
		out.append(center + u * cos(a) * half_width + v * sin(a) * half_height)
	return out


## Up direction of a ring made by `_ring` (points 1 and 4 are top and bottom).
func _up_of(ring: PackedVector3Array) -> Vector3:
	return (ring[1] - ring[4]).normalized()


## Joins two spine rings. Lower faces get the belly colour.
func _tube(a: PackedVector3Array, b: PackedVector3Array, ca: Vector3, cb: Vector3, bone_a: StringName, bone_b: StringName) -> void:
	var inside := ca.lerp(cb, 0.5)
	for i in SIDES:
		var j := (i + 1) % SIDES
		var color := _def.color_belly if i == 3 or i == 4 else _def.color_body
		if i == 0 or i == 2:
			color = color.darkened(0.1)
		elif i == 5:
			color = color.darkened(0.18)
		_tri(a[i], a[j], b[j], bone_a, bone_a, bone_b, color, inside)
		_tri(a[i], b[j], b[i], bone_a, bone_b, bone_b, color.darkened(0.04), inside)


## Closes a spine ring to a point.
func _cap(ring: PackedVector3Array, point: Vector3, center: Vector3, bone: StringName) -> void:
	for i in SIDES:
		var j := (i + 1) % SIDES
		var color := _def.color_belly if i == 3 or i == 4 else _def.color_body
		_tri(ring[i], ring[j], point, bone, bone, bone, color.darkened(0.05 * (i % 2)), center)


## Tapered tube; the `from` end follows `bone_from`, the `to` end `bone_to`.
func _prism(from: Vector3, to: Vector3, r_from: float, r_to: float, sides: int, bone_from: StringName, bone_to: StringName, color: Color) -> void:
	var axis := (to - from).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
	var v := axis.cross(u)
	var inside := from.lerp(to, 0.5)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var da := u * cos(a) + v * sin(a)
		var db := u * cos(b) + v * sin(b)
		var shade := color.darkened(0.08 * (i % 2))
		_tri(from + da * r_from, to + da * r_to, to + db * r_to, bone_from, bone_to, bone_to, shade, inside)
		_tri(from + da * r_from, to + db * r_to, from + db * r_from, bone_from, bone_to, bone_from, shade, inside)
	# Closed ends, so no prism can be seen into.
	var end_from := from + (u * cos(0.0) + v * sin(0.0)) * r_from
	var end_to := to + (u * cos(0.0) + v * sin(0.0)) * r_to
	for i in range(1, sides - 1):
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		_tri(end_from, from + (u * cos(a) + v * sin(a)) * r_from, from + (u * cos(b) + v * sin(b)) * r_from,
				bone_from, bone_from, bone_from, color.darkened(0.1), inside)
		_tri(end_to, to + (u * cos(a) + v * sin(a)) * r_to, to + (u * cos(b) + v * sin(b)) * r_to,
				bone_to, bone_to, bone_to, color.darkened(0.1), inside)


## Three-sided spike from `base` to `tip`.
func _spike(base: Vector3, tip: Vector3, radius: float, bone: StringName, color: Color) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
	var v := axis.cross(u)
	var corners: Array[Vector3] = []
	for i in 3:
		corners.append(base + (u * cos(TAU * i / 3.0) + v * sin(TAU * i / 3.0)) * radius)
	for i in 3:
		_tri(corners[i], corners[(i + 1) % 3], tip, bone, bone, bone, color.darkened(0.1 * i), base)
	# The base, so a spike is closed too.
	_tri(corners[0], corners[1], corners[2], bone, bone, bone, color.darkened(0.2), tip)


## One triangle facing away from the point `inside`.
## A bone spec is a bone name, or [bone a, bone b, weight of b].
func _tri(a: Vector3, b: Vector3, c: Vector3, bone_a: Variant, bone_b: Variant, bone_c: Variant, color: Color, inside: Vector3) -> void:
	# Godot front faces are clockwise; this normal points at the viewer of one.
	var normal := (c - a).cross(b - a)
	if normal.dot((a + b + c) / 3.0 - inside) < 0.0:
		_push(a, c, b, bone_a, bone_c, bone_b, color, -normal)
	else:
		_push(a, b, c, bone_a, bone_b, bone_c, color, normal)


## Like `_tri`, with a colour for each corner (a scale's shaded point).
func _tri_colors(a: Vector3, b: Vector3, c: Vector3, bone_a: Variant, bone_b: Variant, bone_c: Variant, colors: Array, inside: Vector3) -> void:
	var normal := (c - a).cross(b - a)
	if normal.dot((a + b + c) / 3.0 - inside) < 0.0:
		_push(a, c, b, bone_a, bone_c, bone_b, colors[0], -normal, [colors[0], colors[2], colors[1]])
	else:
		_push(a, b, c, bone_a, bone_b, bone_c, colors[0], normal, colors)


## A thin triangle visible from both sides (wing membrane, back ridge).
func _tri2(a: Vector3, b: Vector3, c: Vector3, bone_a: Variant, bone_b: Variant, bone_c: Variant, color: Color) -> void:
	var normal := (c - a).cross(b - a)
	_push(a, b, c, bone_a, bone_b, bone_c, color, normal)
	_push(a, c, b, bone_a, bone_c, bone_b, color.darkened(0.12), -normal)


func _push(a: Vector3, b: Vector3, c: Vector3, bone_a: Variant, bone_b: Variant, bone_c: Variant, color: Color, normal: Vector3, corner_colors: Array = []) -> void:
	var n := normal.normalized()
	var points: Array[Vector3] = [a, b, c]
	var bones: Array = [bone_a, bone_b, bone_c]
	for i in 3:
		_verts.append(points[i])
		_normals.append(n)
		_colors.append(color if corner_colors.is_empty() else corner_colors[i])
		var spec: Variant = bones[i]
		if spec is Array:
			var w: float = spec[2]
			if w <= 0.0 or spec[0] == spec[1]:
				spec = spec[0]
			elif w >= 1.0:
				spec = spec[1]
		if spec is Array:
			_bones.append_array(PackedInt32Array([_rig.index(spec[0]), _rig.index(spec[1]), 0, 0]))
			_weights.append_array(PackedFloat32Array([1.0 - float(spec[2]), float(spec[2]), 0.0, 0.0]))
		else:
			_bones.append_array(PackedInt32Array([_rig.index(spec), 0, 0, 0]))
			_weights.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))


## Indices of every leg bone of `rig`.
static func leg_bones(rig: DragonRig) -> PackedInt32Array:
	var out := PackedInt32Array()
	for leg in DragonRig.LEGS:
		for part: String in ["upper", "lower", "foot"]:
			out.append(rig.index(StringName("leg_%s_%s" % [leg, part])))
	return out


## How many triangles of `build_parts`'s result are near scales (drawn near
## only; `mid_scale_triangles` for the middle level's).
static func scale_triangles(parts: Dictionary) -> int:
	var total: int = (parts["arrays"][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return (total - int(parts["mid_vertices"])) / 3


static func mid_scale_triangles(parts: Dictionary) -> int:
	return (int(parts["mid_vertices"]) - int(parts["plain_vertices"])) / 3


## Edges of the triangles that follow only `bones` that border just one
## triangle: holes you could see through. Corners count as the same only at
## the same rest position with the same bones and weights, so a mesh with
## none stays closed in every pose. `vertices`: look at only the first so
## many (the skin under the scales, which are open triangles on top of it).
static func open_edges(arrays: Array, bones: PackedInt32Array, vertices: int = -1) -> int:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices >= 0:
		verts = verts.slice(0, vertices)
	var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var vw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var count := {}
	for t in range(0, verts.size(), 3):
		var keys: Array[String] = []
		var inside := true
		for i in 3:
			var v := t + i
			if not bones.has(vb[v * 4]):
				inside = false
				break
			var p := verts[v].snappedf(0.0001)
			keys.append("%s|%d:%.3f|%d:%.3f" % [p, vb[v * 4], vw[v * 4], vb[v * 4 + 1], vw[v * 4 + 1]])
		if not inside:
			continue
		for i in 3:
			var a := keys[i]
			var b := keys[(i + 1) % 3]
			var edge := a + "~" + b if a < b else b + "~" + a
			count[edge] = int(count.get(edge, 0)) + 1
	var open := 0
	for e: String in count:
		if int(count[e]) % 2 == 1:
			open += 1
	return open
