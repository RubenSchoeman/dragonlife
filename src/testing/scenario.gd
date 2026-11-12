class_name Scenario
extends Node
## Base class for scripted scenario tests in `tests/scenarios/<name>.gd`.
## Override `run()`; use `check()` for assertions and the wait/screenshot helpers.
## Run with: tools/run_scenario.sh <name>

var scenario_name := ""
var out_dir := ""
var checks := 0
var failures: Array[String] = []
var notes := {}
var screenshots: Array[String] = []


## Override. May use `await`.
func run() -> void:
	pass


## Maximum wall-clock seconds before the runner fails the scenario.
func timeout_seconds() -> float:
	return 60.0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("[scenario] FAIL: ", message)


## Record a measurement in the result JSON (e.g. frame time).
func note(key: String, value: Variant) -> void:
	notes[key] = value


func wait_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func wait_physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Saves a PNG of the main viewport. Skipped (returns "") when headless.
func screenshot(label: String = "shot") -> String:
	if is_headless():
		return ""
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := out_dir.path_join("%s_%s.png" % [scenario_name, label])
	var err := image.save_png(path)
	if err != OK:
		failures.append("Could not save screenshot %s (error %d)" % [path, err])
		return ""
	screenshots.append(path)
	print("[scenario] screenshot: ", path)
	return path
