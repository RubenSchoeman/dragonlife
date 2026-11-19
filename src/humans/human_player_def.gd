class_name HumanPlayerDef
extends BodyDef
## A human a player plays, as data (`content/players/<id>.tres`): its size,
## how it moves, and (BodyDef) its vitals. Its look is a soldier's
## (`look`, a HumanDef id). See docs/design/human_player.md ("Part B").

@export_group("Body")
## The soldier it is drawn as (`content/humans/<look>.tres`).
@export var look := &"footman"
## The collision capsule (m).
@export var height := 1.75
@export var radius := 0.3

## What it carries (WeaponDef ids, `content/weapons/`), in switch order;
## it starts with the first.
@export var weapons: Array[StringName] = [&"sword", &"spear", &"bow", &"crossbow", &"lance"]

@export_group("Ground")
@export var walk_speed := 1.6
@export var run_speed := 5.5
@export var ground_accel := 20.0
## Turning toward the way it moves (rad/s).
@export var turn_rate := 10.0
@export var gravity := 20.0
## Upward speed of a jump (m/s); about v² / 2g high.
@export var jump_speed := 5.0
## Stamina one jump costs.
@export var jump_stamina := 6.0
## Falls no faster than this (m/s).
@export var max_fall_speed := 45.0
## How far the move keys steer it in the air (share of ground_accel).
@export_range(0.0, 1.0) var air_control := 0.2

@export_group("Water")
@export var swim_speed := 1.4
@export var swim_sprint_speed := 2.4
@export var swim_vertical_speed := 1.2
@export var swim_accel := 4.0
## How far below the surface its feet (origin) float.
@export var float_depth := 1.4


## A landing may carry a run's forward speed without hurting.
func safe_forward_speed() -> float:
	return run_speed


## What is wrong with its numbers (empty when all is well; its `look` is
## checked by the ContentRegistry).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if walk_speed <= 0.0 or run_speed < walk_speed or swim_speed <= 0.0 or swim_sprint_speed < swim_speed:
		out.append("player %s: speeds must be over 0, run at least walk, swim sprint at least swim" % id)
	if height <= radius * 2.0:
		out.append("player %s: height must be more than twice the radius" % id)
	return out


static func by_id(p_id: StringName) -> HumanPlayerDef:
	return ContentRegistry.get_def("players", p_id) as HumanPlayerDef


## The human player every human plays (the first in content/players).
static func default_def() -> HumanPlayerDef:
	var def := by_id(&"human")
	return def if def != null else HumanPlayerDef.new()
