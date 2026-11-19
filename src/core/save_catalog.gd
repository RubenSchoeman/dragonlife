class_name SaveCatalog
extends RefCounted
## The saved worlds the start menu lists (folders under user://saves): a short
## summary of each, deleting one, and free folder names for new worlds.
## Reads only world.json and players.json (through the migrations).
## See docs/design/menus.md.

## Characters a folder name may not hold (String.is_valid_filename).
const BAD_CHARS: Array[String] = [":", "/", "\\", "?", "*", "\"", "|", "%", "<", ">"]
const MAX_NAME := 40


## Summaries of every save under `root`, newest first. Each is a Dictionary:
## name, dir, seed, saved_at, player, dragon, age_days, generation,
## start_stage, and "error" (non-empty when the save cannot be loaded).
static func list(root: String = WorldSave.SAVES_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for save_name in names(root):
		out.append(summary(root.path_join(save_name)))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["saved_at"] != b["saved_at"]:
			return a["saved_at"] > b["saved_at"]
		return a["name"] < b["name"])
	return out


## Folder names under `root` that hold a world.json (a folder without one is
## not a save, or one still being written).
static func names(root: String = WorldSave.SAVES_DIR) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(root)
	if d == null:
		return out
	for sub in d.get_directories():
		if FileAccess.file_exists(root.path_join(sub).path_join("world.json")):
			out.append(sub)
	out.sort()
	return out


static func summary(dir: String) -> Dictionary:
	var s := {"name": dir.get_file(), "dir": dir, "seed": 0, "saved_at": "", "player": "", "dragon": "", "body": "dragon",
			"age_days": 0.0, "generation": 1, "start_stage": "egg", "error": ""}
	var world := WorldSave.read_json(dir.path_join("world.json"), "world")
	if world.has("error"):
		s["error"] = world["error"]
		return s
	var w: Dictionary = world["data"]
	s["seed"] = int(w.get("seed", 1))
	s["saved_at"] = str(w.get("saved_at", ""))
	s["player"] = str(w.get("player", ""))
	s["start_stage"] = str(w.get("start_stage", "egg"))
	if int(w.get("generator", 0)) != TerrainShape.GENERATOR_VERSION:
		s["error"] = "Made with terrain generator %d; this game has %d" % [int(w.get("generator", 0)), TerrainShape.GENERATOR_VERSION]
		return s
	var players := WorldSave.read_json(dir.path_join("players.json"), "players")
	if players.has("error"):
		s["error"] = players["error"]
		return s
	var pd: Variant = players["data"].get("players", {})
	if not pd is Dictionary:
		s["error"] = "players.json is damaged"
		return s
	# A save from before it named its player: the first one in it.
	if (s["player"] as String).is_empty() and not (pd as Dictionary).is_empty():
		var first: Array = (pd as Dictionary).keys()
		first.sort()
		s["player"] = str(first[0])
	var p: Variant = (pd as Dictionary).get(s["player"], {})
	if p is Dictionary:
		s["dragon"] = str((p as Dictionary).get("dragon", ""))
		s["body"] = str((p as Dictionary).get("body", "dragon"))
		s["age_days"] = float((p as Dictionary).get("age_days", 0.0))
		s["generation"] = int((p as Dictionary).get("generation", 1))
	return s


## "Fire dragon, juvenile, 3 days old, generation 2".
static func describe(s: Dictionary) -> String:
	if not (s["error"] as String).is_empty():
		return "Cannot be loaded: %s" % s["error"]
	if s.get("body", "dragon") == "human":
		return "Human"
	if (s["dragon"] as String).is_empty():
		return "Seed %d, no dragon yet" % s["seed"]
	var def := ContentRegistry.get_def("dragons", StringName(s["dragon"])) as DragonDef
	var species: String = def.display_name if def != null and not def.display_name.is_empty() else (s["dragon"] as String).capitalize()
	var age := float(s["age_days"])
	var stage := GrowthRules.stage_for(age)
	var parts := PackedStringArray([species])
	if stage != null:
		parts.append(String(stage.id))
	var days := floori(age)
	if days == 0:
		parts.append("new")
	else:
		parts.append("%d day%s old" % [days, "" if days == 1 else "s"])
	if int(s["generation"]) > 1:
		parts.append("generation %d" % s["generation"])
	return ", ".join(parts)


## "2026-11-15 14:03" from the save's UTC time, in local time.
static func when(s: Dictionary) -> String:
	var at: String = s["saved_at"]
	if at.is_empty():
		return ""
	var unix := Time.get_unix_time_from_datetime_string(at)
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_datetime_string_from_unix_time(unix + bias * 60, true).left(16)


## Deletes a save folder and the files in it. Only plain names under `root`.
static func delete(save_name: String, root: String = WorldSave.SAVES_DIR) -> Error:
	if save_name.is_empty() or not save_name.is_valid_filename() or save_name.begins_with("."):
		return ERR_INVALID_PARAMETER
	var dir := root.path_join(save_name)
	var d := DirAccess.open(dir)
	if d == null:
		return ERR_FILE_NOT_FOUND
	d.include_hidden = true
	if not d.get_directories().is_empty():
		# Not a save folder: saves hold only files.
		return ERR_INVALID_DATA
	for file in d.get_files():
		var err := d.remove(file)
		if err != OK:
			return err
	return DirAccess.remove_absolute(dir)


## A name typed by the player made into a folder name ("" when nothing is left).
static func clean_name(text: String) -> String:
	var out := text.strip_edges()
	for c in BAD_CHARS:
		out = out.replace(c, "")
	while out.begins_with("."):
		out = out.substr(1)
	return out.strip_edges().left(MAX_NAME).strip_edges()


## `wanted`, or "wanted 2", "wanted 3"... whichever is not in `taken`
## (compared without case: some file systems do not tell them apart).
static func unique_name(wanted: String, taken: PackedStringArray) -> String:
	var lower := PackedStringArray()
	for t in taken:
		lower.append(t.to_lower())
	if not lower.has(wanted.to_lower()):
		return wanted
	var n := 2
	while lower.has(("%s %d" % [wanted, n]).to_lower()):
		n += 1
	return "%s %d" % [wanted, n]


## The game a summary loads: singleplayer, its player and dragon.
static func config_for(s: Dictionary) -> NetConfig:
	var c := NetConfig.new()
	c.save_name = s["name"]
	c.world_seed = int(s["seed"])
	if not (s["player"] as String).is_empty():
		c.player_name = s["player"]
	if not (s["dragon"] as String).is_empty():
		c.dragon_type = StringName(s["dragon"])
	c.start_stage = StringName(s["start_stage"])
	c.body_kind = StringName(s.get("body", "dragon"))
	return c
