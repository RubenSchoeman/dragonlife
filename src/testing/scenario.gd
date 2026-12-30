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


## A scenario plays a human when it declares `const BODY := "human"`.
static func body_of(script_path: String) -> StringName:
	return StringName(_constant_of(script_path, "BODY", &"dragon"))


## A scenario plays this species when it declares `const DRAGON_TYPE :=
## &"<id>"` (the game is set up before the scenario is created; an explicit
## `--dragon=` wins). Empty = the default.
static func dragon_type_of(script_path: String) -> StringName:
	return StringName(_constant_of(script_path, "DRAGON_TYPE", &""))


## New players in a scenario start at this growth stage: `const START_STAGE
## := &"<stage id>"` in the scenario, else adult (an explicit `--start=` wins).
static func start_stage_of(script_path: String) -> StringName:
	return StringName(_constant_of(script_path, "START_STAGE", &"adult"))


## A scenario plays on the flat test level (TestLevelShape) when it
## declares `const TEST_LEVEL := true`.
static func test_level_of(script_path: String) -> bool:
	return bool(_constant_of(script_path, "TEST_LEVEL", false))


## A scenario plays on cave test level n (CaveLevelShape) when it declares
## `const CAVE_LEVEL := <n>` (n >= 1); 0 = not.
static func cave_level_of(script_path: String) -> int:
	return int(_constant_of(script_path, "CAVE_LEVEL", 0))


## A scenario starts at the start menu, not in a game, when it declares
## `const MENU := true`.
static func wants_menu_of(script_path: String) -> bool:
	return bool(_constant_of(script_path, "MENU", false))


static func _constant_of(script_path: String, constant: String, default: Variant) -> Variant:
	if not ResourceLoader.exists(script_path):
		return default
	var script := load(script_path) as GDScript
	if script == null:
		return default
	return script.get_script_constant_map().get(constant, default)


## `res://` path of a scenario by name: a plain name is in tests/scenarios/,
## a name with a slash is a path from the project root.
static func path_of(scenario_name: String) -> String:
	if scenario_name.contains("/"):
		return "res://%s.gd" % scenario_name
	return "res://tests/scenarios/%s.gd" % scenario_name


## Override to return true when animals should appear by themselves near
## the player (off by default so other scenarios are not disturbed).
func wants_fauna() -> bool:
	return false


## Override to return true when farms should have their pen animals
## (off by default so scenarios near farms are not disturbed).
func wants_farms() -> bool:
	return false


## Override to return true when mothers should come to the nests of young
## dragons (off by default so other scenarios are not disturbed).
func wants_mother() -> bool:
	return false


## Override to return true when wild dragons should live in their
## territories (off by default so other scenarios are not disturbed).
func wants_wild() -> bool:
	return false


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


## Wall-clock seconds the loading waits (wait_for_landing, wait_for_ground,
## wait_for_area) give by default. Loading the full world beside 7 other games
## in a full check took over 30 s (2026-12-30); a run that loads in time
## returns as soon as it has, so a long limit costs nothing.
const LOAD_WAIT_SECONDS := 90.0


func wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Game seconds since start, from physics ticks. Measure durations with this,
## not Time.get_ticks_msec(): a FAST scenario runs game time ahead of the clock.
## A scenario runs in fast game time when it declares `const FAST := true`:
## tools/run_scenario.sh starts it with `--fixed-fps 60` (no real-time sync),
## so game seconds pass as fast as the CPU allows. Its waits for loading
## (wait_for_ground, wait_for_area) keep wall-clock timeouts, as does the
## runner's timeout. See docs/design/testing.md.
func game_seconds() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


## game_seconds() in whole milliseconds: a drop-in for Time.get_ticks_msec()
## when timing what happens in the game (not loading, not frame cost).
func game_msec() -> int:
	return Engine.get_physics_frames() * 1000 / Engine.physics_ticks_per_second


## Waits until nothing let go of is still falling (Falls); false on timeout.
func wait_for_falls(timeout: float = 5.0) -> bool:
	var falls := main().session.combat.falls
	var end := Time.get_ticks_msec() + int(timeout * 1000.0)
	while falls != null and falls.count() > 0:
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().physics_frame
	return true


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


func main() -> Main:
	return get_tree().current_scene as Main


## The world of the running main scene.
func world() -> World:
	return main().world


## On the test level: a spot on open ground (y = the ground) clear of the
## blocks, the pool, the garden and the desert by 40 m or more
## (TestLevelShape.OPEN_GROUND; docs/design/test_level.md). `offset` (x, z)
## moves it; keep it under 20 m to stay clear.
func open_ground(offset: Vector2 = Vector2.ZERO) -> Vector3:
	var g := TestLevelShape.OPEN_GROUND + offset
	return Vector3(g.x, TestLevelShape.GROUND, g.y)


## On the test level: the `index`th placed plant of a kind (a
## TestLevelShape.PLANTS entry) as the plant finders give it ({"key", "def",
## "position", "scale"}), or {} if there is none.
func placed_plant(id: StringName, index: int = 0) -> Dictionary:
	var spots := TestLevelShape.plants_of(id)
	if index >= spots.size():
		return {}
	var w := world()
	var finder := FloraFinder.new(w.shape, w.biomes, w.flora, func(d: FloraDef) -> bool: return d.id == id)
	return finder.nearest(spots[index], 0.5)


## Switches to the free-flying debug camera (the terrain then loads around
## it, and `tp`/`findbiome` move it) and returns it.
func camera() -> FreeFlyCamera:
	main().set_freecam(true)
	return main().free_camera


## The player's dragon, with keyboard control switched off: the scenario
## drives it by writing `dragon().input`.
func dragon() -> Dragon:
	main().set_freecam(false)
	main().controller.enabled = false
	return main().dragon


## The player's body (a dragon or a human), with keyboard control switched
## off: the scenario drives it by writing `body().input`.
## Points the player's aim dot (the screen centre) at `target`, as turning
## the camera would: sets the dragon's look yaw and pitch (CombatRules.aim_ray).
func aim_dot_at(target: Vector3) -> void:
	var d := dragon()
	var ray := CombatRules.aim_ray(d.global_position, d.size(), 0.0, 0.0)
	var dir := (target - ray[0]).normalized()
	d.input.look_yaw = atan2(-dir.x, -dir.z)
	d.input.look_pitch = asin(clampf(dir.y, -1.0, 1.0)) - DragonCamera.REST_PITCH


func body() -> PlayerBody:
	main().set_freecam(false)
	main().controller.enabled = false
	return main().body


## A spot on the ground `dist` m (flat) from castle `site`, of 16 ways round
## the one farthest from its farms (a nest on a farm's fields or by its
## fences tangles a raid in them). y is the ground's height.
func spot_clear_of_farms(site: CastleSite, dist: float) -> Vector3:
	var w := world()
	var farms := w.farm_sites().farms_of(site)
	var best := site.centre + Vector3(dist, 0.0, 0.0)
	var best_d := -1.0
	for i in 16:
		var a := TAU * i / 16.0
		var p := site.centre + Vector3(cos(a), 0.0, sin(a)) * dist
		var near := INF
		for f in farms:
			near = minf(near, Vector2(f.centre.x - p.x, f.centre.z - p.z).length() - f.footprint * 0.5)
		if near > best_d:
			best_d = near
			best = p
	best.y = w.shape.height_at(best.x, best.z)
	return best


## Waits until the dragon stands on the ground; false on timeout.
func wait_for_landing(timeout: float = LOAD_WAIT_SECONDS) -> bool:
	var d := main().dragon
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if d.is_grounded():
			return true
	return false


## Waits until collidable ground is loaded at (x, z); returns its height or NAN on timeout.
## Collision shapes arrive a few frames after the mesh, so the height must
## read the same for several physics frames before it is trusted.
func wait_for_ground(x: float, z: float, timeout: float = LOAD_WAIT_SECONDS) -> float:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	var last := NAN
	var steady := 0
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		var h := world().loaded_ground_height(x, z)
		steady = steady + 1 if (not is_nan(h) and h == last) else 0
		last = h
		if steady >= 8:
			return h
	return NAN


## Waits until voxels around `center` are loaded; false on timeout.
func wait_for_area(center: Vector3, half_size: float, timeout: float = LOAD_WAIT_SECONDS) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if world().is_area_loaded(center, half_size):
			return true
		await get_tree().physics_frame
	return false
