class_name WingStreaks
extends MeshInstance3D
## Thin white streaks trailing from both wing tips when flying fast or
## turning tight (StreakRules says how strongly). Drawing only: part of the
## DragonModel, never on a headless server. Each tip keeps the points it
## passed for StreakRules.length seconds and draws them as a camera-facing
## ribbon that fades with age.

const TIPS: Array[StringName] = [&"wing_l_tip", &"wing_r_tip"]
const HANDS: Array[StringName] = [&"wing_l_hand", &"wing_r_hand"]
## Ribbon width (m) for an adult's wings (scaled by wing length).
const WIDTH_PER_WING_M := 0.012
const MIN_WIDTH := 0.03
## Opacity of a full-strength streak where it leaves the tip.
const ALPHA := 0.55
## How fast (1/s) the strength follows the rules (no flicker).
const EASE := 8.0
## Never more points per tip than this (a long streak at a low frame rate).
const MAX_POINTS := 64

var _model: DragonModel
var _hand_bones := PackedInt32Array()
var _tip_offsets: Array[Vector3] = []
## Per tip: world positions, their ages (s) and strengths.
var _points: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _ages: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _strengths: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _amount := 0.0
var _imesh := ImmediateMesh.new()
var _width := MIN_WIDTH


func _init(model: DragonModel) -> void:
	_model = model
	name = "WingStreaks"
	top_level = true
	mesh = _imesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(1.0, 1.0, 1.0)
	material_override = material
	var rig := model.rig
	for i in TIPS.size():
		_hand_bones.append(rig.index(HANDS[i]))
		_tip_offsets.append(rig.points[TIPS[i]] - rig.position_of(HANDS[i]))
	_width = maxf(model.def.wing_length * WIDTH_PER_WING_M, MIN_WIDTH)


## Called by the model after it posed the skeleton.
func advance(delta: float) -> void:
	var a := _model.animator
	var target := StreakRules.amount(_model.def, a.mode, a.dead, a.speed, a.vertical_speed, a.turn_rate)
	_amount = lerpf(_amount, target, 1.0 - exp(-EASE * delta))
	if _amount < 0.01 and _points[0].is_empty() and _points[1].is_empty():
		return
	var life := maxf(StreakRules.length, 0.05)
	var skeleton := _model.skeleton
	for i in TIPS.size():
		_age(i, delta, life)
		if _amount >= 0.01 and _model.is_visible_in_tree():
			var at := skeleton.global_transform * skeleton.get_bone_global_pose(_hand_bones[i]) * _tip_offsets[i]
			_points[i].append(at)
			_ages[i].append(0.0)
			_strengths[i].append(_amount)
			if _points[i].size() > MAX_POINTS:
				_drop_oldest(i)
	_draw(life)


func _age(i: int, delta: float, life: float) -> void:
	for k in _ages[i].size():
		_ages[i][k] += delta
	while not _ages[i].is_empty() and _ages[i][0] >= life:
		_drop_oldest(i)


func _drop_oldest(i: int) -> void:
	_points[i].remove_at(0)
	_ages[i].remove_at(0)
	_strengths[i].remove_at(0)


func _draw(life: float) -> void:
	_imesh.clear_surfaces()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	var eye := camera.global_position
	for i in TIPS.size():
		var pts := _points[i]
		var n := pts.size()
		if n < 2:
			continue
		_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in n:
			var along := pts[mini(k + 1, n - 1)] - pts[maxi(k - 1, 0)]
			var side := along.cross(eye - pts[k]).normalized()
			var fade := 1.0 - _ages[i][k] / life
			var alpha := ALPHA * _strengths[i][k] * fade
			# Thinner as it fades, like a vortex dying away.
			var half := _width * (0.4 + 0.6 * fade)
			_imesh.surface_set_color(Color(1.0, 1.0, 1.0, alpha))
			_imesh.surface_add_vertex(pts[k] + side * half)
			_imesh.surface_set_color(Color(1.0, 1.0, 1.0, alpha))
			_imesh.surface_add_vertex(pts[k] - side * half)
		_imesh.surface_end()


## Points now trailing from both tips (tests).
func point_count() -> int:
	return _points[0].size() + _points[1].size()


## Current strength, 0..1 (tests).
func strength() -> float:
	return _amount
