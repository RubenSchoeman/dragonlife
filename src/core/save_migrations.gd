class_name SaveMigrations
extends RefCounted
## Upgrades save files written by older versions of the game. Each save file
## carries a "format" number; for every format step there is one function
## here that turns version n into n + 1. Never edit a step once released;
## add a new one. See docs/design/digging.md (Saves).

## File kind -> steps; steps[i] upgrades format i + 1 to i + 2.
## Format 1 is the first.
static var STEPS := {
	"world": [_world_1_to_2, _world_2_to_3, _world_3_to_4, _world_4_to_5, _world_5_to_6, _world_6_to_7],
	"players": [_players_1_to_2, _players_2_to_3, _players_3_to_4, _players_4_to_5, _players_5_to_6, _players_6_to_7],
	"entities": [_entities_1_to_2, _entities_2_to_3],
	# edits.bin (binary; WorldSave._read_edits): format 2 (tail sweep) may
	# hold level ops, which an older game must refuse rather than drop.
	"edits": [_edits_1_to_2],
	# nests.json (Phase 10): the nests players built. Format 1 is the first.
	"nests": [_nests_1_to_2, _nests_2_to_3, _nests_3_to_4, _nests_4_to_5, _nests_5_to_6],
	# castles.json (Phase 16): castles that differ from the seed. Format 1 is the first.
	"castles": [_castles_1_to_2, _castles_2_to_3, _castles_3_to_4],
	# farms.json (Phase 25): farms that differ from the seed. Format 1 is the first.
	"farms": [_farms_1_to_2, _farms_2_to_3],
}


## The current format of a file kind (1 + number of steps).
static func current(kind: String) -> int:
	return 1 + (STEPS.get(kind, []) as Array).size()


## Brings `data` (with a "format" key) up to the current format of `kind`.
## Returns {"data": Dictionary} or {"error": String}.
static func upgrade(kind: String, data: Dictionary) -> Dictionary:
	return run_steps(data, STEPS.get(kind, []), kind)


## The upgrade itself, with the steps given (testable with made-up steps).
static func run_steps(data: Dictionary, steps: Array, kind: String = "file") -> Dictionary:
	var latest := 1 + steps.size()
	var version := int(data.get("format", 0))
	if version < 1:
		return {"error": "%s has no format number" % kind}
	if version > latest:
		return {"error": "%s was saved by a newer version of the game (format %d, this game knows %d)" % [kind, version, latest]}
	var out := data.duplicate(true)
	while version < latest:
		out = (steps[version - 1] as Callable).call(out)
		version += 1
		out["format"] = version
	return {"data": out}


# --- Steps (never edit a released one) ---------------------------------------

## Edits 2 (feature/tail-sweep): DigOp.Kind.LEVEL may appear. The bytes of a
## format-1 file are the same (only digs); nothing to change.
static func _edits_1_to_2(d: Dictionary) -> Dictionary:
	return d


## World 2 (Phase 5): `settings` holds every difficulty ratio and creative
## mode, not only dig_power. Format-1 worlds get the defaults.
static func _world_1_to_2(d: Dictionary) -> Dictionary:
	var settings := {"hunger": 1.0, "thirst": 1.0, "stamina_cost": 1.0, "damage_taken": 1.0,
			"damage_dealt": 1.0, "dig_power": 1.0, "growth_speed": 1.0, "creative": false}
	var old: Variant = d.get("settings", {})
	if old is Dictionary:
		settings.merge(old, true)
	d["settings"] = settings
	return d


## World 3 (Phase 12): `player` (the local player who saved it, played when
## the save is loaded from the menu) and `start_stage` (what new lives start
## as; before, the command line only). Older worlds: nobody, eggs.
static func _world_2_to_3(d: Dictionary) -> Dictionary:
	if not d.has("player"):
		d["player"] = ""
	if not d.has("start_stage"):
		d["start_stage"] = "egg"
	return d


## World 4 (Phase 21): the `raids` ratio (raid size). A world whose ratios
## match the easy or hard preset of the time gets that preset's value (so it
## still reads as that preset), any other 1.
static func _world_3_to_4(d: Dictionary) -> Dictionary:
	var settings: Variant = d.get("settings", {})
	if not settings is Dictionary:
		settings = {}
	if not (settings as Dictionary).has("raids"):
		var raids := 1.0
		var presets := {
			0.5: {"hunger": 0.5, "thirst": 0.5, "stamina_cost": 0.7, "damage_taken": 0.5, "damage_dealt": 1.0},
			1.5: {"hunger": 1.5, "thirst": 1.5, "stamina_cost": 1.2, "damage_taken": 1.5, "damage_dealt": 0.8},
		}
		for value: float in presets:
			var all := true
			for k: String in presets[value]:
				var v: Variant = settings.get(k, 1.0)
				if not (v is float or v is int) or not is_equal_approx(float(v), float(presets[value][k])):
					all = false
			if all:
				raids = value
		settings["raids"] = raids
	d["settings"] = settings
	return d


## World 5 (side branch feature/clouds): the weather set from the console
## (WeatherState.to_dict); older worlds: none, the weather runs on its own.
static func _world_4_to_5(d: Dictionary) -> Dictionary:
	if not d.get("weather") is Dictionary:
		d["weather"] = {}
	return d


## World 6 (side branch feature/storms): the storm (StormState.to_dict);
## older worlds: none.
static func _world_5_to_6(d: Dictionary) -> Dictionary:
	if not d.get("storm") is Dictionary:
		d["storm"] = {}
	return d


## World 7 (feature/wildfire-char, 2026-12-27): `fire` holds the burnt
## plants and the charred ground (FireField.to_save). Older worlds have none.
static func _world_6_to_7(d: Dictionary) -> Dictionary:
	if not d.get("fire") is Dictionary:
		d["fire"] = {"burnt": [], "scars": []}
	return d


## Players 2 (Phase 5): each player has `vitals`. Format-1 players come back
## with full vitals (an empty dictionary means full).
static func _players_1_to_2(d: Dictionary) -> Dictionary:
	var players: Variant = d.get("players", {})
	if players is Dictionary:
		for player_name: String in players:
			var p: Variant = players[player_name]
			if p is Dictionary and not (p as Dictionary).has("vitals"):
				p["vitals"] = {}
	return d


## Players 3 (Phase 8): each player has `age_days` (in-game days since its
## egg was laid). Older players were all adults: they get 20 days.
static func _players_2_to_3(d: Dictionary) -> Dictionary:
	var players: Variant = d.get("players", {})
	if players is Dictionary:
		for player_name: String in players:
			var p: Variant = players[player_name]
			if p is Dictionary and not (p as Dictionary).has("age_days"):
				p["age_days"] = 20.0
	return d


## Players 4 (Phase 10 task 6): each player has `generation` (its line,
## BloodlineRules). Older players were the first of theirs.
static func _players_3_to_4(d: Dictionary) -> Dictionary:
	var players: Variant = d.get("players", {})
	if players is Dictionary:
		for player_name: String in players:
			var p: Variant = players[player_name]
			if p is Dictionary and not (p as Dictionary).has("generation"):
				p["generation"] = 1
	return d


## Players 5 (Phase 11 task 1): each player has `xp` and `upgrades`
## (docs/design/levelling.md). Older players start with none.
static func _players_4_to_5(d: Dictionary) -> Dictionary:
	var players: Variant = d.get("players", {})
	if players is Dictionary:
		for player_name: String in players:
			var p: Variant = players[player_name]
			if p is Dictionary:
				if not (p as Dictionary).has("xp"):
					p["xp"] = 0.0
				if not (p as Dictionary).has("upgrades"):
					p["upgrades"] = {}
	return d


## Players 6 (Phase 22 part B): each player says which body it played
## last (`body`: dragon or human) and may keep a human's record (`human`).
## Every older player played a dragon.
static func _players_5_to_6(d: Dictionary) -> Dictionary:
	var players: Variant = d.get("players", {})
	if players is Dictionary:
		for player_name: String in players:
			var p: Variant = players[player_name]
			if p is Dictionary and not (p as Dictionary).has("body"):
				p["body"] = "dragon"
	return d


## Players 7 (Phase 31 task a4): a dragon player has `elements` (one, or
## two for a hybrid) and `chosen` (the type it chose; `dragon` is its body
## now, which may differ after living on as its young). Format-6 dragons
## were pure and played as chosen.
static func _players_6_to_7(d: Dictionary) -> Dictionary:
	var players: Variant = d.get("players", {})
	if players is Dictionary:
		for player_name: String in players:
			var p: Variant = players[player_name]
			if not (p is Dictionary) or str((p as Dictionary).get("dragon", "")) == "":
				continue
			if not (p as Dictionary).has("elements"):
				p["elements"] = [str(p["dragon"])]
			if not (p as Dictionary).has("chosen"):
				p["chosen"] = str(p["dragon"])
	return d


## Entities 2 (Phase 6): food items carry `portions`, `fauna` (corpses),
## `scale` and `rot_at`. Format-1 items are plain single lumps.
static func _entities_1_to_2(d: Dictionary) -> Dictionary:
	var list: Variant = d.get("entities", [])
	if list is Array:
		for e: Variant in list:
			if e is Dictionary and e.get("kind", "") == "food":
				var item: Dictionary = e
				item.merge({"portions": 1.0, "fauna": "", "scale": 1.0, "rot_at": 0.0})
	return d


## Entities 3 (Phase 9): dead dragons carry `parts` (part id -> how many are
## left to tear off), and loose parts are entities of kind "part". Format-2
## bodies have none left to take.
static func _entities_2_to_3(d: Dictionary) -> Dictionary:
	var list: Variant = d.get("entities", [])
	if list is Array:
		for e: Variant in list:
			if e is Dictionary and e.get("kind", "") == "food" and str(e.get("dragon", "")) != "" and not (e as Dictionary).has("parts"):
				e["parts"] = {}
	return d


## Nests 2 (Phase 10 task 4): each nest has `mate` (the player's mate that
## guards it; {} = none). Format-1 nests had none.
static func _nests_1_to_2(d: Dictionary) -> Dictionary:
	var list: Variant = d.get("nests", [])
	if list is Array:
		for e: Variant in list:
			if e is Dictionary and not (e as Dictionary).has("mate"):
				e["mate"] = {}
	return d


## Nests 3 (Phase 10 task 5): each nest has `young` (its eggs and young),
## `next_young`, `clutch_day`, `clutch_laid` and `raised`. Format-2 nests
## had no eggs.
static func _nests_2_to_3(d: Dictionary) -> Dictionary:
	var list: Variant = d.get("nests", [])
	if list is Array:
		for e: Variant in list:
			if e is Dictionary:
				var n := e as Dictionary
				if not n.has("young"):
					n["young"] = []
				if not n.has("next_young"):
					n["next_young"] = 1
				if not n.has("clutch_day"):
					n["clutch_day"] = BuiltNest.NO_CLUTCH
				if not n.has("clutch_laid"):
					n["clutch_laid"] = 0
				if not n.has("raised"):
					n["raised"] = 0
	return d


## Nests 4 (Phase 10 task 7): each nest has `partner` (the player it is
## shared with; "" = none). Format-3 nests had one owner.
static func _nests_3_to_4(d: Dictionary) -> Dictionary:
	var list: Variant = d.get("nests", [])
	if list is Array:
		for e: Variant in list:
			if e is Dictionary and not (e as Dictionary).has("partner"):
				e["partner"] = ""
	return d


## Nests 5 (Phase 31 task a2): a mate and each young have `elements` (one
## or two; LineageRules) and a young its `kin` (the other parent's species).
## Format-4 dragons were pure, of one species: its element is its id.
static func _nests_4_to_5(d: Dictionary) -> Dictionary:
	var list: Variant = d.get("nests", [])
	if list is Array:
		for e: Variant in list:
			if not (e is Dictionary):
				continue
			var n := e as Dictionary
			var mate: Variant = n.get("mate", {})
			if mate is Dictionary and str((mate as Dictionary).get("species", "")) != "" and not (mate as Dictionary).has("elements"):
				mate["elements"] = [str(mate["species"])]
			var young: Variant = n.get("young", [])
			if young is Array:
				for y: Variant in young:
					if y is Dictionary:
						var sp := str((y as Dictionary).get("species", n.get("species", "")))
						if not (y as Dictionary).has("elements"):
							y["elements"] = [sp]
						if not (y as Dictionary).has("kin"):
							y["kin"] = sp
	return d


## Nests 6 (Phase 31 task c3): a mate and each young have their player's
## `order` (OrderRules: home, follow, stay, attack; with `stay_at` and
## `order_by`). Format-5 dragons had no orders: they kept to the nest.
static func _nests_5_to_6(d: Dictionary) -> Dictionary:
	var list: Variant = d.get("nests", [])
	if list is Array:
		for e: Variant in list:
			if not (e is Dictionary):
				continue
			var n := e as Dictionary
			var mate: Variant = n.get("mate", {})
			if mate is Dictionary and not (mate as Dictionary).is_empty() and not (mate as Dictionary).has("order"):
				mate["order"] = "home"
			var young: Variant = n.get("young", [])
			if young is Array:
				for y: Variant in young:
					if y is Dictionary and not (y as Dictionary).has("order"):
						y["order"] = "home"
	return d


## Castles 2 (Phase 20 task 2): each castle record may have `walls`
## (segment index -> damage taken). Format-1 castles were whole.
static func _castles_1_to_2(d: Dictionary) -> Dictionary:
	var castles: Variant = d.get("castles", {})
	if castles is Dictionary:
		for id: Variant in castles:
			var c: Variant = castles[id]
			if c is Dictionary and not (c as Dictionary).has("walls"):
				c["walls"] = {}
	return d


## Castles 3 (Phase 21 task 2): each castle record may have `raids` (nest
## id -> {"next": clock seconds, "count": raids so far}). Format-2 castles
## raided nobody yet.
static func _castles_2_to_3(d: Dictionary) -> Dictionary:
	var castles: Variant = d.get("castles", {})
	if castles is Dictionary:
		for id: Variant in castles:
			var c: Variant = castles[id]
			if c is Dictionary and not (c as Dictionary).has("raids"):
				c["raids"] = {}
	return d


## castles.json 3 → 4 (Phase 28): a castle with no human left is only empty
## now while its farms have farmers (they send recruits). One cleared under
## the old rule (flag "cleared", or every human role at 0) stays a ruin: it
## is marked cleared and "farms_emptied", and the server strikes its farms'
## farmers off once on load (FaunaService.empty_old_farms).
static func _castles_3_to_4(d: Dictionary) -> Dictionary:
	var castles: Variant = d.get("castles", {})
	if castles is Dictionary:
		for id: Variant in castles:
			var c: Variant = castles[id]
			if not c is Dictionary:
				continue
			var g: Variant = c.get("garrison", null)
			var none_left := false
			if g is Dictionary:
				var humans := 0
				var left := 0
				for role: Variant in g:
					if str(role) in ["catapult", "horse"]:
						continue
					humans += 1
					left += int(g[role])
				none_left = humans > 0 and left <= 0
			if c.get("cleared", false) == true or none_left:
				c["cleared"] = true
				c["farms_emptied"] = true
	return d


## farms.json 1 → 2 (Phase 26): a farm's record may also hold "plots",
## "farmers" and "barn" (FarmWork); all optional, so nothing changes.
static func _farms_1_to_2(d: Dictionary) -> Dictionary:
	return d


## farms.json 2 → 3 (Phase 27): the barn's tally "barn" is the farm's store,
## "store" ({good: units}). A record may also hold "walls" (building damage).
static func _farms_2_to_3(d: Dictionary) -> Dictionary:
	var farms: Variant = d.get("farms", {})
	if not farms is Dictionary:
		return d
	for id: Variant in farms:
		var rec: Variant = farms[id]
		if rec is Dictionary and (rec as Dictionary).has("barn"):
			if not (rec as Dictionary).has("store"):
				rec["store"] = rec["barn"]
			(rec as Dictionary).erase("barn")
	return d
