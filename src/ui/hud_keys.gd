class_name HudKeys
extends RefCounted
## Short key names for the HUD's action slots ("Left mouse" -> "LMB").
## See docs/design/rpg_hud.md.

const SHORT := {
	"Left mouse": "LMB", "Right mouse": "RMB", "Middle mouse": "MMB",
	"Wheel up": "Wh↑", "Wheel down": "Wh↓", "Wheel left": "Wh←", "Wheel right": "Wh→",
	"Mouse 4": "M4", "Mouse 5": "M5", "Shift": "Sh", "Control": "Ctrl", "Space": "Spc",
	"Escape": "Esc", "Tab": "Tab", "Enter": "Ent", "Backspace": "Bksp",
}
## Longer than this many characters is cut.
const MAX_CHARS := 4


## `text` (a key name, as KeyBindings.shown gives) made short for a slot.
static func short(text: String) -> String:
	var out: String = SHORT.get(text, text)
	return out if out.length() <= MAX_CHARS else out.substr(0, MAX_CHARS)


## The short key of InputMap action `action`.
static func of(action: String) -> String:
	return short(InputDefaults.key_name(action))
