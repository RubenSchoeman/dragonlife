class_name WorldSave
extends RefCounted
## One saved world: a folder `user://saves/<name>/` holding world.json,
## players.json, entities.json, nests.json, castles.json, farms.json and edits.bin. Plain data plus reading and
## writing; Session fills it and applies it. Each file is written to a .tmp
## first and then renamed over the old one. See docs/design/digging.md.

const SAVES_DIR := "user://saves"
const EDITS_MAGIC := "DLED"

var dir := ""
var world_seed := 1
var generator := TerrainShape.GENERATOR_VERSION
## WorldSettings.to_dict(): difficulty ratios and creative mode.
var settings := WorldSettings.new().to_dict()
var world_seconds := 0.0
var time_scale := 1.0
## WeatherState.to_dict(): the weather set from the console ({} = none).
var weather := {}
## StormState.to_dict(): the storm, and when the last one ended ({} = none).
var storm := {}
## FireField.to_save(): burnt plants and charred ground ({} = none).
var fire := {}
## Player name -> {"dragon": String, "position": Vector3, "yaw": float,
## "vitals": Vitals.to_dict() (empty = full)}.
var players := {}
var entities := []
## NestService.to_save(): the nests players built (docs/design/nesting.md).
var nests := {"next_id": 1, "nests": []}
## GarrisonService.to_save(): castle id -> {"garrison": {role: count}}, only
## castles that differ from the seed (docs/design/humans.md).
var castles := {}
## FarmAnimalService.to_save(): farm id -> {"pens": {kind: heads left},
## "produce": {kind: [stock, at]}}, only farms that differ from the seed
## (docs/design/farms.md, "Phase 25").
var farms := {}
## Packed DigOps (EditLog.pack_range).
var edits := PackedByteArray()
var saved_at := ""
## The local player of the game that saved it ("" for a dedicated server):
## loading from the menu plays as this player.
var player := ""
## What new players and new lives start as (a growth stage id).
var start_stage := "egg"


func _init(p_dir: String = "") -> void:
	dir = p_dir


static func named(save_name: String) -> WorldSave:
	return WorldSave.new(SAVES_DIR.path_join(save_name))


func exists() -> bool:
	return FileAccess.file_exists(dir.path_join("world.json"))


func write() -> Error:
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		return err
	saved_at = Time.get_datetime_string_from_system(true)
	var player_data := {}
	for player_name: String in players:
		var p: Dictionary = players[player_name]
		var pos: Vector3 = p.get("position", Vector3.ZERO)
		var record := {"dragon": str(p.get("dragon", "")), "elements": p.get("elements", [str(p.get("dragon", ""))]),
				"chosen": str(p.get("chosen", p.get("dragon", ""))), "position": [pos.x, pos.y, pos.z], "yaw": float(p.get("yaw", 0.0)), "vitals": p.get("vitals", {}),
				"age_days": float(p.get("age_days", 0.0)), "generation": int(p.get("generation", 1)),
				"xp": float(p.get("xp", 0.0)), "upgrades": p.get("upgrades", {}), "body": str(p.get("body", "dragon"))}
		var human: Dictionary = p.get("human", {})
		if not human.is_empty():
			var hp: Vector3 = human.get("position", Vector3.ZERO)
			record["human"] = {"position": [hp.x, hp.y, hp.z], "yaw": float(human.get("yaw", 0.0)), "vitals": human.get("vitals", {})}
		player_data[player_name] = record
	var files := {
		"world.json": _json({
			"format": SaveMigrations.current("world"),
			"generator": generator,
			"seed": world_seed,
			"settings": settings,
			"world_seconds": world_seconds,
			"time_scale": time_scale,
			"weather": weather,
			"storm": storm,
			"fire": fire,
			"saved_at": saved_at,
			"player": player,
			"start_stage": start_stage,
		}),
		"players.json": _json({"format": SaveMigrations.current("players"), "players": player_data}),
		"entities.json": _json({"format": SaveMigrations.current("entities"), "entities": entities}),
		"nests.json": _json({"format": SaveMigrations.current("nests"), "next_id": int(nests.get("next_id", 1)), "nests": nests.get("nests", [])}),
		"castles.json": _json({"format": SaveMigrations.current("castles"), "castles": castles}),
		"farms.json": _json({"format": SaveMigrations.current("farms"), "farms": farms}),
		"edits.bin": _pack_edits(),
	}
	# world.json last: a folder without it is not a save yet.
	for file_name: String in ["players.json", "entities.json", "nests.json", "castles.json", "farms.json", "edits.bin", "world.json"]:
		err = _write_atomic(dir.path_join(file_name), files[file_name])
		if err != OK:
			return err
	return OK


## Reads a save folder. Returns {"save": WorldSave} or {"error": String}.
static func read(p_dir: String) -> Dictionary:
	var s := WorldSave.new(p_dir)
	var world := read_json(p_dir.path_join("world.json"), "world")
	if world.has("error"):
		return world
	var w: Dictionary = world["data"]
	s.generator = int(w.get("generator", 0))
	if s.generator != TerrainShape.GENERATOR_VERSION:
		return {"error": "The save was made with terrain generator %d; this game has %d" % [s.generator, TerrainShape.GENERATOR_VERSION]}
	s.world_seed = int(w.get("seed", 1))
	s.settings.merge(w.get("settings", {}), true)
	s.world_seconds = float(w.get("world_seconds", 0.0))
	s.time_scale = float(w.get("time_scale", 1.0))
	var weather: Variant = w.get("weather", {})
	s.weather = weather if weather is Dictionary else {}
	var storm_d: Variant = w.get("storm", {})
	s.storm = storm_d if storm_d is Dictionary else {}
	var fire_d: Variant = w.get("fire", {})
	s.fire = fire_d if fire_d is Dictionary else {}
	s.saved_at = str(w.get("saved_at", ""))
	s.player = str(w.get("player", ""))
	s.start_stage = str(w.get("start_stage", "egg"))

	var players := read_json(p_dir.path_join("players.json"), "players")
	if players.has("error"):
		return players
	var pd: Dictionary = players["data"].get("players", {})
	for player_name: String in pd:
		var p: Dictionary = pd[player_name]
		var a: Array = p.get("position", [0, 0, 0])
		var vitals: Variant = p.get("vitals", {})
		s.players[player_name] = {"dragon": str(p.get("dragon", "")), "elements": p.get("elements", [str(p.get("dragon", ""))]),
				"chosen": str(p.get("chosen", p.get("dragon", ""))), "position": Vector3(a[0], a[1], a[2]), "yaw": float(p.get("yaw", 0.0)),
				"vitals": vitals if vitals is Dictionary else {}, "age_days": float(p.get("age_days", 0.0)),
				"generation": int(p.get("generation", 1)), "xp": float(p.get("xp", 0.0)),
				"upgrades": p.get("upgrades", {}) if p.get("upgrades", {}) is Dictionary else {},
				"body": str(p.get("body", "dragon"))}
		var human: Variant = p.get("human", {})
		if human is Dictionary and not (human as Dictionary).is_empty():
			var ha: Array = (human as Dictionary).get("position", [0, 0, 0])
			var hv: Variant = (human as Dictionary).get("vitals", {})
			s.players[player_name]["human"] = {"position": Vector3(ha[0], ha[1], ha[2]), "yaw": float((human as Dictionary).get("yaw", 0.0)),
					"vitals": hv if hv is Dictionary else {}}

	var entities := read_json(p_dir.path_join("entities.json"), "entities")
	if entities.has("error"):
		return entities
	s.entities = entities["data"].get("entities", [])

	# Saves from before Phase 10 have no nests.json: no nests were built.
	if FileAccess.file_exists(p_dir.path_join("nests.json")):
		var nests := read_json(p_dir.path_join("nests.json"), "nests")
		if nests.has("error"):
			return nests
		s.nests = {"next_id": int(nests["data"].get("next_id", 1)), "nests": nests["data"].get("nests", [])}

	# Saves from before Phase 16 have no castles.json: every castle is full.
	if FileAccess.file_exists(p_dir.path_join("castles.json")):
		var castles := read_json(p_dir.path_join("castles.json"), "castles")
		if castles.has("error"):
			return castles
		var c: Variant = castles["data"].get("castles", {})
		s.castles = c if c is Dictionary else {}

	# Saves from before Phase 25 have no farms.json: every farm is untouched.
	if FileAccess.file_exists(p_dir.path_join("farms.json")):
		var farms := read_json(p_dir.path_join("farms.json"), "farms")
		if farms.has("error"):
			return farms
		var f: Variant = farms["data"].get("farms", {})
		s.farms = f if f is Dictionary else {}

	var edits := _read_edits(p_dir.path_join("edits.bin"))
	if edits.has("error"):
		return edits
	s.edits = edits["data"]
	return {"save": s}


func describe() -> String:
	return "%s: seed %d, saved %s, %d players, %d entities, %d nests, %d castles changed, %d farms changed, %d edits" % [
			ProjectSettings.globalize_path(dir), world_seed, saved_at, players.size(), entities.size(), (nests.get("nests", []) as Array).size(),
			castles.size(), farms.size(), edits.size() / DigOp.SIZE]


static func _json(data: Dictionary) -> PackedByteArray:
	return JSON.stringify(data, "\t").to_utf8_buffer()


static func _write_atomic(path: String, bytes: PackedByteArray) -> Error:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(bytes)
	f.close()
	return DirAccess.rename_absolute(tmp, path)


static func read_json(path: String, kind: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "%s is missing" % path.get_file()}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return {"error": "%s is damaged" % path.get_file()}
	return SaveMigrations.upgrade(kind, parsed)


## edits.bin: "DLED", format u16, op count u32, raw size u32, zstd data.
func _pack_edits() -> PackedByteArray:
	var head := PackedByteArray()
	head.resize(14)
	head.encode_u8(0, EDITS_MAGIC.unicode_at(0))
	head.encode_u8(1, EDITS_MAGIC.unicode_at(1))
	head.encode_u8(2, EDITS_MAGIC.unicode_at(2))
	head.encode_u8(3, EDITS_MAGIC.unicode_at(3))
	head.encode_u16(4, SaveMigrations.current("edits"))
	head.encode_u32(6, edits.size() / DigOp.SIZE)
	head.encode_u32(10, edits.size())
	head.append_array(edits.compress(FileAccess.COMPRESSION_ZSTD))
	return head


static func _read_edits(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "edits.bin is missing"}
	var buf := FileAccess.get_file_as_bytes(path)
	if buf.size() < 14 or buf.slice(0, 4).get_string_from_ascii() != EDITS_MAGIC:
		return {"error": "edits.bin is damaged"}
	var version := buf.decode_u16(4)
	if version > SaveMigrations.current("edits"):
		return {"error": "edits.bin was saved by a newer version of the game"}
	var count := buf.decode_u32(6)
	var raw_size := buf.decode_u32(10)
	var raw := buf.slice(14).decompress(raw_size, FileAccess.COMPRESSION_ZSTD) if raw_size > 0 else PackedByteArray()
	if raw.size() != raw_size or raw_size != count * DigOp.SIZE:
		return {"error": "edits.bin is damaged"}
	# Binary upgrades by `version`: 1 → 2 changes no bytes
	# (SaveMigrations._edits_1_to_2).
	return {"data": raw}
