class_name GameOptions
extends RefCounted
## The player's options (audio, video, game, keys), read from and written to
## `user://options.cfg` (a ConfigFile with a `version` key). Plain values and
## rules; `apply_engine` hands them to the audio and display servers, and
## World / Session take the rest. See docs/design/menus.md, "Options".

const PATH := "user://options.cfg"
const VERSION := 2
## Audio buses, in order (made in code when missing; Phase 13 fills them).
const BUSES: Array[String] = ["Master", "Music", "Effects"]
const WINDOW_MODES: Array[String] = ["windowed", "fullscreen", "borderless"]
const RESOLUTIONS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const VIEW_DISTANCES: Array[float] = [0.5, 0.75, 1.0, 1.25, 1.5]
## How far trees are drawn (m), the choices of the Tree distance option.
const TREE_DISTANCES: Array[int] = [320, 480, 640, 960, 1280, 1600, 2048, 2560, 3072]
## Tree distance (m) before the option existed (at view distance 100 %).
const BASE_TREE_DISTANCE := 640
## Trees nearer than this (m) have leaves, the choices of the Leaf distance
## option: 0 = none, the last = every tree.
const LEAF_DISTANCES: Array[int] = [0, 250, 500, 1000, 1500, 2048, 3072]
const BASE_LEAF_DISTANCE := 500
const AUTOSAVE_MINUTES: Array[int] = [0, 1, 5, 10]
## What each quality level sets: sun shadows, 3D anti-aliasing (MSAA), and
## the distance (m) of the terrain's finest detail level.
const QUALITY := {
	"low": {"shadows": false, "msaa": Viewport.MSAA_DISABLED, "lod_distance": 48.0},
	"medium": {"shadows": true, "msaa": Viewport.MSAA_DISABLED, "lod_distance": 64.0},
	"high": {"shadows": true, "msaa": Viewport.MSAA_2X, "lod_distance": 96.0},
}
const QUALITY_LEVELS: Array[String] = ["low", "medium", "high"]
## Terrain view distance (m) at a ratio of 1.
const BASE_VIEW_DISTANCE := 2048
## Physics ticks per minute (autosave interval).
const TICKS_PER_MINUTE := 3600
## Volume (dB) of a bus at 0 %.
const SILENT_DB := -80.0

## The options in use (Main reads the file at start; the Options screen
## replaces them on Apply). Use `active()`.
static var _active: GameOptions
## Where options are read and written (scenarios point elsewhere).
static var path := PATH

## Bus name -> volume 0–100 (%).
var volume := {"Master": 100, "Music": 100, "Effects": 100}
var window_mode := "windowed"
## Window size while windowed.
var resolution := Vector2i(1280, 720)
var vsync := true
## Terrain and plants are drawn this far, as a ratio of the default.
var view_distance := 1.0
## Trees are drawn this far (m), never past the terrain (tree_range).
var tree_distance := BASE_TREE_DISTANCE
## Trees have leaves this far (m); past it they are bare shapes.
var leaf_distance := BASE_LEAF_DISTANCE
var quality := "medium"
## The default name in New game and Join.
var player_name := "Dragon"
## 0 = off.
var autosave_minutes := 1
## The HUD shows the way home (HomeMarker).
var home_marker := true
## The HUD shows the frame rate at the top left.
var show_fps := true
## Key bindings (overrides of InputDefaults).
var keys := KeyBindings.new()


## The options in use (defaults until set).
static func active() -> GameOptions:
	if _active == null:
		_active = GameOptions.new()
	return _active


static func set_active(o: GameOptions) -> void:
	_active = o


func copy() -> GameOptions:
	var o := GameOptions.new()
	o.from_config(to_config())
	return o


func equals(other: GameOptions) -> bool:
	return other != null and to_config().encode_to_text() == other.to_config().encode_to_text()


func to_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", VERSION)
	for bus in BUSES:
		cfg.set_value("audio", bus.to_lower(), int(volume.get(bus, 100)))
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "resolution", resolution)
	cfg.set_value("video", "vsync", vsync)
	cfg.set_value("video", "view_distance", view_distance)
	cfg.set_value("video", "tree_distance", tree_distance)
	cfg.set_value("video", "leaf_distance", leaf_distance)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("game", "player_name", player_name)
	cfg.set_value("game", "autosave_minutes", autosave_minutes)
	cfg.set_value("game", "home_marker", home_marker)
	cfg.set_value("game", "show_fps", show_fps)
	keys.write_to(cfg)
	return cfg


## Reads what the file has; a missing or bad value keeps its default.
func from_config(cfg: ConfigFile) -> void:
	migrate(cfg)
	for bus in BUSES:
		var v: Variant = cfg.get_value("audio", bus.to_lower(), volume[bus])
		if v is int or v is float:
			volume[bus] = clampi(roundi(v), 0, 100)
	var mode: Variant = cfg.get_value("video", "window_mode", window_mode)
	if mode is String and WINDOW_MODES.has(mode):
		window_mode = mode
	var res: Variant = cfg.get_value("video", "resolution", resolution)
	if res is Vector2i and res.x >= 640 and res.y >= 360:
		resolution = res
	var vs: Variant = cfg.get_value("video", "vsync", vsync)
	if vs is bool:
		vsync = vs
	var vd: Variant = cfg.get_value("video", "view_distance", view_distance)
	if vd is int or vd is float:
		view_distance = closest_view_distance(float(vd))
	var td: Variant = cfg.get_value("video", "tree_distance", tree_distance)
	if td is int or td is float:
		tree_distance = closest_tree_distance(float(td))
	var ld: Variant = cfg.get_value("video", "leaf_distance", leaf_distance)
	if ld is int or ld is float:
		leaf_distance = closest_leaf_distance(float(ld))
	var q: Variant = cfg.get_value("video", "quality", quality)
	if q is String and QUALITY.has(q):
		quality = q
	var n: Variant = cfg.get_value("game", "player_name", player_name)
	if n is String and name_problem(n).is_empty():
		player_name = (n as String).strip_edges()
	var a: Variant = cfg.get_value("game", "autosave_minutes", autosave_minutes)
	if a is int and AUTOSAVE_MINUTES.has(a):
		autosave_minutes = a
	var hm: Variant = cfg.get_value("game", "home_marker", home_marker)
	if hm is bool:
		home_marker = hm
	var fps: Variant = cfg.get_value("game", "show_fps", show_fps)
	if fps is bool:
		show_fps = fps
	keys.read_from(cfg)


## Brings an older file up to VERSION (a file without a version is version 1).
## Version 2 added the tree distance; in version 1 trees went as far as the
## view distance ratio said, so an old file keeps the trees it had.
static func migrate(cfg: ConfigFile) -> void:
	var version: Variant = cfg.get_value("meta", "version", 1)
	if not (version is int) or version < 2:
		var vd: Variant = cfg.get_value("video", "view_distance", 1.0)
		var ratio := float(vd) if (vd is int or vd is float) else 1.0
		if not cfg.has_section_key("video", "tree_distance"):
			cfg.set_value("video", "tree_distance", closest_tree_distance(BASE_TREE_DISTANCE * ratio))
	cfg.set_value("meta", "version", VERSION)


## Reads the options file; defaults when there is none or it cannot be read.
static func read(file: String = path) -> GameOptions:
	var o := GameOptions.new()
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(file) and cfg.load(file) == OK:
		o.from_config(cfg)
	return o


func write(file: String = path) -> Error:
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	return to_config().save(file)


## What is wrong with a player name, or "".
static func name_problem(text: String) -> String:
	if text.strip_edges().is_empty():
		return "Give your dragon a name"
	if text.strip_edges().length() > GameSetup.MAX_PLAYER_NAME:
		return "Your name is too long (at most %d letters)" % GameSetup.MAX_PLAYER_NAME
	return ""


## What stops these options from being applied, or "".
func problem() -> String:
	return name_problem(player_name)


static func closest_view_distance(ratio: float) -> float:
	var best := 1.0
	for r in VIEW_DISTANCES:
		if absf(r - ratio) < absf(best - ratio):
			best = r
	return best


static func closest_tree_distance(metres: float) -> int:
	var best := BASE_TREE_DISTANCE
	for d in TREE_DISTANCES:
		if absf(d - metres) < absf(best - metres):
			best = d
	return best


static func closest_leaf_distance(metres: float) -> int:
	var best := BASE_LEAF_DISTANCE
	for d in LEAF_DISTANCES:
		if absf(d - metres) < absf(best - metres):
			best = d
	return best


## Volume 0–100 % as dB on a bus (0 % is silent).
static func db_for(percent: int) -> float:
	if percent <= 0:
		return SILENT_DB
	return maxf(linear_to_db(percent / 100.0), SILENT_DB)


func autosave_ticks() -> int:
	return autosave_minutes * TICKS_PER_MINUTE


## Terrain view distance in metres.
func terrain_distance() -> int:
	return roundi(BASE_VIEW_DISTANCE * view_distance)


## How far trees are drawn (m): the tree distance, but not past the terrain.
func tree_range() -> int:
	return mini(tree_distance, terrain_distance())


func shadows() -> bool:
	return QUALITY[quality]["shadows"]


func msaa() -> Viewport.MSAA:
	return QUALITY[quality]["msaa"]


func lod_distance() -> float:
	return QUALITY[quality]["lod_distance"]


## Makes the buses that do not exist yet (children of Master).
static func ensure_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, &"Master")


## Audio volumes, key bindings, window and vsync, anti-aliasing. Everything in a running
## game (view distance, shadows, autosave) is World's and Session's.
func apply_engine(root: Viewport) -> void:
	ensure_buses()
	for bus in BUSES:
		var i := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_volume_db(i, db_for(volume[bus]))
		AudioServer.set_bus_mute(i, int(volume[bus]) <= 0)
	keys.apply()
	if root != null:
		root.msaa_3d = msaa()
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	match window_mode:
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			var was_windowed := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED
			if not was_windowed:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			if DisplayServer.window_get_size() != resolution:
				DisplayServer.window_set_size(resolution)
				var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
				DisplayServer.window_set_position(screen.position + (screen.size - resolution) / 2)
