extends Scenario
## Phase 7: the four species side by side. Headless it checks each model and
## the `dragontypes` list; with a renderer it takes screenshots of all four
## standing (side and front three-quarter) and gliding from above with wings spread.
const TAGS := ["visual", "world"]

const SPECIES: Array[StringName] = [&"fire", &"water", &"ice", &"earth"]
const GAP := 12.0


func run() -> void:
	var cam := camera()
	var w := world()
	DebugConsole.execute("time 11")
	var p := cam.position
	var ground := w.shape.height_at(p.x, p.z) + 60.0
	var models: Array[DragonModel] = []
	for i in SPECIES.size():
		var def := DragonDef.load_by_id(SPECIES[i])
		check(def.id == SPECIES[i] and ContentRegistry.has("dragons", SPECIES[i]), "%s should be content" % SPECIES[i])
		var model := DragonModel.new(def)
		w.add_child(model)
		model.position = Vector3(p.x, ground, p.z + (i - 1.5) * GAP)
		models.append(model)
		check(model.skeleton.get_bone_count() == model.rig.bone_count(), "%s skeleton complete" % SPECIES[i])
		note("%s_triangles" % SPECIES[i], model.mesh_instance.mesh.surface_get_array_len(0) / 3)

	var listing := DebugConsole.execute("dragontypes")
	for id in SPECIES:
		check(listing.contains(String(id) + " ("), "dragontypes should list %s" % id)
	note("dragontypes", listing)
	await wait_frames(20)
	if is_headless():
		return

	for m in models:
		m.set_process(false)
	var center := Vector3(p.x, ground + 1.8, p.z)
	_pose(models, DragonMode.GROUND, 0.0)
	cam.position = center + Vector3(34.0, 3.0, 0.0)
	cam.aim_at(center)
	await wait_frames(3)
	await screenshot("side")
	cam.position = center + Vector3(14.0, 4.0, -30.0)
	cam.aim_at(center)
	await wait_frames(3)
	await screenshot("front")
	_pose(models, DragonMode.AIR, 18.0)
	cam.position = center + Vector3(8.0, 40.0, 0.0)
	cam.aim_at(center)
	await wait_frames(3)
	await screenshot("above")


func _pose(models: Array[DragonModel], mode: int, speed: float) -> void:
	for m in models:
		var anim := m.animator
		anim.mode = mode
		anim.speed = speed
		anim.vertical_speed = -2.2 if mode == DragonMode.AIR else 0.0
		anim.flapping = false
		for i in 120:
			anim.update(1.0 / 60.0)
		m.apply_pose()
