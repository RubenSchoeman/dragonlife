class_name NightVision
extends Node
## The local player's night vision (G toggles it): a charge that runs down
## while on and fills again while off (like the hunt sense); fades the eyes
## in and out and, in the dark, lifts the sky rig's ambient light (and,
## through the `night_vision` shader global, on cave rock too), thins the
## fog to the reach and takes out a little colour. This machine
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
## Seconds of night vision charged (full at the start).
var charge := INF


func _init(p_dragon: Dragon = null, p_world: World = null) -> void:
	dragon = p_dragon
	world = p_world


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("night_vision") and not event.is_echo():
		toggle()


## Turns it on or off; returns what happened (for the console).
func toggle(want: Variant = null) -> String:
	var turn_on: bool = (not on) if want == null else bool(want)
	if turn_on and not on and dragon != null:
		var why := NightVisionRules.refusal(dragon.is_egg(), dragon.is_dead(), _charge(), full(), rate())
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


## Seconds a full charge lasts (the Night eyes upgrade lengthens it).
func full() -> float:
	return dragon.def.night_seconds if dragon != null else 0.0


## Seconds of charge a second while off.
func rate() -> float:
	return NightVisionRules.refill_rate(full(), dragon.def.night_cooldown) if dragon != null else 0.0


## Share of a full charge left (0..1).
func fraction() -> float:
	return clampf(_charge() / full(), 0.0, 1.0) if full() > 0.0 else 0.0


## Seconds until it may start (0 = ready or on).
func wait() -> float:
	if on:
		return 0.0
	return maxf(full() * NightVisionRules.MIN_START - _charge(), 0.0) / maxf(rate(), 0.001)


func _charge() -> float:
	charge = minf(charge, full())
	return charge


func _process(delta: float) -> void:
	if dragon == null or not is_instance_valid(dragon):
		return
	if on and (dragon.is_dead() or dragon.is_egg()):
		on = false
	charge = NightVisionRules.charge_after(_charge(), on, delta, full(), rate())
	if on and charge <= 0.0:
		on = false
	level = NightVisionRules.glide(level, on, delta)
	strength = NightVisionRules.strength(level, darkness())
	var d := dragon.def
	if world != null and world.sky != null:
		world.sky.night_vision = strength
		world.sky.night_range = d.night_range
	if World.has_visuals():
		RenderingServer.global_shader_parameter_set(&"night_vision", strength)


func _exit_tree() -> void:
	if world != null and is_instance_valid(world) and world.sky != null:
		world.sky.night_vision = 0.0
	if World.has_visuals():
		RenderingServer.global_shader_parameter_set(&"night_vision", 0.0)


## Line for the console and scenarios.
func describe() -> String:
	return "night vision %s: %.1f of %.0f s charged, eyes %.2f, strength %.2f (dark %.2f), reach %.0f m" % [
			"on" if on else "off", _charge(), full(), level, strength, darkness(),
			dragon.def.night_range if dragon != null else 0.0]
