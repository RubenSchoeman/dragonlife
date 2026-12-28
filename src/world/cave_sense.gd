class_name CaveSense
extends Node
## Measures how far in a cave the camera is (`CaveRules.level`) a few times a
## second, glided, for the sky rig (dark fog, dim light), the ambience and the
## dragons' glow. This machine only; nothing is sent. docs/design/caves.md.

const MEASURE_EVERY := 0.25
## How fast `level` follows the measured value (per second): eyes adjusting.
const GLIDE := 2.5

var world: World
## Glided 0 outside .. 1 deep in a cave.
var level := 0.0
## The last measurement, where it was taken and its parts.
var target := 0.0
var at := Vector3.INF
var depth := 0.0
var enclosure := 0.0
var sky_open := 1.0
## Set to force a position (scenarios); otherwise the active camera.
var focus: Node3D

var _since := INF


func _init(p_world: World) -> void:
	world = p_world


func _process(delta: float) -> void:
	var node := focus if focus != null and is_instance_valid(focus) else get_viewport().get_camera_3d()
	if node == null:
		return
	_since += delta
	if _since >= MEASURE_EVERY:
		_since = 0.0
		measure(node.global_position)
	level = move_toward(level, target, GLIDE * delta) if absf(level - target) > 0.001 else target
	if world.sky != null:
		world.sky.in_cave = level


## Measures at `pos` now (sets target, depth, enclosure, sky_open, at).
func measure(pos: Vector3) -> void:
	var t := Time.get_ticks_usec()
	at = pos
	depth = maxf(world.shape.height_at(pos.x, pos.z) - pos.y, 0.0)
	if depth < AmbienceRules.CAVE_DEPTH:
		enclosure = 0.0
		sky_open = 1.0
		target = 0.0
	else:
		enclosure = NestSurvey.enclosure_at(world.terrain_sdf, pos)
		sky_open = CaveRules.sky_open(world.terrain_sdf, world.shape.height_at, pos)
		target = CaveRules.level(depth, enclosure, sky_open)
	PerfStats.since(&"cave_sense", t)


## Line for the console and scenarios.
func describe() -> String:
	return "cave %.2f (target %.2f): %.1f m down, enclosure %.2f, sky %.2f" % [level, target, depth, enclosure, sky_open]
