class_name KeyBindings
extends RefCounted
## The player's key bindings: an override per action on top of
## InputDefaults, kept in options.cfg (section `keys`). A binding is an int:
## a physical key code (> 0) or a mouse button as its negative index (< 0).
## `rebind` keeps every action on its own key by swapping with the action
## that had the new key; `flap` and `ascend` share a key on purpose and are
## rebound together. See docs/design/menus.md, "Key rebinding".

const SECTION := "keys"
## Actions that share one key on purpose (rebound and swapped together).
const GROUPS: Array = [["flap", "ascend"]]
## The actions on the Controls page, in order, with their names. `ascend`
## follows `flap` and is not listed.
const LABELS := {
	"move_forward": "Forward",
	"move_back": "Back",
	"move_left": "Left",
	"move_right": "Right",
	"sprint": "Sprint",
	"flap": "Take off / flap / swim up",
	"descend": "Dive / swim down",
	"tuck_wings": "Tuck wings (fast dive)",
	"bite": "Bite / grip; human: attack",
	"claw": "Claw; human: block",
	"tail": "Tail sweep",
	"gust": "Wing gust",
	"ability": "Ability (breath)",
	"dig": "Dig; human: get on / off a horse",
	"eat": "Eat / drink",
	"nest": "Nest",
	"target": "Target",
	"call_wheel": "Dragon call wheel",
	"hunt": "Hunt sense",
	"night_vision": "Night vision",
	"switch_weapon": "Human: next weapon",
	"zoom_in": "Zoom in",
	"zoom_out": "Zoom out",
	"upgrades": "Upgrades",
	"time_pause": "Pause / play time",
	"time_faster": "Time faster",
	"time_slower": "Time slower",
	"toggle_console": "Console",
	"toggle_freecam": "Free camera",
}
## Mouse button index -> name.
const MOUSE_NAMES := {
	1: "Left mouse", 2: "Right mouse", 3: "Middle mouse", 4: "Wheel up", 5: "Wheel down",
	6: "Wheel left", 7: "Wheel right", 8: "Mouse 4", 9: "Mouse 5",
}
## Keys whose engine names read badly on screen.
const SHORT_NAMES := {"BracketLeft": "[", "BracketRight": "]", "QuoteLeft": "`", "Apostrophe": "'",
		"Semicolon": ";", "Comma": ",", "Period": ".", "Slash": "/", "BackSlash": "\\", "Minus": "-", "Equal": "="}
## Actions renamed since a file may have been written: old name -> new.
const RENAMED := {"display": "target"}
## Actions added since a file may have been written: when the player had
## already put another action on such an action's default key, it moves to a
## key that became free (`_make_room`) instead of the file being dropped.
const ADDED: Array[String] = ["call_wheel"]
## Esc opens the pause menu and cancels a rebinding; it cannot be bound.
const RESERVED: Array[int] = [KEY_ESCAPE]

## action -> binding, only where it differs from the default.
var overrides := {}


## The actions listed on the Controls page, in order.
static func listed() -> PackedStringArray:
	return PackedStringArray(LABELS.keys())


static func label_of(action: String) -> String:
	return LABELS.get(action, action.capitalize())


static func default_of(action: String) -> int:
	if InputDefaults.KEYS.has(action):
		return InputDefaults.KEYS[action]
	if InputDefaults.MOUSE_BUTTONS.has(action):
		return -int(InputDefaults.MOUSE_BUTTONS[action])
	return 0


## `action` and the actions that share its key on purpose.
static func group_of(action: String) -> PackedStringArray:
	for g: Array in GROUPS:
		if g.has(action):
			return PackedStringArray(g)
	return PackedStringArray([action])


func binding_of(action: String) -> int:
	return overrides.get(action, default_of(action))


func copy() -> KeyBindings:
	var k := KeyBindings.new()
	k.overrides = overrides.duplicate()
	return k


func reset() -> void:
	overrides.clear()


func _put(action: String, binding: int) -> void:
	if binding == default_of(action):
		overrides.erase(action)
	else:
		overrides[action] = binding


## Binds `action` (and its group) to `binding`. An action that had it gets
## `action`'s old key. Returns the actions that were swapped (empty when
## nothing else had the key, or when the binding cannot be used).
func rebind(action: String, binding: int) -> PackedStringArray:
	var swapped := PackedStringArray()
	if not usable(binding) or default_of(action) == 0:
		return swapped
	var old := binding_of(action)
	if binding == old:
		return swapped
	var group := group_of(action)
	for other in InputDefaults.actions():
		if not group.has(other) and binding_of(other) == binding:
			swapped.append(other)
	for a in group:
		_put(a, binding)
	for other in swapped:
		_put(other, old)
	return swapped


## Pairs of actions that share a key without being a group.
func conflicts() -> Array:
	var out := []
	var actions := InputDefaults.actions()
	for i in actions.size():
		for j in range(i + 1, actions.size()):
			if binding_of(actions[i]) == binding_of(actions[j]) and not group_of(actions[i]).has(actions[j]):
				out.append([actions[i], actions[j]])
	return out


## Whether a binding can be given to an action.
static func usable(binding: int) -> bool:
	if binding > 0:
		return not RESERVED.has(binding)
	return binding < 0 and MOUSE_NAMES.has(-binding)


## The binding of a key or mouse button press, or 0 (anything else, a
## release, a repeat).
static func from_event(event: InputEvent) -> int:
	if not event.is_pressed() or event.is_echo():
		return 0
	return of_event(event)


## The binding of an action's InputMap event (0 when it has none).
static func of_event(event: InputEvent) -> int:
	var key := event as InputEventKey
	if key != null:
		return key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	var button := event as InputEventMouseButton
	if button != null:
		return -int(button.button_index)
	return 0


static func event_for(binding: int) -> InputEvent:
	if binding > 0:
		var key := InputEventKey.new()
		key.physical_keycode = binding as Key
		return key
	var button := InputEventMouseButton.new()
	button.button_index = (-binding) as MouseButton
	return button


## A binding as text for the screen and the file ("W", "Space", "Left mouse").
static func name_of(binding: int) -> String:
	if binding > 0:
		return OS.get_keycode_string(binding as Key)
	if binding < 0:
		return MOUSE_NAMES.get(-binding, "Mouse %d" % -binding)
	return ""


## A binding as the player reads it ("]" rather than "BracketRight").
static func shown(binding: int) -> String:
	var text := name_of(binding)
	return SHORT_NAMES.get(text, text)


## The binding named by `text` (as `name_of` writes it), or 0.
static func parse(text: String) -> int:
	for b: int in MOUSE_NAMES:
		if MOUSE_NAMES[b] == text:
			return -b
	if text.is_empty():
		return 0
	return OS.find_keycode_from_string(text)


func write_to(cfg: ConfigFile) -> void:
	for action: String in overrides:
		cfg.set_value(SECTION, action, name_of(overrides[action]))


## Reads the file's overrides; unknown actions and keys are skipped. If
## what is left would put two actions on one key, all are dropped.
func read_from(cfg: ConfigFile) -> void:
	overrides.clear()
	if not cfg.has_section(SECTION):
		return
	for key in cfg.get_section_keys(SECTION):
		var text: Variant = cfg.get_value(SECTION, key)
		var action: String = RENAMED.get(key, key)
		if default_of(action) == 0 or not text is String:
			continue
		var b := parse(text)
		if usable(b):
			_put(action, b)
	# A group is one binding: take the first member's.
	for g: Array in GROUPS:
		for a: String in g:
			_put(a, binding_of(g[0]))
	for a in ADDED:
		if not cfg.has_section_key(SECTION, a):
			_make_room(a)
	if not conflicts().is_empty():
		push_warning("options.cfg: key bindings share keys %s; using the defaults" % [conflicts()])
		overrides.clear()


## Moves `action`, not in the file, off a key the player gave to another
## action: to that one's default key, or, when that is taken as well, to the
## default of the action that took it, and so on.
func _make_room(action: String) -> void:
	var key := default_of(action)
	for i in InputDefaults.actions().size():
		var holder := _other_on(key, action)
		if holder.is_empty():
			_put(action, key)
			return
		if default_of(holder) == key:
			return  # on its own default: nothing came free
		key = default_of(holder)


## The action other than `action` bound to `binding`, or "".
func _other_on(binding: int, action: String) -> String:
	for other in InputDefaults.actions():
		if other != action and binding_of(other) == binding:
			return other
	return ""


## Writes every action's binding to the InputMap (the defaults, then the
## overrides).
func apply() -> void:
	for action in InputDefaults.actions():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, event_for(binding_of(action)))
