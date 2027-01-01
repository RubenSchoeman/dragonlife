class_name InputDefaults
extends RefCounted
## Default key bindings. Game code only uses these action names; the
## player's overrides are KeyBindings (the Options screen's Controls page).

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
	# Dragon: hold to dig where the camera aims. Human: get on or off a tame horse.
	"dig": KEY_E,
	# Dragon: hold to eat food in front of the mouth, or drink at water.
	"eat": KEY_F,
	# Dragon: tail sweep (hits behind and beside; levels the ground).
	"tail": KEY_Z,
	# Dragon: wing gust (blows back and knocks down what is in front).
	"gust": KEY_V,
	# Dragon: hold to use the species' ability (breath; a shot per press).
	"ability": KEY_Q,
	# Dragon: tap to look at the spot as a nesting place, hold to build a nest.
	"nest": KEY_N,
	# Dragon: tap to target what the aim dot is on (tap at nothing to clear).
	"target": KEY_R,
	# Dragon: opens and closes the call wheel (emotes) for the dragon targeted.
	"call_wheel": KEY_T,
	# Dragon: the hunt sense (animals and wild dragons near glow for a while).
	"hunt": KEY_H,
	# Dragon: night vision on / off (sees in the dark of night and caves).
	"night_vision": KEY_G,
	# Human: take up the next weapon.
	"switch_weapon": KEY_X,
	# Time menu (singleplayer): pause / play, faster, slower.
	"time_pause": KEY_P,
	"time_faster": KEY_BRACKETRIGHT,
	"time_slower": KEY_BRACKETLEFT,
	# Opens and closes the upgrade screen.
	"upgrades": KEY_U,
	"toggle_freecam": KEY_F3,
	# Opens the on-screen debug console.
	"toggle_console": KEY_QUOTELEFT,
}

const MOUSE_BUTTONS := {
	"zoom_in": MOUSE_BUTTON_WHEEL_UP,
	"zoom_out": MOUSE_BUTTON_WHEEL_DOWN,
	# Dragon: bite; hold to grip and carry, or to cling to a tree. Human: attack (hold to draw a bow).
	"bite": MOUSE_BUTTON_LEFT,
	# Dragon: claw strike. Human: hold to block.
	"claw": MOUSE_BUTTON_RIGHT,
	# Dragon: hold while gliding to tuck the wings in (a fast stoop).
	"tuck_wings": MOUSE_BUTTON_MIDDLE,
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


## The key (or button) first bound to `action`, as text ("U"), for hints.
static func key_name(action: String) -> String:
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			var b := KeyBindings.of_event(event)
			if b != 0:
				return KeyBindings.shown(b)
	var d := KeyBindings.default_of(action)
	return KeyBindings.shown(d) if d != 0 else action
