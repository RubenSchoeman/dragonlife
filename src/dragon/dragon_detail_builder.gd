class_name DragonDetailBuilder
extends DragonMeshBuilder
## The high-detail dragon mesh (`DragonDef.detail` 1): the same rig and the
## same def numbers as DragonMeshBuilder, but a round body of overlapping
## scale bands with smooth normals and two-bone skinning, a shaped head with
## jaws, teeth and brows, curved quills and horns, muscled legs with toes,
## and wings with fingers and a scalloped membrane. One surface, vertex
## colours. See docs/design/dragon.md, "High detail".

## Points round the body, and rings between two spine stations.
const RING := 18
const SUB := 5
## How far a scale's rear edge stands off the body (share of the radius),
## how far its point reaches over the row behind (rows), where the dark
## skin under the scales lies (share of the radius), and below which sine
## of the angle round the body the belly plates begin.
const LAP := 0.05
const POINT := 0.55
const SKIN := 0.965
const BELLY := -0.55
## Angles (rad from straight up) the quill rows stand at.
const QUILL_ANGLES := [0.0, 0.45, 0.9, 1.35]
## The head from the skull (0) to the nose (1): half width, half height
## (body radii) and lift (m at adult size) at each share of its length.
const HEAD_T := [0.0, 0.2, 0.42, 0.66, 0.9]
const HEAD_W := [0.44, 0.56, 0.5, 0.36, 0.29]
const HEAD_H := [0.42, 0.5, 0.4, 0.27, 0.2]
const HEAD_Y := [0.0, 0.07, 0.06, 0.04, 0.03]
const TOOTH := Color(0.95, 0.93, 0.85)

## Spine stations as DragonMeshBuilder's: [centre, half width, half height, bone].
var _ctrl: Array = []
## Rings between them: [centre, half width, half height, bone a, bone b,
## weight of b, up, along].
var _fine: Array = []


static func build_detail(rig: DragonRig, def: DragonDef, missing: Dictionary) -> Array:
	var b := DragonDetailBuilder.new()
	b._rig = rig
	b._def = def
	b._missing = missing
	b._body()
	b._head()
	for i in DragonRig.LEGS.size():
		b._leg_detail(DragonRig.LEGS[i], i >= int(missing.get(&"claw", 0)))
	b._bare_patches(int(missing.get(&"scale", 0)))
	b._wing_detail(&"l", -1.0)
	b._wing_detail(&"r", 1.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = b._verts
	arrays[Mesh.ARRAY_NORMAL] = b._normals
	arrays[Mesh.ARRAY_COLOR] = b._colors
	arrays[Mesh.ARRAY_BONES] = b._bones
	arrays[Mesh.ARRAY_WEIGHTS] = b._weights
	return arrays


# --- Body ---

func _body() -> void:
	var rig := _rig
	var r := _def.body_radius
	var k := _def.model_scale
	var c: Array = []
	for i in range(DragonRig.TAIL_BONES, 0, -1):
		var bone := StringName("tail%d" % i)
		var t := float(i - 1) / (DragonRig.TAIL_BONES - 1)
		var rad := lerpf(r * 0.64, r * 0.13, pow(t, 0.8))
		c.append([rig.position_of(bone), rad, rad, bone])
	var hips := rig.position_of(&"hips")
	var chest := rig.position_of(&"chest")
	c.append([hips, r * 0.92, r * 0.92, &"hips"])
	c.append([hips.lerp(chest, 0.5) + Vector3(0.0, -0.06, 0.0) * k, r * 1.06, r * 1.04, &"hips"])
	c.append([chest, r, r * 1.1, &"chest"])
	var neck_radius := [0.66, 0.5, 0.42]
	for i in DragonRig.NECK_BONES:
		var bone := StringName("neck%d" % (i + 1))
		c.append([rig.position_of(bone), r * neck_radius[i], r * neck_radius[i] * 1.1, bone])
	var head := rig.position_of(&"head")
	var tip: Vector3 = rig.points[&"head_tip"]
	for i in HEAD_T.size():
		c.append([head.lerp(tip, HEAD_T[i]) + Vector3(0.0, HEAD_Y[i], 0.0) * k, r * HEAD_W[i], r * HEAD_H[i], &"head"])
	_ctrl = c

	var n := c.size()
	for i in n - 1:
		var p0: Array = c[maxi(i - 1, 0)]
		var p1: Array = c[i]
		var p2: Array = c[i + 1]
		var p3: Array = c[mini(i + 2, n - 1)]
		for s in SUB:
			var t := float(s) / SUB
			var centre := (p1[0] as Vector3).cubic_interpolate(p2[0], p0[0], p3[0], t)
			var hw := maxf(cubic_interpolate(float(p1[1]), float(p2[1]), float(p0[1]), float(p3[1]), t), r * 0.05)
			var hh := maxf(cubic_interpolate(float(p1[2]), float(p2[2]), float(p0[2]), float(p3[2]), t), r * 0.05)
			_fine.append([centre, hw, hh, p1[3], p2[3], t, Vector3.UP, Vector3.FORWARD])
	var last: Array = c[n - 1]
	_fine.append([last[0], last[1], last[2], last[3], last[3], 0.0, Vector3.UP, Vector3.FORWARD])
	for j in _fine.size():
		var before: Vector3 = _fine[maxi(j - 1, 0)][0]
		var after: Vector3 = _fine[mini(j + 1, _fine.size() - 1)][0]
		var along := (after - before).normalized()
		var up := along.cross(Vector3.RIGHT).normalized()
		if up.y < 0.0:
			up = -up
		_fine[j][6] = up
		_fine[j][7] = along

	# Scales, tail to nose: rows of plates laid like roof tiles, each row half
	# a scale round from the one before, every scale's point lying over the
	# row behind it. Under them a dark skin closes the body. The belly has
	# broad square plates.
	var under := _def.color_body.darkened(0.65)
	for j in _fine.size() - 1:
		var a: Array = _fine[j]
		var b: Array = _fine[j + 1]
		var behind: Array = _fine[maxi(j - 1, 0)]
		var point_at: Array = a.duplicate()
		point_at[0] = (a[0] as Vector3).lerp(behind[0], POINT)
		point_at[1] = lerpf(a[1], behind[1], POINT)
		point_at[2] = lerpf(a[2], behind[2], POINT)
		var lift := LAP * (0.5 if a[3] == &"head" else 1.0)
		var turn := 0.5 * (j % 2)
		for i in RING:
			var a0 := TAU * (i + 0.5 + turn) / RING
			var a1 := TAU * (i + 1.5 + turn) / RING
			var am := (a0 + a1) * 0.5
			_quad_v(_pv(a, a0, SKIN, under), _pv(a, a1, SKIN, under), _pv(b, a1, SKIN, under), _pv(b, a0, SKIN, under))
			var col := _skin(am, j)
			var root := col.darkened(0.45)
			var rear_l := _pv(a, a0, 1.0 + lift, col)
			var rear_r := _pv(a, a1, 1.0 + lift, col)
			_quad_v(rear_l, rear_r, _pv(b, a1, 0.985, root), _pv(b, a0, 0.985, root))
			if j > 0 and sin(am) >= BELLY:
				_tri_v(rear_l, rear_r, _pv(point_at, am, 1.0 + lift * 1.4, col.lightened(0.18)))
	# Close both ends to a point.
	var first: Array = _fine[0]
	var tail_tip: Vector3 = rig.points[&"tail_tip"]
	for i in RING:
		var a0 := TAU * (i + 0.5) / RING
		var a1 := TAU * (i + 1.5) / RING
		var col := _skin((a0 + a1) * 0.5, 0)
		_tri_v(_pv(first, a0, 1.0 + LAP, col), _pv(first, a1, 1.0 + LAP, col),
				[tail_tip, -(first[7] as Vector3), _def.color_body, first[3], first[3], 0.0])
	var nose: Array = _fine[_fine.size() - 1]
	for i in RING:
		var a0 := TAU * (i + 0.5) / RING
		var a1 := TAU * (i + 1.5) / RING
		var col := _skin((a0 + a1) * 0.5, _fine.size() - 1)
		_tri_v(_pv(nose, a0, 1.0, col), _pv(nose, a1, 1.0, col), [tip, nose[7], col.darkened(0.15), &"head", &"head", 0.0])

	_quills_detail()
	if _def.tail_tip == &"burst":
		_burst(c[0][0], tail_tip, c[0][3])
	else:
		_tail_tip(c[0][0], tail_tip, c[0][3])


## A body vertex on ring `f` at `angle` round it (0 = right, a quarter turn
## = up), `scale` times as far out as the body's surface.
func _pv(f: Array, angle: float, scale: float, color: Color) -> Array:
	var up: Vector3 = f[6]
	var hw: float = f[1]
	var hh: float = f[2]
	var normal := (Vector3.RIGHT * cos(angle) / hw + up * sin(angle) / hh).normalized()
	# A flatter belly.
	var y := sin(angle) * hh * (0.9 if sin(angle) < 0.0 else 1.0)
	return [(f[0] as Vector3) + (Vector3.RIGHT * cos(angle) * hw + up * y) * scale, normal, color, f[3], f[4], f[5]]


## The colour of the scale at `angle` round row `j`: a pale banded belly, a
## dark back, mottled flanks; the same on both sides.
func _skin(angle: float, j: int) -> Color:
	var s := sin(angle)
	var h := _hash(roundi(absf(cos(angle)) * 997.0), j)
	if s < BELLY:
		return _def.color_belly.darkened(0.12 * (j % 2) + 0.05 * h)
	var col := _def.color_body
	if s > 0.8:
		col = col.darkened(0.3)
	elif s < -0.2:
		col = col.lerp(_def.color_belly, 0.3)
	col = col.lightened((h - 0.5) * 0.3) if h > 0.5 else col.darkened((0.5 - h) * 0.35)
	if j % 8 < 2 and s > -0.2:
		col = col.darkened(0.18)
	return col


static func _hash(i: int, j: int) -> float:
	var x := sin(i * 12.9898 + j * 78.233) * 43758.5453
	return x - floorf(x)


## Curved quills along the back and flanks, staggered ring by ring, from the
## tail to the back of the head.
func _quills_detail() -> void:
	if _def.quill_length <= 0.0:
		return
	var r := _def.body_radius
	var rows := 1 if _def.quill_rows <= 1 else mini(_def.quill_rows / 2 + 2, QUILL_ANGLES.size())
	var dark := _def.color_horn.darkened(0.6).lerp(_def.color_body, 0.3)
	for j in range(1, _fine.size()):
		var f: Array = _fine[j]
		if f[3] == &"head":
			break
		var up: Vector3 = f[6]
		var back: Vector3 = -(f[7] as Vector3)
		for q in rows:
			if q % 2 != j % 2:
				continue
			for side: float in ([1.0] if q == 0 else [-1.0, 1.0]):
				var a: float = QUILL_ANGLES[q]
				var out := up * cos(a) + Vector3.RIGHT * side * sin(a)
				var base: Vector3 = (f[0] as Vector3) + up * cos(a) * float(f[2]) * 0.92 + Vector3.RIGHT * side * sin(a) * float(f[1]) * 0.92
				var length := _def.quill_length * clampf(float(f[2]) / r, 0.45, 1.0) * (0.75 + 0.5 * _hash(j, q)) * (1.0 - 0.1 * q)
				var bone: StringName = f[3] if float(f[5]) < 0.5 else f[4]
				_thorn(base, (out + back * 0.7).normalized(), back, length, maxf(length * 0.085, r * 0.04), bone, dark, _def.color_horn)


## A brush of long spikes round the tail's end.
func _burst(last: Vector3, tip: Vector3, bone: StringName) -> void:
	var r := _def.body_radius
	var back := (tip - last).normalized()
	var up := back.cross(Vector3.RIGHT).normalized()
	var base := last.lerp(tip, 0.8)
	var dark := _def.color_horn.darkened(0.5)
	for ring in 2:
		var count := 7 - ring * 2
		for j in count:
			var a := TAU * (j + 0.5 * ring) / count
			var out := Vector3.RIGHT * cos(a) + up * sin(a)
			var spread := 0.75 - 0.4 * ring
			_thorn(base, (back + out * spread).normalized(), back, r * (1.3 + 0.5 * ring), r * 0.1, bone, dark, _def.color_horn)
	_thorn(base, back, back, r * 2.2, r * 0.12, bone, dark, _def.color_horn)


# --- Head ---

## Half width, half height (m) and lift (m) of the head at share `t` of its length.
func _head_at(t: float) -> Vector3:
	var r := _def.body_radius
	for i in HEAD_T.size() - 1:
		if t <= HEAD_T[i + 1]:
			var u := inverse_lerp(HEAD_T[i], HEAD_T[i + 1], t)
			return Vector3(lerpf(HEAD_W[i], HEAD_W[i + 1], u) * r, lerpf(HEAD_H[i], HEAD_H[i + 1], u) * r,
					lerpf(HEAD_Y[i], HEAD_Y[i + 1], u) * _def.model_scale)
	var e := HEAD_T.size() - 1
	return Vector3(HEAD_W[e] * r, HEAD_H[e] * r, HEAD_Y[e] * _def.model_scale)


func _head() -> void:
	var head := _rig.position_of(&"head")
	var tip: Vector3 = _rig.points[&"head_tip"]
	var jaw := _rig.position_of(&"jaw")
	var r := _def.body_radius
	var k := _def.model_scale
	var horn := _def.color_horn
	var dark := horn.darkened(0.55)

	# Lower jaw, with its teeth.
	var j0 := jaw + Vector3(0.0, -0.06, 0.12) * k
	var j1 := tip + Vector3(0.0, -0.11, 0.06) * k
	_taper([j0, j0.lerp(j1, 0.5), j1], [r * 0.3, r * 0.25, r * 0.1], [[&"jaw"], [&"jaw"], [&"jaw"]], _def.color_belly.darkened(0.08), 8)
	var horns_gone := int(_missing.get(&"horn", 0))
	for side: float in [-1.0, 1.0]:
		for n in 5:
			var t := lerpf(0.4, 0.9, n / 4.0)
			var jr := lerpf(r * 0.28, r * 0.12, t)
			var at := j0.lerp(j1, t) + Vector3(side * jr * 0.75, jr * 0.55, 0.0)
			_thorn(at, Vector3(side * 0.1, 1.0, 0.0).normalized(), Vector3.BACK, r * 0.13, r * 0.035, &"jaw", TOOTH, TOOTH, 4)
		# Upper teeth; the second from the front is a fang.
		for n in 7:
			var t := lerpf(0.42, 0.93, n / 6.0)
			var at_head := _head_at(t)
			var at := head.lerp(tip, t) + Vector3(side * at_head.x * 0.8, at_head.z - at_head.y * 0.8, 0.0)
			var fang := 2.0 if n == 5 else 1.0
			_thorn(at, Vector3(side * 0.12, -1.0, 0.0).normalized(), Vector3.BACK, r * 0.14 * fang, r * 0.035 * fang, &"head", TOOTH, TOOTH, 4)

		var base := head + Vector3(side * r * 0.3, r * 0.34, 0.05 * k)
		# The right horn goes first (the side that lies up on a dead dragon).
		if _def.horn_length > 0.0 and horns_gone < (1 if side > 0.0 else 2):
			var rise := _def.horn_rise
			var dir := Vector3(side * 0.21, lerpf(0.55, 0.97, rise), lerpf(0.81, 0.15, rise)).normalized()
			_thorn(base, dir, Vector3(side * 0.2, 1.0, -0.3).normalized(), _def.horn_length * 1.1,
					r * 0.17 * clampf(_def.horn_length / 0.78, 0.8, 1.5), &"head", dark, horn, 7, 3)
		var half_crown := _def.crown_spikes / 2
		for j in half_crown:
			var a := 0.35 + 1.3 * j / maxf(half_crown - 1, 1.0)
			var out := Vector3(side * sin(a), cos(a), 0.0)
			var root := head + out * r * 0.38 + Vector3(0.0, 0.0, 0.12 * k)
			var reach := maxf(_def.quill_length, _def.horn_length * 0.5) * (0.95 - 0.12 * j)
			_thorn(root, (out * 0.55 + Vector3.BACK).normalized(), out, reach, r * 0.085, &"head", dark, horn, 5)
		if _def.head_fins:
			var cheek := head + Vector3(side * r * 0.42, 0.0, 0.1 * k)
			_tri2(cheek, cheek + Vector3(side * 0.5, 0.25, 0.55) * k, cheek + Vector3(side * 0.15, -0.15, 0.6) * k, &"head", &"head", &"head", _def.color_wing)

		# Eye under a brow spike, with a dark slit; a nostril.
		var eye_t := 0.36
		var eye_head := _head_at(eye_t)
		var eye := head.lerp(tip, eye_t) + Vector3(side * eye_head.x * 0.86, eye_head.z + eye_head.y * 0.42, 0.0)
		var look := Vector3(side, 0.25, -0.25).normalized()
		_thorn(eye - look * 0.03 * k, look, look, 0.085 * k, 0.1 * k, &"head", _def.color_eye.darkened(0.25), _def.color_eye.lightened(0.2), 6)
		_thorn(eye, look, look, 0.075 * k, 0.03 * k, &"head", Color(0.03, 0.03, 0.03), Color(0.03, 0.03, 0.03), 4)
		_thorn(eye + Vector3(0.0, r * 0.13, -0.08 * k), Vector3(side * 0.35, 0.45, 1.0).normalized(), Vector3.UP, r * 0.5, r * 0.075, &"head", dark, horn, 5)
		var nose_head := _head_at(0.88)
		var nostril := head.lerp(tip, 0.88) + Vector3(side * nose_head.x * 0.55, nose_head.z + nose_head.y * 0.8, 0.0)
		_thorn(nostril, Vector3(side * 0.5, 0.8, 0.3).normalized(), Vector3.UP, 0.05 * k, 0.035 * k, &"head", Color(0.05, 0.04, 0.04), Color(0.05, 0.04, 0.04), 4)
	# A chin spike.
	if _def.crown_spikes > 0:
		_thorn(j0.lerp(j1, 0.25) + Vector3(0.0, -r * 0.2, 0.0), Vector3(0.0, -0.6, 1.0).normalized(), Vector3.BACK, r * 0.5, r * 0.07, &"jaw", dark, horn, 5)


# --- Limbs ---

func _leg_detail(leg: StringName, clawed: bool) -> void:
	var upper := StringName("leg_%s_upper" % leg)
	var lower := StringName("leg_%s_lower" % leg)
	var foot := StringName("leg_%s_foot" % leg)
	var top := _rig.position_of(upper)
	var knee := _rig.position_of(lower)
	var ankle := _rig.position_of(foot)
	var toe: Vector3 = _rig.points[StringName("leg_%s_toe" % leg)]
	var r := _def.body_radius
	var k := _def.model_scale
	var front := String(leg).begins_with("f")
	var out := signf(ankle.x)
	var hip := top + Vector3(0.0, 0.25, 0.0) * k
	# Thigh and shin as one muscled shape, bending at the knee.
	var bulge := Vector3(0.0, 0.0, (0.1 if front else -0.12) * k)
	_scaly_taper([hip, hip.lerp(knee, 0.4) + bulge, knee, knee.lerp(ankle, 0.4) - bulge * 0.6, ankle],
			[r * 0.46, r * 0.5, r * 0.3, r * 0.27, r * 0.19],
			[[upper], [upper], [upper, lower, 0.5], [lower], [lower, foot, 0.5]], _def.color_body, 9)
	var pad := _def.color_body.darkened(0.3)
	var palm := ankle.lerp(toe, 0.45) + Vector3(0.0, 0.02, 0.0) * k
	_taper([ankle + Vector3(0.0, 0.05, 0.1) * k, palm], [r * 0.22, r * 0.2], [[foot], [foot]], pad, 7)
	var dark := _def.color_horn.darkened(0.55)
	for n in 3:
		var splay := (n - 1) * r * 0.34
		var end := toe + Vector3(splay, 0.03 * k, absf(splay) * 0.3)
		_taper([palm + Vector3(splay * 0.4, 0.0, 0.0), end], [r * 0.12, r * 0.085], [[foot], [foot]], pad, 6)
		if clawed:
			_thorn(end + Vector3(0.0, 0.03, 0.03) * k, Vector3(splay * 0.3, 0.05, -1.0).normalized(), Vector3.DOWN, r * 0.42, r * 0.075, foot, dark, _def.color_horn, 5)
	if clawed:
		# The dewclaw at the heel.
		_thorn(ankle + Vector3(0.0, 0.0, 0.1) * k, Vector3(out * 0.2, -0.15, 1.0).normalized(), Vector3.DOWN, r * 0.3, r * 0.06, foot, dark, _def.color_horn, 4)
	if _def.limb_spikes:
		var joint := knee if front else ankle
		_thorn(joint, Vector3(out * 0.25, 0.45, 1.0).normalized(), Vector3.UP, r * 1.0, r * 0.11, lower if front else foot, dark, _def.color_horn, 5)
		_thorn(hip.lerp(knee, 0.35) + Vector3(out * r * 0.4, 0.0, 0.0), Vector3(out, 0.5, 0.6).normalized(), Vector3.UP, r * 0.6, r * 0.08, upper, dark, _def.color_horn, 5)


func _wing_detail(tag: StringName, side: float) -> void:
	var arm := StringName("wing_%s_arm" % tag)
	var fore := StringName("wing_%s_fore" % tag)
	var hand := StringName("wing_%s_hand" % tag)
	var shoulder := _rig.position_of(arm)
	var elbow := _rig.position_of(fore)
	var wrist := _rig.position_of(hand)
	var tip: Vector3 = _rig.points[StringName("wing_%s_tip" % tag)]
	var r := _def.body_radius
	var k := _def.model_scale
	var bone_color := _def.color_body.darkened(0.15)
	var dark := _def.color_horn.darkened(0.55)
	_taper([shoulder, shoulder.lerp(elbow, 0.4), elbow, wrist, wrist.lerp(tip, 0.5), tip],
			[r * 0.27, r * 0.3, r * 0.19, r * 0.14, r * 0.08, r * 0.025],
			[[arm], [arm], [arm, fore, 0.5], [fore, hand, 0.5], [hand], [hand]], bone_color, 7)
	_thorn(wrist, Vector3(side * 0.1, 0.25, -1.0).normalized(), Vector3.UP, 0.7 * k, r * 0.1, hand, dark, _def.color_horn, 5)
	if _def.limb_spikes:
		_thorn(elbow, Vector3(side * 0.05, 0.3, -0.6).normalized(), Vector3.UP, r * 1.2, r * 0.1, fore, dark, _def.color_horn, 5)
		_thorn(tip, (tip - wrist).normalized(), Vector3.UP, r * 0.5, r * 0.04, hand, dark, _def.color_horn, 4)

	# Fingers fanned from the wrist to the trailing edge.
	var chord := _def.wing_length * 0.36
	var hips := _rig.position_of(&"hips")
	var body_edge := Vector3(side * r * 0.6, hips.y + r * 0.5, hips.z)
	var trail_elbow := elbow + Vector3(-side * 0.1, -0.05, 0.0) * k + Vector3(0.0, 0.0, chord * 0.95)
	var finger1 := wrist.lerp(tip, 0.72) + Vector3(side * 0.15, -0.05, 0.0) * k + Vector3(0.0, 0.0, chord * 0.62)
	var finger2 := wrist.lerp(tip, 0.4) + Vector3(side * 0.2, -0.06, 0.0) * k + Vector3(0.0, 0.0, chord * 0.98)
	var finger3 := wrist + Vector3(side * 0.05, -0.05, 0.0) * k + Vector3(0.0, 0.0, chord * 1.08)
	for end: Vector3 in [finger1, finger2, finger3]:
		_taper([wrist, wrist.lerp(end, 0.5), end], [r * 0.09, r * 0.055, r * 0.02], [[hand], [hand], [hand]], bone_color, 5)
		_thorn(end, (end - wrist).normalized(), Vector3.DOWN, r * 0.35, r * 0.035, hand, dark, _def.color_horn, 4)

	_membrane([wrist, hand], [tip, hand], [finger1, hand])
	_membrane([wrist, hand], [finger1, hand], [finger2, hand])
	_membrane([wrist, hand], [finger2, hand], [finger3, hand])
	_membrane([elbow, fore], [wrist, hand], [finger3, hand], 0.0)
	_membrane([elbow, fore], [finger3, hand], [trail_elbow, arm])
	_membrane([shoulder, arm], [elbow, fore], [trail_elbow, arm], 0.0)
	_membrane([shoulder, arm], [trail_elbow, arm], [body_edge, &"hips"])


## One panel of wing skin from `apex` to the edge a–b, seen from both sides.
## Each corner is [position, bone]. `scallop`: how far the middle of the
## edge is drawn in towards the apex (0 = a straight edge between two bones).
func _membrane(apex: Array, a: Array, b: Array, scallop: float = 0.16) -> void:
	var c := _def.color_wing
	var edge := c.darkened(0.3)
	var pa: Vector3 = apex[0]
	var va: Vector3 = a[0]
	var vb: Vector3 = b[0]
	if scallop <= 0.0:
		_tri_2s([pa, c, apex[1]], [va, c.darkened(0.12), a[1]], [vb, edge, b[1]])
		return
	var mid := va.lerp(vb, 0.5).lerp(pa, scallop)
	var inner := pa.lerp(mid, 0.55)
	# A lighter fold down the middle of the panel.
	var fold := c.lightened(0.1)
	_tri_2s([pa, c, apex[1]], [va, edge, a[1]], [inner, fold, apex[1]])
	_tri_2s([inner, fold, apex[1]], [va, edge, a[1]], [mid, edge.darkened(0.1), a[1]])
	_tri_2s([pa, c, apex[1]], [inner, fold, apex[1]], [vb, edge, b[1]])
	_tri_2s([inner, fold, apex[1]], [mid, edge.darkened(0.1), a[1]], [vb, edge, b[1]])


# --- Shapes ---

## A round tapering shape along `pts` with `radii`, smooth round its axis.
## `bones`: per point [bone] or [bone a, bone b, weight of b].
func _taper(pts: Array, radii: Array, bones: Array, color: Color, sides: int) -> void:
	var rings: Array = []
	var last := pts.size() - 1
	for i in pts.size():
		var p: Vector3 = pts[i]
		var along := ((pts[mini(i + 1, last)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var u := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK).normalized()
		var v := along.cross(u)
		var b: Array = bones[i]
		var bone_b: StringName = b[1] if b.size() > 1 else b[0]
		var w: float = b[2] if b.size() > 2 else 0.0
		var ring: Array = []
		for s in sides:
			var a := TAU * s / sides
			var n := u * cos(a) + v * sin(a)
			ring.append([p + n * float(radii[i]), n, color.darkened(0.07 * (s % 2) + (0.12 if n.y < -0.5 else 0.0)), b[0], bone_b, w])
		rings.append(ring)
	for i in last:
		for s in sides:
			var s2 := (s + 1) % sides
			_quad_v(rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s])
	for end: int in [0, last]:
		var p: Vector3 = pts[end]
		var outward := ((pts[end] as Vector3) - (pts[1 if end == 0 else last - 1] as Vector3)).normalized()
		var b: Array = rings[end][0]
		for s in sides:
			_tri_v(rings[end][s], rings[end][(s + 1) % sides], [p + outward * float(radii[end]) * 0.4, outward, color.darkened(0.1), b[3], b[4], b[5]])


## A `_taper` covered in rows of scales that point towards its far end,
## each row half a scale round from the one before, over a dark skin.
func _scaly_taper(pts: Array, radii: Array, bones: Array, color: Color, sides: int) -> void:
	var under: Array = []
	for radius: float in radii:
		under.append(radius * SKIN)
	_taper(pts, under, bones, color.darkened(0.65), sides)
	# Rows about a third of a body radius long: [centre, radius, bones, u, v].
	var rows: Array = []
	var step := _def.body_radius * 0.3
	var last := pts.size() - 1
	for i in last:
		var from: Vector3 = pts[i]
		var to: Vector3 = pts[i + 1]
		var count := maxi(1, roundi(from.distance_to(to) / step))
		for n in count:
			var t := float(n) / count
			rows.append([from.lerp(to, t), lerpf(radii[i], radii[i + 1], t), bones[i] if t < 0.5 else bones[i + 1], Vector3.ZERO, Vector3.ZERO])
	rows.append([pts[last], radii[last], bones[last], Vector3.ZERO, Vector3.ZERO])
	for i in rows.size():
		var along := ((rows[mini(i + 1, rows.size() - 1)][0] as Vector3) - (rows[maxi(i - 1, 0)][0] as Vector3)).normalized()
		var u := along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK).normalized()
		rows[i][3] = u
		rows[i][4] = along.cross(u)
	for i in rows.size() - 1:
		var turn := 0.5 * (i % 2)
		for s in sides:
			var a0 := TAU * (s + turn) / sides
			var a1 := TAU * (s + 1.0 + turn) / sides
			var h := _hash(s + 31, i)
			var col := color.lightened((h - 0.5) * 0.3) if h > 0.5 else color.darkened((0.5 - h) * 0.35)
			var root := col.darkened(0.45)
			var tip := col.lightened(0.12)
			_quad_v(_row_v(rows[i], a0, 1.0, root), _row_v(rows[i], a1, 1.0, root),
					_row_v(rows[i + 1], a1, 1.0 + LAP * 1.6, tip), _row_v(rows[i + 1], a0, 1.0 + LAP * 1.6, tip))


## A vertex of `_scaly_taper` on `row` at `angle` round it.
func _row_v(row: Array, angle: float, scale: float, color: Color) -> Array:
	var n := (row[3] as Vector3) * cos(angle) + (row[4] as Vector3) * sin(angle)
	var b: Array = row[2]
	var bone_b: StringName = b[1] if b.size() > 1 else b[0]
	var w: float = b[2] if b.size() > 2 else 0.0
	return [(row[0] as Vector3) + n * float(row[1]) * scale, n, color, b[0], bone_b, w]


## A curved spike: from `base` along `dir`, leaning towards `bend` as it
## goes, dark at the root and pale at the point.
func _thorn(base: Vector3, dir: Vector3, bend: Vector3, length: float, radius: float, bone: StringName,
		c_base: Color, c_tip: Color, sides: int = 5, segments: int = 2) -> void:
	var u := dir.cross(Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK).normalized()
	var v := dir.cross(u)
	var p := base - dir * radius * 0.6
	var d := dir
	var step := (length + radius * 0.6) / segments
	var prev: Array = []
	for s in sides:
		var a := TAU * s / sides
		var n := u * cos(a) + v * sin(a)
		prev.append([p + n * radius, n, c_base, bone, bone, 0.0])
	for seg in range(1, segments + 1):
		p += d * step
		d = (d + bend * (0.55 / segments)).normalized()
		var share := float(seg) / segments
		var col := c_base.lerp(c_tip, sqrt(share))
		if seg == segments:
			for s in sides:
				var s2 := (s + 1) % sides
				var n: Vector3 = ((prev[s][1] as Vector3) + (prev[s2][1] as Vector3)).normalized()
				_tri_v(prev[s], prev[s2], [p, (n + d * 0.5).normalized(), col, bone, bone, 0.0])
			return
		var ring: Array = []
		for s in sides:
			var n: Vector3 = prev[s][1]
			ring.append([p + n * radius * (1.0 - share * 0.85), n, col, bone, bone, 0.0])
		for s in sides:
			var s2 := (s + 1) % sides
			_quad_v(prev[s], prev[s2], ring[s2], ring[s])
		prev = ring


# --- Vertices: [position, normal, colour, bone a, bone b, weight of b] ---

func _quad_v(a: Array, b: Array, c: Array, d: Array) -> void:
	_tri_v(a, b, c)
	_tri_v(a, c, d)


## One smooth triangle, turned to face the way its normals point.
func _tri_v(a: Array, b: Array, c: Array) -> void:
	var face := ((c[0] as Vector3) - (a[0] as Vector3)).cross((b[0] as Vector3) - (a[0] as Vector3))
	if face.dot((a[1] as Vector3) + (b[1] as Vector3) + (c[1] as Vector3)) < 0.0:
		var swap := b
		b = c
		c = swap
	for vert: Array in [a, b, c]:
		_vert(vert[0], vert[1], vert[2], vert[3], vert[4], vert[5])


## A flat triangle seen from both sides; corners are [position, colour, bone].
func _tri_2s(a: Array, b: Array, c: Array) -> void:
	var normal := ((c[0] as Vector3) - (a[0] as Vector3)).cross((b[0] as Vector3) - (a[0] as Vector3)).normalized()
	for vert: Array in [a, b, c]:
		_vert(vert[0], normal, vert[1], vert[2], vert[2], 0.0)
	for vert: Array in [a, c, b]:
		_vert(vert[0], -normal, (vert[1] as Color).darkened(0.12), vert[2], vert[2], 0.0)


func _vert(pos: Vector3, normal: Vector3, color: Color, bone_a: StringName, bone_b: StringName, weight_b: float) -> void:
	_verts.append(pos)
	_normals.append(normal.normalized())
	_colors.append(color)
	_bones.append_array(PackedInt32Array([_rig.index(bone_a), _rig.index(bone_b), 0, 0]))
	_weights.append_array(PackedFloat32Array([1.0 - weight_b, weight_b, 0.0, 0.0]))
