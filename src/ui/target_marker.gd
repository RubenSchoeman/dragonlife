class_name TargetMarker
extends CanvasLayer
## The target on screen (owner play-test 2026-12-29: like the hunt sense's
## view, not a box with a name). What a press of R would target now
## (Targeting.preview_kind / preview_id) glows softly through the land
## with the hunt sense's see-through overlay; the target held (Targeting)
## glows brighter. Pale blue for a dragon, pale gold for an animal or a
## human. A target off the screen gets a small circle on the screen's edge
## toward it (like the nest's marker, HomeMarker). The "[R] Target ..."
## line is the HUD's, over the action bar. Made only where there is a
## screen. See docs/design/kin.md, "Forgiving targeting".

const DRAGON_COLOR := Color(0.65, 0.85, 1.0)
const CREATURE_COLOR := Color(1.0, 0.9, 0.6)
## The overlay's strength (HuntService's glow shader): what R would pick,
## and the target held.
const HOVER_GLOW := 0.45
const TARGET_GLOW := 0.85
## Styles of a highlight.
const HOVER := &"hover"
const TARGET := &"target"
## The edge circle: opacity and radius on screen (px).
const ALPHA := 0.7
const RADIUS := 7.0

static var _materials := {}

var targeting: Targeting
## Whether the edge circle was drawn last frame, and what glows now
## (tests): Targeting key ("creature:12") -> HOVER or TARGET.
var drawn := false
var lit := {}
var _canvas: Control
## Key -> the node whose meshes carry the overlay.
var _nodes := {}


func _init(p_targeting: Targeting = null) -> void:
	targeting = p_targeting
	name = "TargetMarker"
	layer = 5


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_edge)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_highlight()
	_canvas.queue_redraw()


func _exit_tree() -> void:
	for key: String in lit.keys():
		_unlight(key)
	lit = {}


## What should glow: key -> style. The target held glows as TARGET (also
## when R would pick it again); what R would pick otherwise as HOVER.
static func wanted(kind: StringName, id: int, preview_kind: StringName, preview_id: int) -> Dictionary:
	var out := {}
	if preview_kind != &"":
		out[Targeting._key(preview_kind, preview_id)] = HOVER
	if kind != &"":
		out[Targeting._key(kind, id)] = TARGET
	return out


## The overlay for a dragon or not, in a style (shared materials).
static func material_for(dragon: bool, style: StringName) -> ShaderMaterial:
	var k := "%s:%s" % [dragon, style]
	if not _materials.has(k):
		var m := HuntService.make_glow_material(DRAGON_COLOR if dragon else CREATURE_COLOR)
		m.set_shader_parameter("strength", TARGET_GLOW if style == TARGET else HOVER_GLOW)
		_materials[k] = m
	return _materials[k]


func _highlight() -> void:
	if targeting == null:
		return
	var want := wanted(targeting.kind, targeting.id, targeting.preview_kind, targeting.preview_id)
	for key: String in lit.keys():
		if want.get(key, &"") != lit[key]:
			_unlight(key)
			lit.erase(key)
	for key: String in want:
		var parts := key.split(":")
		var kind := StringName(parts[0])
		var id := int(parts[1])
		var node := _node_of(kind, id)
		if node == null:
			lit.erase(key)
			continue
		var mat := material_for(node is Dragon, want[key])
		# Set again each frame: the hunt sense may have put its own on.
		_apply(node, mat)
		_nodes[key] = node
		lit[key] = want[key]


func _node_of(kind: StringName, id: int) -> Node3D:
	if kind == Targeting.BODY:
		var b: PlayerBody = targeting.session.bodies.get(id)
		return b if is_instance_valid(b) else null
	if kind == Targeting.CREATURE:
		return targeting.view_of(id)
	return null


static func _apply(node: Node3D, mat: Material) -> void:
	if node is CreatureView:
		(node as CreatureView).set_overlay(mat)
		return
	for m: Node in node.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).material_overlay != mat:
			(m as MeshInstance3D).material_overlay = mat


## Takes the highlight off `key`, leaving the hunt sense's glow if it
## lights that one.
func _unlight(key: String) -> void:
	var held: Variant = _nodes.get(key)
	_nodes.erase(key)
	if held == null or not is_instance_valid(held):
		return
	var node := held as Node3D
	var hunting := targeting.session.hunting if targeting.session != null else null
	if node is CreatureView:
		var id := int(key.split(":")[1])
		var keep := hunting != null and hunting.lit_animals.has(id)
		(node as CreatureView).set_overlay(HuntService.animal_material() if keep else null)
		return
	_apply(node, null)
	var d := node as Dragon
	if d != null and d.model != null and hunting != null and hunting.lit_dragons.has(d.net_id):
		d.model.mesh_instance.material_overlay = HuntService.dragon_material()


## A target off the screen: a small circle on the edge toward it.
func _draw_edge() -> void:
	drawn = false
	if targeting == null or targeting.menu_open or not targeting.has_target():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at := targeting.target_centre(true)
	if at == Vector3.INF:
		return
	var spot := HomeMarker.place(camera.unproject_position(at), camera.is_position_behind(at), _canvas.get_viewport_rect().size)
	if not spot[1]:
		return
	var b: PlayerBody = targeting.session.bodies.get(targeting.id) if targeting.kind == Targeting.BODY else null
	var color := DRAGON_COLOR if b is Dragon else CREATURE_COLOR
	_canvas.draw_circle(spot[0], RADIUS, Color(color, ALPHA * 0.6))
	_canvas.draw_arc(spot[0], RADIUS, 0.0, TAU, 24, Color(color, ALPHA), 1.5, true)
	drawn = true
