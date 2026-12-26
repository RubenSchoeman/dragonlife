class_name DragonMeshBuilder
extends RefCounted
## Builds the dragon's skinned low-poly mesh for a DragonRig: one surface,
## vertex colours, flat normals. A vertex follows one bone, or two at a leg
## joint. Use `build()` for a mesh or `build_arrays()` for the raw arrays.
## See docs/design/dragon.md, "Scales and closed legs".

const SIDES := 6
## Sides of a leg's tube.
const LEG_SIDES := 5

var _rig: DragonRig
var _def: DragonDef
## Parts torn off (a dead dragon): shape -> how many are gone.
var _missing := {}
var _verts := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()


## `missing`: parts torn off a dead dragon (shape -> how many, see
## PartRules.missing): horns and claws are left out, a lost scale is a bare
## patch on the flank.
static func build(rig: DragonRig, def: DragonDef, missing: Dictionary = {}) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, build_arrays(rig, def, missing))
	return mesh


## Mesh arrays (see Mesh.ArrayType): vertices, normals, colours, bones, weights.
static func build_arrays(rig: DragonRig, def: DragonDef, missing: Dictionary = {}) -> Array:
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
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b._verts
	arrays[Mesh.ARRAY_NORMAL] = b._normals
	arrays[Mesh.ARRAY_COLOR] = b._colors
	arrays[Mesh.ARRAY_BONES] = b._bones
	arrays[Mesh.ARRAY_WEIGHTS] = b._weights
	return arrays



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
		var ring := _leg_ring(stations[i][0], next - prev, stations[i][1] * signf(top.x), stations[i][2], v_prev)
		v_prev = ring[1]
		rings.append(ring[0])
	var skin := _def.color_body
	var colors := [skin, skin, skin.darkened(0.12), skin.darkened(0.25)]
	for i in stations.size() - 1:
		_band(rings[i], rings[i + 1], stations[i][0], stations[i + 1][0], stations[i][3], stations[i + 1][3], colors[i])
	# Top cap: a point up inside the body. Toe cap: a blunt point.
	_fan(rings[0], top + Vector3(0.0, 0.25, 0.0) * k + Vector3.UP * r * 0.3, stations[0][0], upper, skin)
	_fan(rings[rings.size() - 1], toe + Vector3(0.0, 0.0, -0.06) * k, ball, foot, colors[3])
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
	_prism(shoulder, elbow, r * 0.26, r * 0.19, 4, arm, fore, bone_color)
	_prism(elbow, wrist, r * 0.19, r * 0.13, 4, fore, hand, bone_color)
	_prism(wrist, tip, r * 0.13, r * 0.03, 4, hand, hand, bone_color)
	_spike(wrist, wrist + Vector3(side * 0.1, 0.1, -0.5) * _def.model_scale, r * 0.1, hand, _def.color_horn)

	# Membrane: trailing points behind the body, elbow, wrist and finger.
	var chord := _def.wing_length * 0.36
	var hips := _rig.position_of(&"hips")
	var body_edge := Vector3(side * r * 0.6, hips.y + r * 0.5, hips.z)
	var trail_elbow := elbow + Vector3(-side * 0.1, -0.05, 0.0) * _def.model_scale + Vector3(0.0, 0.0, chord * 0.95)
	var trail_wrist := wrist + Vector3(side * 0.1, -0.05, 0.0) * _def.model_scale + Vector3(0.0, 0.0, chord)
	var trail_finger := wrist.lerp(tip, 0.55) + Vector3(side * 0.2, -0.05, 0.0) * _def.model_scale + Vector3(0.0, 0.0, chord * 0.75)
	var c := _def.color_wing
	_tri2(shoulder, elbow, trail_elbow, arm, fore, arm, c)
	_tri2(shoulder, trail_elbow, body_edge, arm, arm, &"hips", c.darkened(0.1))
	_tri2(elbow, wrist, trail_wrist, fore, hand, fore, c.darkened(0.05))
	_tri2(elbow, trail_wrist, trail_elbow, fore, fore, arm, c.darkened(0.14))
	_tri2(wrist, tip, trail_finger, hand, hand, hand, c)
	_tri2(wrist, trail_finger, trail_wrist, hand, hand, fore, c.darkened(0.1))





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



## Edges of the triangles that follow only `bones` that border just one
## triangle: holes you could see through. Corners count as the same only at
## the same rest position with the same bones and weights, so a mesh with
## none stays closed in every pose. `vertices`: look at only the first so
## many.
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
