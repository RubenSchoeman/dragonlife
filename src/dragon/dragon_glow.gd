class_name DragonGlow
extends OmniLight3D
## The soft light a dragon carries in caves (`DragonDef.glow_color`), lit by
## how far in a cave the camera is (`CaveSense`) and the dragon's distance
## from it (`CaveRules.glow`). Thin node; off (hidden) outside caves.

var dragon: Dragon


func _init(p_dragon: Dragon) -> void:
	dragon = p_dragon
	shadow_enabled = false
	light_specular = 0.2
	omni_attenuation = 1.2
	visible = false


func _process(_delta: float) -> void:
	var world := dragon.world
	var cam := get_viewport().get_camera_3d()
	if world == null or world.cave_sense == null or cam == null or dragon.def == null or dragon.is_egg():
		visible = false
		return
	var energy := CaveRules.glow(world.cave_sense.level, cam.global_position.distance_to(dragon.global_position))
	visible = energy > 0.01
	if not visible:
		return
	var size := dragon.size()
	light_energy = energy
	light_color = dragon.def.glow_color
	omni_range = CaveRules.GLOW_RANGE * maxf(size, 0.35)
	# A little above the back (the def is already grown to its stage).
	position = Vector3(0.0, dragon.def.leg_length + dragon.def.body_radius * 2.0 + 0.4 * size, 0.0)
