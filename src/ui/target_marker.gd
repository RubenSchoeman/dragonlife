class_name TargetMarker
extends CanvasLayer
## The target on the HUD, drawn like the nest's marker (HomeMarker): a
## small translucent filled circle locked on the target (Targeting), on
## the screen's edge toward it when it is off screen; and a thin ring of
## the same size on what a tap of R would target now (Targeting.preview_kind
## / preview_id), only while that is on screen. Pale blue for a dragon,
## pale gold for an animal or a human. Drawing only; made only where there
## is a screen. Owner play-test 2026-12-27: a marker like the nest's, no
## line from the head. See docs/design/kin.md, "Forgiving targeting".

const DRAGON_COLOR := Color(0.65, 0.85, 1.0)
const CREATURE_COLOR := Color(1.0, 0.9, 0.6)
## Opacity, and the circle's radius on screen (px).
const ALPHA := 0.7
const RADIUS := 7.0
## The ring of what R would pick: its width (px) and opacity.
const RING_WIDTH := 1.5
const RING_ALPHA := 0.8

var targeting: Targeting
## Whether each was drawn last frame (tests).
var drawn := false
var preview_drawn := false
var _canvas: Control


func _init(p_targeting: Targeting = null) -> void:
	targeting = p_targeting
	name = "TargetMarker"
	layer = 5


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_markers)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_markers() -> void:
	drawn = false
	preview_drawn = false
	if targeting == null or targeting.menu_open:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var size := _canvas.get_viewport_rect().size
	if targeting.has_target():
		var at := targeting.target_centre(true)
		if at != Vector3.INF:
			var spot := HomeMarker.place(camera.unproject_position(at), camera.is_position_behind(at), size)
			var color := _color(targeting.kind, targeting.id)
			_canvas.draw_circle(spot[0], RADIUS, Color(color, ALPHA * 0.6))
			_canvas.draw_arc(spot[0], RADIUS, 0.0, TAU, 24, Color(color, ALPHA), 1.5, true)
			drawn = true
	if targeting.preview_kind != &"":
		var at := targeting.centre_of(targeting.preview_kind, targeting.preview_id, true)
		if at != Vector3.INF and not camera.is_position_behind(at):
			var color := _color(targeting.preview_kind, targeting.preview_id)
			_canvas.draw_arc(camera.unproject_position(at), RADIUS, 0.0, TAU, 24, Color(color, RING_ALPHA), RING_WIDTH, true)
			preview_drawn = true


func _color(kind: StringName, id: int) -> Color:
	var b: PlayerBody = targeting.session.bodies.get(id) if kind == Targeting.BODY else null
	return DRAGON_COLOR if b is Dragon else CREATURE_COLOR
