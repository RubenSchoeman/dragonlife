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
	assert_eq(d["format"], 2)
	var s := WorldSettings.new()
	s.from_dict(d["settings"])
	assert_almost_eq(s.dig_power, 1.5, 0.0001, "the old dig power is kept")
	assert_eq(s.preset_name(), "normal", "everything else is normal")
	assert_false(s.creative)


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
	assert_eq(r["data"]["format"], 3)


func test_nests_1_to_2_gives_every_nest_no_mate() -> void:
	var r := SaveMigrations.upgrade("nests", {"format": 1, "next_id": 3, "nests": [{"id": 1, "species": "fire", "position": [0, 0, 0]},
			{"id": 2, "species": "ice", "position": [1, 0, 0], "mate": {"species": "ice"}}]})
	var nests: Array = r["data"]["nests"]
	assert_eq(r["data"]["format"], 2)
	assert_eq(nests[0]["mate"], {}, "a format-1 nest has no mate")
	assert_eq(nests[1]["mate"], {"species": "ice"}, "one already there is kept")
	assert_eq(r["data"]["next_id"], 3)
