class_name DragonDef
extends Resource
## One dragon type as data (`content/dragons/*.tres`): proportions, colours
## and movement numbers. Lengths in metres, speeds in m/s, angles in radians.
## See docs/design/dragon.md.

const CONTENT_DIR := "res://content/dragons"

@export var id: StringName
@export var display_name := ""

@export_group("Colours")
@export var color_body := Color(0.62, 0.16, 0.12)
@export var color_belly := Color(0.85, 0.62, 0.33)
@export var color_wing := Color(0.78, 0.36, 0.18)
@export var color_horn := Color(0.9, 0.86, 0.74)
@export var color_eye := Color(1.0, 0.85, 0.2)

@export_group("Proportions (adult)")
## Hips to chest.
@export var body_length := 2.4
## Half the width of the torso.
@export var body_radius := 0.62
@export var neck_length := 2.3
@export var head_length := 1.05
@export var tail_length := 4.4
## Height of the hips above the ground when standing.
@export var leg_length := 1.5
## Length of one wing from shoulder to tip.
@export var wing_length := 6.4

@export_group("Ground")
@export var walk_speed := 5.0
@export var run_speed := 11.0
@export var ground_accel := 25.0
@export var ground_turn_rate := 4.0
@export var gravity := 22.0
## Seconds without ground under the feet before the wings open.
@export var fall_grace := 0.3

@export_group("Air")
## Upward speed of the take-off jump.
@export var takeoff_speed := 6.0
@export var flap_climb := 7.0
@export var flap_speed := 16.0
@export var flap_sprint_speed := 24.0
@export var glide_speed := 18.0
@export var glide_sink := 2.2
@export var dive_speed := 38.0
@export var dive_sink := 18.0
@export var brake_speed := 8.0
@export var brake_sink := 5.0
## Extra sink when gliding far too slowly (just after leaving a cliff).
@export var stall_sink := 6.0
## How fast forward speed changes in the air, m/s².
@export var air_accel := 8.0
## How fast vertical speed changes in the air, m/s².
@export var air_vertical_accel := 14.0
@export var air_turn_rate := 1.4
## Speed above glide speed fades at this rate (m/s²)...
@export var swoop_drag := 2.5
## ...and each m/s of it gives this much lift (m/s upward).
@export var swoop_lift := 0.3

@export_group("Water")
@export var swim_speed := 4.0
@export var swim_sprint_speed := 6.5
@export var swim_vertical_speed := 3.0
@export var swim_accel := 6.0
@export var swim_turn_rate := 2.2
## How far below the surface the feet (origin) float.
@export var float_depth := 1.5


@export_group("Digging")
## Radius of one bite (m).
@export var dig_radius := 1.8
## Bites per second while digging (times the world's dig power ratio).
@export var dig_rate := 2.0
## How far from the chest a bite can reach (m).
@export var dig_reach := 5.0


## True when `content/dragons/<id>.tres` exists.
static func exists(wanted: StringName) -> bool:
	return ResourceLoader.exists(CONTENT_DIR.path_join(String(wanted) + ".tres"))


## The def with this id from `content/dragons/`, or a default one.
static func load_by_id(wanted: StringName) -> DragonDef:
	var path := CONTENT_DIR.path_join(String(wanted) + ".tres")
	if ResourceLoader.exists(path):
		var def := load(path) as DragonDef
		if def != null:
			return def
	var fallback := DragonDef.new()
	fallback.id = wanted
	return fallback
