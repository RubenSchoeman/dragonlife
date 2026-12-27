extends GutTest


func test_current_format_needs_no_steps() -> void:
	var r := SaveMigrations.upgrade("world", {"format": SaveMigrations.current("world"), "seed": 3})
	assert_eq(r["data"]["seed"], 3)


func test_steps_run_in_order() -> void:
	var steps := [
		func(d: Dictionary) -> Dictionary:
			d["name"] = d["old_name"]
			d.erase("old_name")
			return d,
		func(d: Dictionary) -> Dictionary:
			d["name"] = str(d["name"]).to_upper()
			return d,
	]
	var r := SaveMigrations.run_steps({"format": 1, "old_name": "ann"}, steps)
	assert_eq(r["data"], {"format": 3, "name": "ANN"})
	r = SaveMigrations.run_steps({"format": 2, "name": "bo"}, steps)
	assert_eq(r["data"]["name"], "BO", "starts from the file's own version")


func test_input_is_not_changed() -> void:
	var data := {"format": 1, "old_name": "x"}
	SaveMigrations.run_steps(data, [func(d: Dictionary) -> Dictionary:
		d.erase("old_name")
		return d])
	assert_true(data.has("old_name"))


func test_errors() -> void:
	assert_true(SaveMigrations.run_steps({"format": 5}, []).has("error"), "newer than the game")
	assert_true(SaveMigrations.run_steps({}, []).has("error"), "no format")


func test_world_1_to_2_adds_default_settings_and_keeps_dig_power() -> void:
	var r := SaveMigrations.upgrade("world", {"format": 1, "seed": 5, "settings": {"dig_power": 1.5}})
	var d: Dictionary = r["data"]
	assert_eq(d["format"], SaveMigrations.current("world"))
	var s := WorldSettings.new()
	s.from_dict(d["settings"])
	assert_almost_eq(s.dig_power, 1.5, 0.0001, "the old dig power is kept")
	assert_eq(s.preset_name(), "normal", "everything else is normal")
	assert_false(s.creative)


func test_world_2_to_3_adds_no_player_and_egg_start() -> void:
	var r := SaveMigrations.upgrade("world", {"format": 2, "seed": 5, "settings": {}})
	var d: Dictionary = r["data"]
	assert_eq(d["format"], SaveMigrations.current("world"))
	assert_eq(d["player"], "")
	assert_eq(d["start_stage"], "egg")
	var kept := SaveMigrations.upgrade("world", {"format": 2, "player": "Ann", "start_stage": "adult"})
	assert_eq(kept["data"]["player"], "Ann", "a value already there is kept")
	assert_eq(kept["data"]["start_stage"], "adult")


func test_world_3_to_4_adds_raids_by_preset() -> void:
	var cases := {
		"easy": {"hunger": 0.5, "thirst": 0.5, "stamina_cost": 0.7, "damage_taken": 0.5, "damage_dealt": 1.0, "dig_power": 1.0},
		"normal": {"hunger": 1.0, "thirst": 1.0, "stamina_cost": 1.0, "damage_taken": 1.0, "damage_dealt": 1.0},
		"hard": {"hunger": 1.5, "thirst": 1.5, "stamina_cost": 1.2, "damage_taken": 1.5, "damage_dealt": 0.8, "xp_gain": 2.0},
	}
	for preset: String in cases:
		var r := SaveMigrations.upgrade("world", {"format": 3, "seed": 5, "settings": cases[preset]})
		var d: Dictionary = r["data"]
		assert_eq(d["format"], SaveMigrations.current("world"))
		var s := WorldSettings.new()
		s.from_dict(d["settings"])
		assert_eq(s.preset_name(), preset, "a %s world stays %s" % [preset, preset])
	var custom := SaveMigrations.upgrade("world", {"format": 3, "settings": {"hunger": 0.5}})
	assert_eq(custom["data"]["settings"]["raids"], 1.0, "a custom world gets 1")
	var none := SaveMigrations.upgrade("world", {"format": 3})
	assert_eq(none["data"]["settings"]["raids"], 1.0)
	var kept := SaveMigrations.upgrade("world", {"format": 3, "settings": {"raids": 0.0}})
	assert_eq(kept["data"]["settings"]["raids"], 0.0, "a value already there is kept")


func test_players_1_to_2_gives_full_vitals() -> void:
	var r := SaveMigrations.upgrade("players", {"format": 1, "players": {"Ann": {"dragon": "fire", "position": [0, 0, 0], "yaw": 0}}})
	var ann: Dictionary = r["data"]["players"]["Ann"]
	assert_eq(ann["vitals"], {})
	var v := Vitals.new()
	v.from_dict(ann["vitals"])
	for s in Vitals.STATS:
		assert_true(v.stat(s).is_full(), "%s is full after migration" % s)


func test_players_2_to_3_makes_old_players_adults() -> void:
	var r := SaveMigrations.upgrade("players", {"format": 2, "players": {"Ann": {"dragon": "fire", "position": [0, 0, 0], "yaw": 0, "vitals": {}}}})
	var ann: Dictionary = r["data"]["players"]["Ann"]
	assert_eq(ann["age_days"], 20.0)
	assert_eq(r["data"]["format"], SaveMigrations.current("players"))


func test_players_3_to_4_starts_every_line() -> void:
	var r := SaveMigrations.upgrade("players", {"format": 3, "players": {"Ann": {"dragon": "fire", "position": [0, 0, 0], "yaw": 0, "vitals": {}, "age_days": 2.0}}})
	var ann: Dictionary = r["data"]["players"]["Ann"]
	assert_eq(ann["generation"], 1)
	assert_eq(ann["age_days"], 2.0, "the rest is kept")
	assert_eq(r["data"]["format"], SaveMigrations.current("players"))


func test_players_4_to_5_starts_without_xp() -> void:
	var r := SaveMigrations.upgrade("players", {"format": 4, "players": {"Ann": {"dragon": "fire", "position": [0, 0, 0], "yaw": 0, "vitals": {}, "age_days": 2.0, "generation": 3}}})
	var ann: Dictionary = r["data"]["players"]["Ann"]
	assert_eq(ann["xp"], 0.0)
	assert_eq(ann["upgrades"], {})
	assert_eq(ann["generation"], 3, "the rest is kept")
	assert_eq(r["data"]["format"], SaveMigrations.current("players"))


func test_players_5_to_6_makes_every_player_a_dragon() -> void:
	var r := SaveMigrations.upgrade("players", {"format": 5, "players": {"Ann": {"dragon": "fire", "position": [0, 0, 0], "yaw": 0, "vitals": {},
			"age_days": 2.0, "generation": 3, "xp": 10.0, "upgrades": {}}}})
	var ann: Dictionary = r["data"]["players"]["Ann"]
	assert_eq(ann["body"], "dragon", "every older player played a dragon")
	assert_false(ann.has("human"), "and had no human")
	assert_eq(ann["xp"], 10.0, "the rest is kept")
	assert_eq(r["data"]["format"], SaveMigrations.current("players"))


func test_players_6_to_7_gives_dragons_elements_and_their_choice() -> void:
	var r := SaveMigrations.upgrade("players", {"format": 6, "players": {"Ann": {"dragon": "ice", "position": [0, 0, 0], "yaw": 0, "vitals": {},
			"age_days": 2.0, "generation": 1, "xp": 0.0, "upgrades": {}, "body": "dragon"}, "Bob": {"body": "human"}}})
	var ann: Dictionary = r["data"]["players"]["Ann"]
	assert_eq(int(r["data"]["format"]), 7)
	assert_eq(ann["elements"], ["ice"], "a format-6 dragon is pure")
	assert_eq(ann["chosen"], "ice", "and plays the type it chose")
	assert_false((r["data"]["players"]["Bob"] as Dictionary).has("elements"), "a human without a dragon gets none")


func test_nests_1_to_2_gives_every_nest_no_mate() -> void:
	var r := SaveMigrations.upgrade("nests", {"format": 1, "next_id": 3, "nests": [{"id": 1, "species": "fire", "position": [0, 0, 0]},
			{"id": 2, "species": "ice", "position": [1, 0, 0], "mate": {"species": "ice"}}]})
	var nests: Array = r["data"]["nests"]
	assert_eq(r["data"]["format"], SaveMigrations.current("nests"))
	assert_eq(nests[0]["mate"], {}, "a format-1 nest has no mate")
	assert_eq(nests[1]["mate"]["species"], "ice", "one already there is kept")
	assert_eq(r["data"]["next_id"], 3)


func test_nests_2_to_3_gives_every_nest_no_young() -> void:
	var r := SaveMigrations.upgrade("nests", {"format": 2, "next_id": 2, "nests": [{"id": 1, "species": "fire", "position": [0, 0, 0], "mate": {}}]})
	var n: Dictionary = r["data"]["nests"][0]
	assert_eq(r["data"]["format"], SaveMigrations.current("nests"))
	assert_eq(n["young"], [], "a format-2 nest has no eggs")
	assert_eq(int(n["next_young"]), 1)
	assert_eq(float(n["clutch_day"]), BuiltNest.NO_CLUTCH)
	assert_eq(int(n["clutch_laid"]), 0)
	assert_eq(int(n["raised"]), 0)
	var back := BuiltNest.from_dict(n)
	assert_not_null(back)
	assert_true(back.young.is_empty())


func test_nests_3_to_4_gives_every_nest_no_partner() -> void:
	var r := SaveMigrations.upgrade("nests", {"format": 3, "next_id": 2, "nests": [{"id": 1, "owner": "Ann", "species": "fire", "position": [0, 0, 0],
			"mate": {}, "young": []}]})
	var n: Dictionary = r["data"]["nests"][0]
	assert_eq(r["data"]["format"], SaveMigrations.current("nests"))
	assert_eq(n["partner"], "", "a format-3 nest is one player's")
	var back := BuiltNest.from_dict(n)
	assert_false(back.has_partner())
	assert_true(back.belongs_to("Ann"))


func test_nests_4_to_5_gives_mates_and_young_their_elements() -> void:
	var r := SaveMigrations.upgrade("nests", {"format": 4, "next_id": 2, "nests": [{"id": 1, "owner": "Ann", "partner": "", "species": "fire",
			"position": [0, 0, 0], "mate": {"species": "water"}, "young": [{"id": 1, "species": "fire", "age": 0.5}]}]})
	var n: Dictionary = r["data"]["nests"][0]
	assert_eq(int(r["data"]["format"]), SaveMigrations.current("nests"))
	assert_eq(n["mate"]["elements"], ["water"], "a format-4 mate is pure")
	assert_eq(n["young"][0]["elements"], ["fire"], "a format-4 young is pure")
	assert_eq(n["young"][0]["kin"], "fire")
	var back := BuiltNest.from_dict(n)
	assert_eq(back.young[0]["elements"], ["fire"], "kept by the nest")


func test_nests_5_to_6_sends_mates_and_young_home() -> void:
	var r := SaveMigrations.upgrade("nests", {"format": 5, "next_id": 3, "nests": [
			{"id": 1, "owner": "Ann", "partner": "", "species": "fire", "position": [0, 0, 0],
				"mate": {"species": "water", "elements": ["water"]}, "young": [{"id": 1, "species": "fire", "age": 2.5, "elements": ["fire"], "kin": "water"}]},
			{"id": 2, "owner": "Bo", "partner": "", "species": "ice", "position": [9, 0, 0], "mate": {}, "young": []}]})
	assert_eq(int(r["data"]["format"]), 6)
	var n: Dictionary = r["data"]["nests"][0]
	assert_eq(n["mate"]["order"], "home", "a format-5 mate kept to the nest")
	assert_eq(n["young"][0]["order"], "home", "and so did its young")
	assert_eq(r["data"]["nests"][1]["mate"], {}, "no mate: nothing added")
	var back := BuiltNest.from_dict(n)
	assert_eq(OrderRules.read(back.mate), OrderRules.HOME)
	assert_eq(OrderRules.read(back.young[0]), OrderRules.HOME)


func test_castles_1_to_2_gives_every_castle_whole_walls() -> void:
	var r := SaveMigrations.upgrade("castles", {"format": 1, "castles": {"4_-2": {"garrison": {"footman": 3}}}})
	var d: Dictionary = r["data"]
	assert_eq(int(d["format"]), SaveMigrations.current("castles"))
	assert_eq(d["castles"]["4_-2"]["walls"], {})
	assert_eq(int(d["castles"]["4_-2"]["garrison"]["footman"]), 3)


func test_castles_2_to_3_gives_every_castle_no_raids() -> void:
	var r := SaveMigrations.upgrade("castles", {"format": 2, "castles": {"4_-2": {"walls": {"3": 50.0}}}})
	var d: Dictionary = r["data"]
	assert_eq(int(d["format"]), SaveMigrations.current("castles"))
	assert_eq(d["castles"]["4_-2"]["raids"], {})
	assert_eq(float(d["castles"]["4_-2"]["walls"]["3"]), 50.0)


func test_world_4_to_5_adds_no_weather() -> void:
	var r := SaveMigrations.upgrade("world", {"format": 4, "seed": 5, "settings": {}})
	var d: Dictionary = r["data"]
	assert_eq(d["format"], SaveMigrations.current("world"))
	assert_eq(d["weather"], {})
	var kept := SaveMigrations.upgrade("world", {"format": 4, "weather": {"id": "rain"}})
	assert_eq(kept["data"]["weather"]["id"], "rain", "a value already there is kept")


func test_world_6_to_7_adds_fire() -> void:
	var r := SaveMigrations.upgrade("world", {"format": 6, "seed": 5})
	var d: Dictionary = r["data"]
	assert_eq(d["format"], SaveMigrations.current("world"))
	assert_eq(d["fire"], {"burnt": [], "scars": []}, "older worlds have no burnt land")
