extends Node
## Autoload `ScenarioRunner`. When the game is started with
## `-- --scenario=<name> [--out=<dir>]` it runs `tests/scenarios/<name>.gd`,
## writes `<out>/<name>.json` and quits with exit code 0 (pass) or 1 (fail).

var _finished := false
## Wall-clock msec after which the running scenario fails (0 = none).
var _deadline_msec := 0
var _watch := Callable()


func _ready() -> void:
	var args := Cmdline.user_args()
	if not args.has("scenario"):
		return
	_run.call_deferred(args["scenario"], args.get("out", ProjectSettings.globalize_path("res://out")))


func _run(scenario_name: String, out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	# A plain name maps to tests/scenarios/; a name with a slash is a path from
	# the project root ("spikes/netdig", "tests/multiplayer/mp").
	var path := Scenario.path_of(scenario_name)
	if scenario_name.contains("/"):
		scenario_name = scenario_name.get_file()
	if not ResourceLoader.exists(path):
		_finish(scenario_name, out_dir, null, ["Scenario not found: %s" % path])
		return
	var script: GDScript = load(path)
	if script == null or not script.can_instantiate():
		_finish(scenario_name, out_dir, null, ["Scenario script does not compile: %s" % path])
		return
	var scenario: Scenario = script.new()
	scenario.name = "Scenario"
	scenario.scenario_name = scenario_name
	scenario.out_dir = out_dir
	add_child(scenario)

	# Wall-clock deadline, not a scene timer: under `--fixed-fps` (FAST
	# scenarios) game time runs ahead of the clock while terrain loads.
	_deadline_msec = Time.get_ticks_msec() + int(scenario.timeout_seconds() * 1000.0)
	_watch = func() -> void:
		if not _finished:
			scenario.failures.append("Timed out after %.0f s" % scenario.timeout_seconds())
			_finish(scenario_name, out_dir, scenario, [])

	# Let the main scene finish loading before the scenario starts.
	await get_tree().process_frame
	await get_tree().process_frame
	var main := get_tree().current_scene as Main
	if main != null and main.session != null:
		main.session.fauna.spawning = scenario.wants_fauna()
		if main.session.fauna.garrisons != null:
			main.session.fauna.garrisons.enabled = scenario.wants_fauna()
		if main.session.fauna.farm_animals != null:
			main.session.fauna.farm_animals.enabled = scenario.wants_farms()
			main.session.fauna.farm_work.enabled = scenario.wants_farms()
		main.session.mothers.enabled = scenario.wants_mother()
		main.session.wild.enabled = scenario.wants_wild()
	print("[scenario] start: ", scenario_name)
	await scenario.run()
	_finish(scenario_name, out_dir, scenario, [])


func _process(_delta: float) -> void:
	if _deadline_msec > 0 and Time.get_ticks_msec() > _deadline_msec and _watch.is_valid():
		_deadline_msec = 0
		_watch.call()


func _finish(scenario_name: String, out_dir: String, scenario: Scenario, extra_failures: Array) -> void:
	if _finished:
		return
	_finished = true
	var failures: Array = extra_failures.duplicate()
	var result := {"scenario": scenario_name, "checks": 0, "notes": {}, "screenshots": []}
	if scenario != null:
		failures.append_array(scenario.failures)
		if scenario.checks == 0:
			failures.append("No checks ran (script error or empty scenario)")
		result["checks"] = scenario.checks
		result["notes"] = scenario.notes
		result["screenshots"] = scenario.screenshots
	result["failures"] = failures
	result["passed"] = failures.is_empty()

	var file := FileAccess.open(out_dir.path_join(scenario_name + ".json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(result, "  "))
		file.close()
	print("[scenario] ", "PASS" if result["passed"] else "FAIL", ": ", scenario_name,
		" (", result["checks"], " checks, ", failures.size(), " failures)")
	get_tree().quit(0 if result["passed"] else 1)
