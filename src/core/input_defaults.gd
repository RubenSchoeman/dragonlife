class_name InputDefaults
extends RefCounted
## Default key bindings. Game code only uses these action names; the options
## menu (Phase 12) will rebind them.

const KEYS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"ascend": KEY_SPACE,
	"descend": KEY_C,
	"sprint": KEY_SHIFT,
}


## Adds any missing action with its default key. Safe to call more than once.
static func apply() -> void:
	for action: String in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var event := InputEventKey.new()
		event.physical_keycode = KEYS[action]
		InputMap.action_add_event(action, event)
