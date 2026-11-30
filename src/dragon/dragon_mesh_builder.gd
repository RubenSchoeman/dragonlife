class_name DragonMeshBuilder
extends RefCounted
## Builds the dragon's skinned low-poly mesh for a DragonRig: one surface,
## vertex colours, flat normals. Every vertex follows exactly one bone.
## Use `build()` for a mesh or `build_arrays()` for the raw arrays.

const SIDES := 6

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
	if def.detail > 0:
		return DragonDetailBuilder.build_detail(rig, def, missing)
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
	_quills(stations, rings)
	_tail_tip(stations[0][0], rig.points[&"tail_tip"], first[3])


## Angles (rad from straight up) of the quill rows, by `DragonDef.quill_rows`.
const QUILL_ROWS := {1: [0.0], 3: [0.0, 0.85], 5: [0.0, 0.7, 1.3]}
## How far a quill leans back (0 = straight out).
const QUILL_LEAN := 0.75


## Rows of quills along the back and flanks (`DragonDef.quill_length`), from
## the tail to the back of the head: two rings of them between every two
## spine stations, the rows taking turns so they stand staggered. A quill is
## as long as the body is thick there.
func _quills(stations: Array, rings: Array) -> void:
	if _def.quill_length <= 0.0:
		return
	var r := _def.body_radius
	var angles: Array = QUILL_ROWS.get(_def.quill_rows, QUILL_ROWS[3])
	for i in stations.size() - 3:
		var back := ((stations[i][0] as Vector3) - (stations[i + 1][0] as Vector3)).normalized()
		for half in 2:
			var t := 0.25 + 0.5 * half
			var center := (stations[i][0] as Vector3).lerp(stations[i + 1][0], t)
			var half_w := lerpf(stations[i][1], stations[i + 1][1], t)
			var half_h := lerpf(stations[i][2], stations[i + 1][2], t)
			var up := _up_of(rings[i]).lerp(_up_of(rings[i + 1]), t).normalized()
			var bone: StringName = stations[i][3] if half == 0 else stations[i + 1][3]
			var length := _def.quill_length * clampf(half_h / r, 0.5, 1.0)
			for row in angles.size():
				# The middle row and the low row on one ring, the row between on the next.
				if row % 2 != half:
					continue
				for side: float in ([1.0] if row == 0 else [-1.0, 1.0]):
					var a: float = angles[row]
					var out := up * cos(a) + Vector3.RIGHT * side * sin(a)
					var base := center + up * cos(a) * half_h * 0.85 + Vector3.RIGHT * side * sin(a) * half_w * 0.85
					var reach := length * (1.0 - 0.18 * row)
					_spike(base, base + (out + back * QUILL_LEAN).normalized() * reach, maxf(reach * 0.15, r * 0.07), bone, _def.color_horn)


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
		&"burst":
			# A brush of long spikes fanned round the tip, and one straight back.
			var base := last.lerp(tip, 0.8)
			for j in 6:
				var a := TAU * (j + 0.5) / 6.0
				var out := side * cos(a) + up * sin(a)
				_spike(base, base + (back * 0.8 + out * 0.6).normalized() * r * 1.35, r * 0.11, bone, _def.color_horn)
			_spike(base, base + back * r * 1.9, r * 0.13, bone, _def.color_horn)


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
		# Crown: spikes fanned over the back of the skull, from the top down each side.
		var half_crown := _def.crown_spikes / 2
		for j in half_crown:
			var a := 0.35 + 1.3 * j / maxf(half_crown - 1, 1.0)
			var out := Vector3(side * sin(a), cos(a), 0.0)
			var root := head + out * r * 0.38 + Vector3(0.0, 0.0, 0.12 * k)
			var reach := maxf(_def.quill_length, _def.horn_length * 0.5) * (0.95 - 0.12 * j)
			_spike(root, root + (out * 0.55 + Vector3(0.0, 0.0, 1.0)).normalized() * reach, r * 0.09, &"head", _def.color_horn)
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
	_prism(top + Vector3(0.0, 0.25, 0.0) * k, knee, r * 0.46, r * 0.3, 5, upper, lower, _def.color_body)
	_prism(knee, ankle, r * 0.3, r * 0.2, 5, lower, foot, _def.color_body)
	_prism(ankle + Vector3(0.0, 0.05, 0.12) * k, toe, r * 0.26, r * 0.12, 4, foot, foot, _def.color_body.darkened(0.25))
	if _def.limb_spikes:
		# Front: off the elbow; hind: off the hock. Both point back and a little out.
		var front := leg.begins_with("f")
		var joint := knee if front else ankle
		var out := signf(joint.x)
		_spike(joint, joint + Vector3(out * 0.25, 0.45, 1.0).normalized() * r * 0.9, r * 0.11, lower if front else foot, _def.color_horn)
	if clawed:
		_spike(toe + Vector3(0.0, 0.06, 0.04) * k, toe + Vector3(0.0, -0.01, -r * 0.42), r * 0.1, foot, _def.color_horn)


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
	if _def.limb_spikes:
		_spike(elbow, elbow + Vector3(side * 0.05, 0.25, -0.6).normalized() * r * 1.1, r * 0.1, fore, _def.color_horn)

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


## Three-sided spike from `base` to `tip`.
func _spike(base: Vector3, tip: Vector3, radius: float, bone: StringName, color: Color) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
	var v := axis.cross(u)
	for i in 3:
		var a := TAU * i / 3.0
		var b := TAU * (i + 1) / 3.0
		_tri(base + (u * cos(a) + v * sin(a)) * radius, base + (u * cos(b) + v * sin(b)) * radius, tip,
				bone, bone, bone, color.darkened(0.1 * i), base)


## One triangle facing away from the point `inside`.
func _tri(a: Vector3, b: Vector3, c: Vector3, bone_a: StringName, bone_b: StringName, bone_c: StringName, color: Color, inside: Vector3) -> void:
	# Godot front faces are clockwise; this normal points at the viewer of one.
	var normal := (c - a).cross(b - a)
	if normal.dot((a + b + c) / 3.0 - inside) < 0.0:
		_push(a, c, b, bone_a, bone_c, bone_b, color, -normal)
	else:
		_push(a, b, c, bone_a, bone_b, bone_c, color, normal)


## A thin triangle visible from both sides (wing membrane, back ridge).
func _tri2(a: Vector3, b: Vector3, c: Vector3, bone_a: StringName, bone_b: StringName, bone_c: StringName, color: Color) -> void:
	var normal := (c - a).cross(b - a)
	_push(a, b, c, bone_a, bone_b, bone_c, color, normal)
	_push(a, c, b, bone_a, bone_c, bone_b, color.darkened(0.12), -normal)


func _push(a: Vector3, b: Vector3, c: Vector3, bone_a: StringName, bone_b: StringName, bone_c: StringName, color: Color, normal: Vector3) -> void:
	var n := normal.normalized()
	var points: Array[Vector3] = [a, b, c]
	var bones: Array[StringName] = [bone_a, bone_b, bone_c]
	for i in 3:
		_verts.append(points[i])
		_normals.append(n)
		_colors.append(color)
		_bones.append_array(PackedInt32Array([_rig.index(bones[i]), 0, 0, 0]))
		_weights.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
