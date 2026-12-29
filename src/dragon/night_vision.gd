class_name NightVision
extends Node
## The local player's night vision (G toggles it): fades the eyes in and out
## and, in the dark, lifts the sky rig's ambient light, thins the fog to the
## reach, takes out colour and lights the rock round the head. This machine
## only: nothing is sent, other players see nothing. NightVisionRules holds
## the numbers. See docs/design/night_vision.md.

var dragon: Dragon
var world: World
## Turned on (the eyes still adjust over NightVisionRules.FADE).
var on := false
## The eyes' adjustment, 0..1.
var level := 0.0
## Strength shown now (0..1): level times how dark it is.
var strength := 0.0
## Set to force how dark it is (scenarios); < 0 = from the clock and caves.
var darkness_override := -1.0

var _light: OmniLight3D


func _init(p_dragon: Dragon = null, p_world: World = null) -> void:
	dragon = p_dragon
	world = p_world


func _ready() -> void:
	if World.has_visuals():
		_light = OmniLight3D.new()
		_light.name = "NightLight"
		_light.light_color = NightVisionRules.TINT
		_light.shadow_enabled = false
		_light.light_specular = 0.0
		_light.omni_attenuation = 1.5
		_light.visible = false
		add_child(_light)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("night_vision") and not event.is_echo():
		toggle()


## Turns it on or off; returns what happened (for the console).
func toggle(want: Variant = null) -> String:
	var turn_on: bool = (not on) if want == null else bool(want)
	if turn_on and dragon != null:
		var why := NightVisionRules.refusal(dragon.is_egg(), dragon.is_dead())
		if why != "":
			on = false
			return why
	on = turn_on
	return "Night vision %s" % ("on" if on else "off")


## How dark it is where the camera is (0..1).
func darkness() -> float:
	if darkness_override >= 0.0:
		return darkness_override
	if world == null:
		return 0.0
	var cave := world.cave_sense.level if world.cave_sense != null else 0.0
	return NightVisionRules.darkness(world.clock.daylight(), cave)


func _process(delta: float) -> void:
	if dragon == null or not is_instance_valid(dragon):
		return
	if on and (dragon.is_dead() or dragon.is_egg()):
		on = false
	level = NightVisionRules.glide(level, on, delta)
	strength = NightVisionRules.strength(level, darkness())
	var d := dragon.def
	if world != null and world.sky != null:
		world.sky.night_vision = strength
		world.sky.night_sight = d.night_sight
		world.sky.night_range = d.night_range
	if _light != null:
		_light.visible = strength > 0.001
		if _light.visible:
			_light.light_energy = NightVisionRules.light_energy(strength, d.night_sight)
			_light.omni_range = d.night_range
			var at := dragon.model.eye_position() if dragon.model != null \
					else dragon.global_position + Vector3.UP * d.leg_length * 2.0
			_light.global_position = at


func _exit_tree() -> void:
	if world != null and is_instance_valid(world) and world.sky != null:
		world.sky.night_vision = 0.0


## Line for the console and scenarios.
func describe() -> String:
	return "night vision %s: eyes %.2f, strength %.2f (dark %.2f), sight %.2f, reach %.0f m" % [
			"on" if on else "off", level, strength, darkness(), dragon.def.night_sight if dragon != null else 0.0,
			dragon.def.night_range if dragon != null else 0.0]
