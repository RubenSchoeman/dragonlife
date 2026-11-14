class_name InputDefaults
extends RefCounted
## Default key bindings. Game code only uses these action names; the options
## menu (Phase 12) will rebind them.

const KEYS := {
	"move_forward": KEY_W,
	"move_back": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"sprint": KEY_SHIFT,
	# Dragon: take off / flap / swim up.
	"flap": KEY_SPACE,
	# Dragon: dive / swim down. Free camera: move down.
	"descend": KEY_C,
	# Free camera: move up.
	"ascend": KEY_SPACE,
	# Dragon: hold to dig where the camera aims.
	"dig": KEY_E,
	# Dragon: hold to eat food in front of the mouth, or drink at water.
	"eat": KEY_F,
	# Dragon: hold to use the species' ability (breath; a shot per press).
	"ability": KEY_Q,
	# Dragon: tap to look at the spot as a nesting place, hold to build a nest.
	"nest": KEY_N,
	# Dragon: courtship display (rear, spread the wings, call).
	"display": KEY_R,
	# Time menu (singleplayer): pause / play, faster, slower.
	"time_pause": KEY_P,
	"time_faster": KEY_BRACKETRIGHT,
	"time_slower": KEY_BRACKETLEFT,
	"toggle_freecam": KEY_F3,
	# Opens the on-screen debug console.
	"toggle_console": KEY_QUOTELEFT,
}

const MOUSE_BUTTONS := {
	"zoom_in": MOUSE_BUTTON_WHEEL_UP,
	"zoom_out": MOUSE_BUTTON_WHEEL_DOWN,
	# Dragon: bite; hold to grip and carry, or to cling to a tree.
	"bite": MOUSE_BUTTON_LEFT,
	# Dragon: claw strike.
	"claw": MOUSE_BUTTON_RIGHT,
}


## Adds any missing action with its default binding. Safe to call more than once.
static func apply() -> void:
	for action: String in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var event := InputEventKey.new()
		event.physical_keycode = KEYS[action]
		InputMap.action_add_event(action, event)
	for action: String in MOUSE_BUTTONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTONS[action]
		InputMap.action_add_event(action, event)


## Every action this file defines.
static func actions() -> PackedStringArray:
	var out := PackedStringArray(KEYS.keys())
	out.append_array(PackedStringArray(MOUSE_BUTTONS.keys()))
	return out
