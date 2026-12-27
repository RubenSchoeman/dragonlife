class_name WorldSettings
extends RefCounted
## Per-world ratios (difficulty) and creative mode. Saved with the world;
## every rule that can be tuned multiplies by one of these (CLAUDE.md rule 5).
## See docs/design/vitals.md.

## Ratio names, in the order they are listed.
const RATIOS: Array[String] = ["hunger", "thirst", "stamina_cost", "damage_taken", "damage_dealt", "dig_power", "ability_cost", "growth_speed", "pvp", "xp_gain", "raids", "storms", "storm_wind"]
const PRESETS := {
	"easy": {"hunger": 0.5, "thirst": 0.5, "stamina_cost": 0.7, "damage_taken": 0.5, "damage_dealt": 1.0, "raids": 0.5},
	"normal": {"hunger": 1.0, "thirst": 1.0, "stamina_cost": 1.0, "damage_taken": 1.0, "damage_dealt": 1.0, "raids": 1.0},
	"hard": {"hunger": 1.5, "thirst": 1.5, "stamina_cost": 1.2, "damage_taken": 1.5, "damage_dealt": 0.8, "raids": 1.5},
}
const MAX_RATIO := 100.0

var hunger := 1.0
var thirst := 1.0
var stamina_cost := 1.0
var damage_taken := 1.0
var damage_dealt := 1.0
var dig_power := 1.0
## Ability bar spent by abilities.
var ability_cost := 1.0
var growth_speed := 1.0
## Damage players' dragons do to each other (0 = none, and no burning,
## slowing or pushing either).
var pvp := 1.0
## Experience earned (0 = no levelling; docs/design/levelling.md).
var xp_gain := 1.0
## Size of castle raids on nests (0 = no raids; docs/design/raids.md).
var raids := 1.0
## How often storms come on their own (0 = only from the console;
## docs/design/storms.md).
var storms := 1.0
## How hard a storm's wind pushes fliers (0 = not at all).
var storm_wind := 1.0
## No drain and no damage (the ratios read as 0 through `effective()`).
var creative := false


## The ratios the rules should use: creative mode zeroes drain and damage.
func effective() -> WorldSettings:
	var e := copy()
	if creative:
		e.hunger = 0.0
		e.thirst = 0.0
		e.stamina_cost = 0.0
		e.damage_taken = 0.0
		e.ability_cost = 0.0
	return e


func copy() -> WorldSettings:
	var s := WorldSettings.new()
	s.from_dict(to_dict())
	return s


func to_dict() -> Dictionary:
	var d := {}
	for r in RATIOS:
		d[r] = get(r)
	d["creative"] = creative
	return d


## Reads known keys; missing or bad ones keep their current value.
func from_dict(d: Dictionary) -> void:
	for r in RATIOS:
		if d.has(r) and (d[r] is float or d[r] is int):
			set(r, clampf(float(d[r]), 0.0, MAX_RATIO))
	if d.has("creative"):
		creative = bool(d["creative"])


## Sets one setting from text. Returns "" or an error.
func set_text(setting: String, text: String) -> String:
	if setting == "creative":
		if text not in ["on", "off", "true", "false", "1", "0"]:
			return "creative takes on or off"
		creative = text in ["on", "true", "1"]
		return ""
	if setting not in RATIOS:
		return "Unknown setting %s (known: %s, creative)" % [setting, ", ".join(RATIOS)]
	if not text.is_valid_float() or text.to_float() < 0.0 or text.to_float() > MAX_RATIO:
		return "%s takes a ratio from 0 to %d (1 = normal)" % [setting, int(MAX_RATIO)]
	set(setting, text.to_float())
	return ""


func apply_preset(preset: String) -> bool:
	if not PRESETS.has(preset):
		return false
	from_dict(PRESETS[preset])
	return true


## The preset these settings match, or "custom".
func preset_name() -> String:
	for p: String in PRESETS:
		var match_all := true
		for k: String in PRESETS[p]:
			if not is_equal_approx(get(k), PRESETS[p][k]):
				match_all = false
		if match_all:
			return p
	return "custom"


func describe() -> String:
	var parts := PackedStringArray()
	for r in RATIOS:
		parts.append("%s %s" % [r, str(snappedf(get(r), 0.01))])
	parts.append("creative %s" % ("on" if creative else "off"))
	return "Difficulty %s: %s" % [preset_name(), ", ".join(parts)]
