class_name TargetMarker
extends CanvasLayer
## Four corner brackets round what a tap of R would target now
## (Targeting.preview_kind / preview_id): pale blue on a dragon, pale gold
## on an animal or a human, as the TargetLine. Sized to the body on screen.
## Drawing only; made only where there is a screen. See docs/design/kin.md,
## "Forgiving targeting".

const ALPHA := 0.85
## Size on screen (px) of the brackets' box, at least and at most.
const MIN_SIZE := 22.0
const MAX_SIZE := 160.0
## Length of each bracket's arms, as a share of the box's side.
const ARM := 0.28
const WIDTH := 2.0

var targeting: Targeting
## Whether the brackets were drawn last frame, and round what (tests).
var drawn := false
var _canvas: Control


func _init(p_targeting: Targeting = null) -> void:
	targeting = p_targeting
	name = "TargetMarker"
	layer = 5


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_marker)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_marker() -> void:
	drawn = false
	if targeting == null or targeting.preview_kind == &"" or targeting.menu_open:
		return
	var camera := get_viewport().get_camera_3d()
	var at := targeting.centre_of(targeting.preview_kind, targeting.preview_id, true)
	if camera == null or at == Vector3.INF or camera.is_position_behind(at):
		return
	var b: PlayerBody = targeting.session.bodies.get(targeting.preview_id) if targeting.preview_kind == Targeting.BODY else null
	var radius := Targeting.body_radius(b) if b != null else 1.0
	var dragon := b is Dragon
	var centre := camera.unproject_position(at)
	var edge := camera.unproject_position(at + camera.global_basis.x * radius)
	var half := clampf(centre.distance_to(edge), MIN_SIZE * 0.5, MAX_SIZE * 0.5)
	var color := Color(TargetLine.DRAGON_COLOR if dragon else TargetLine.CREATURE_COLOR, ALPHA)
	var arm := half * 2.0 * ARM
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p := centre + corner * half
		_canvas.draw_line(p, p - Vector2(corner.x * arm, 0.0), color, WIDTH, true)
		_canvas.draw_line(p, p - Vector2(0.0, corner.y * arm), color, WIDTH, true)
	drawn = true
