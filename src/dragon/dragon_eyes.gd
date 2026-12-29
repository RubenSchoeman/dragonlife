class_name DragonEyes
extends Node
## Makes a dragon's eyes glow in the dark (owner play-test 2026-12-29, in
## place of the light a dragon used to carry in caves): emission on the eye
## mesh only, so nothing round it is lit. How dark: the night and how far in
## a cave the camera is (NightVisionRules.darkness, eye_glow). Thin node,
## with a screen only. docs/design/night_vision.md, "Glowing eyes".

var dragon: Dragon
## The glow set last (0..1).
var glow := 0.0


func _init(p_dragon: Dragon) -> void:
	dragon = p_dragon


func _process(_delta: float) -> void:
	var world := dragon.world
	if dragon.model == null or world == null:
		return
	var cave := world.cave_sense.level if world.cave_sense != null else 0.0
	var amount := NightVisionRules.eye_glow(NightVisionRules.darkness(world.clock.daylight(), cave))
	if dragon.is_dead():
		amount = 0.0
	glow = amount
	dragon.model.set_eye_glow(glow)
