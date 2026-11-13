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
