class_name EmoteIcons
extends Node3D
## The word over a dragon's head when it sends an emote ("follow me!"),
## seen by everyone near it (EmoteService.shown). Billboard Label3Ds that
## follow the dragon and fade after EmoteRules.ICON_SECONDS. Drawing only;
## made only where there is a screen. See docs/design/kin.md, "Task c2 — plan".

const COLOR := Color(1.0, 0.95, 0.75)
const CALL_COLOR := Color(1.0, 0.6, 0.7)

var targeting: Targeting
## net id -> {label: Label3D, left: float}
var _shown := {}


func _init(p_targeting: Targeting = null) -> void:
	targeting = p_targeting
	name = "EmoteIcons"
	top_level = true


func show_emote(id: int, emote: StringName) -> void:
	var entry: Dictionary = _shown.get(id, {})
	var label: Label3D = entry.get("label")
	if label == null:
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = true
		label.pixel_size = 0.0012
		label.font_size = 40
		label.outline_size = 10
		label.render_priority = 2
		add_child(label)
	label.text = EmoteRules.icon(emote)
	label.modulate = CALL_COLOR if emote == EmoteRules.MATING_CALL else COLOR
	_shown[id] = {"label": label, "left": EmoteRules.ICON_SECONDS}
	_place(id, label)


## How many icons are up (tests).
func count() -> int:
	return _shown.size()


func _process(delta: float) -> void:
	for id: int in _shown.keys():
		var entry: Dictionary = _shown[id]
		var label: Label3D = entry["label"]
		entry["left"] = float(entry["left"]) - delta
		if entry["left"] <= 0.0 or not _place(id, label):
			label.queue_free()
			_shown.erase(id)
			continue
		label.modulate.a = clampf(float(entry["left"]) / 0.6, 0.0, 1.0)


## Puts the label over the dragon's head; false when the dragon is gone.
func _place(id: int, label: Label3D) -> bool:
	var b: PlayerBody = targeting.session.bodies.get(id)
	if b == null or not is_instance_valid(b):
		return false
	label.global_position = Targeting.body_centre(b) + Vector3.UP * (Targeting.body_radius(b) * 1.5 + 1.0)
	return true
