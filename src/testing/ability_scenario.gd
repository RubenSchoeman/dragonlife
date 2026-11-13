class_name AbilityScenario
extends Scenario
## Helpers for the ability scenarios (tests/scenarios/ability_*.gd): put an
## animal or a corpse in front of the dragon, aim the head at it, breathe
## for a while, find an edible plant.


func session() -> Session:
	return main().session


func player() -> NetPlayer:
	return session().players[multiplayer.get_unique_id()]


func fauna_def(id: StringName) -> FaunaDef:
	return ContentRegistry.get_def("fauna", id) as FaunaDef


## A point on the ground `dist` m in front of the dragon.
func ahead(dist: float) -> Vector3:
	var d := dragon()
	var p := d.global_position + d.motion.forward() * dist
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)


## Turns the head (look direction) toward `target`.
func aim_at(target: Vector3) -> void:
	var d := dragon()
	var mouth := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
	var dir := (target - mouth).normalized()
	d.input.look_yaw = atan2(-dir.x, -dir.z)
	d.input.look_pitch = asin(clampf(dir.y, -1.0, 1.0))


## Holds the ability key for `seconds`.
func breathe(seconds: float) -> void:
	var d := dragon()
	d.input.ability = true
	await wait_seconds(seconds)
	d.input.ability = false
	await wait_physics_frames(2)


## Breathes at an animal standing still (fauna paused); returns the health
## it lost.
func breathe_at(c: Creature, seconds: float) -> float:
	var before := c.health
	aim_at(CombatRules.centre(c))
	await breathe(seconds)
	return before - c.health


## The nearest edible plant of `flora_id` in the nearest `biome`, or {}.
func find_plant(biome: StringName, flora_id: StringName) -> Dictionary:
	var w := world()
	var d := dragon()
	var area := w.biomes.find(w.shape, biome, Vector2(d.global_position.x, d.global_position.z))
	if area == Vector2.INF:
		return {}
	for ring in 12:
		for p in TerrainShape._ring_points(ring):
			var at := area + Vector2(p) * 16.0
			var plant := session().plants.nearest(Vector3(at.x, w.shape.height_at(at.x, at.y), at.y), 10.0)
			if not plant.is_empty() and (plant["def"] as FloraDef).id == flora_id:
				return plant
	return {}


## Stands the dragon `dist` m from `base`, facing it. True once landed.
func stand_facing(base: Vector3, dist: float) -> bool:
	var d := dragon()
	var yaw := 0.0
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var stand := base - forward * dist
	session().teleport_local(Vector3(stand.x, world().shape.height_at(stand.x, stand.z) + 1.0, stand.z))
	d.motion.yaw = yaw
	d.rotation.y = yaw
	d.input.look_yaw = yaw
	return await wait_for_landing(30.0)


## Puts the camera beside the dragon for a picture.
func look_from_side() -> void:
	var d := dragon()
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.5
	await wait_frames(3)
