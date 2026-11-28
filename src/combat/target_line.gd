class_name TargetLine
extends MeshInstance3D
## A thin translucent light line from the local dragon's head to its target
## (Targeting): a camera-facing ribbon (as WingStreaks), brightest at the
## head and fading toward the target. Pale gold to an animal or a human,
## pale blue to a dragon. Drawing only; made only where there is a screen.
## See docs/design/kin.md, "Part c — plan".

const WIDTH := 0.07
## Segments along the line (for the fade).
const SEGMENTS := 12
const ALPHA := 0.6
const CREATURE_COLOR := Color(1.0, 0.9, 0.6)
const DRAGON_COLOR := Color(0.65, 0.85, 1.0)
## The line starts this far (m, by the dragon's size) out from the eye, so
## it does not cross the first-person camera.
const START_OUT := 0.6

var targeting: Targeting
var _imesh := ImmediateMesh.new()
## Whether the line was drawn last frame (tests).
var drawn := false


func _init(p_targeting: Targeting = null) -> void:
	targeting = p_targeting
	name = "TargetLine"
	top_level = true
	mesh = _imesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	# Seen through hills and trees (a target out of sight stays found).
	material.no_depth_test = true
	material.render_priority = 1
	material_override = material


func _process(_delta: float) -> void:
	_imesh.clear_surfaces()
	drawn = false
	var session := targeting.session if targeting != null else null
	var d := session.local_dragon if session != null else null
	if d == null or not targeting.has_target() or d.model == null:
		return
	var camera := get_viewport().get_camera_3d()
	var to := targeting.target_centre(true)
	if camera == null or to == Vector3.INF:
		return
	var eye := d.model.eye_position()
	var along := to - eye
	var length := along.length()
	var out := START_OUT * d.size()
	if length <= out * 2.0:
		return
	var from := eye + along / length * out
	var color := DRAGON_COLOR if targeting.is_dragon_target() else CREATURE_COLOR
	var cam := camera.global_position
	_imesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in SEGMENTS + 1:
		var t := float(k) / SEGMENTS
		var p := from.lerp(to, t)
		var side := (to - from).cross(cam - p).normalized()
		# Fades in from the head, out toward the target.
		var a := ALPHA * minf(t * 6.0, 1.0) * (1.0 - 0.7 * t)
		var half := WIDTH * (1.0 - 0.4 * t) * maxf(d.size(), 0.4)
		_imesh.surface_set_color(Color(color, a))
		_imesh.surface_add_vertex(p + side * half)
		_imesh.surface_set_color(Color(color, a))
		_imesh.surface_add_vertex(p - side * half)
	_imesh.surface_end()
	drawn = true
