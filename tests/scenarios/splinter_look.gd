extends Scenario
## The splinter dragon's look: quills along back and flanks, a crown of
## spikes, limb spikes and a burst of spikes on the tail. Headless it checks
## the model; with a renderer it takes close pictures, alone and by a fire
## dragon.


func run() -> void:
	var cam := camera()
	var w := world()
	DebugConsole.execute("time 11")
	var p := cam.position
	var ground := w.shape.height_at(p.x, p.z) + 60.0
	var def := DragonDef.load_by_id(&"splinter")
	check(ContentRegistry.has("dragons", &"splinter"), "splinter should be content")
	var plain := def.duplicate() as DragonDef
	plain.quill_length = 0.0
	plain.crown_spikes = 0
	plain.limb_spikes = false
	plain.tail_tip = &"none"
	var spiked := _triangles(def)
	var bare := _triangles(plain)
	note("triangles", spiked)
	note("spikes", (spiked - bare) / 3)
	check(spiked - bare >= 3 * 60, "a splinter dragon should carry at least 60 spikes, has %d" % ((spiked - bare) / 3))

	var models: Array[DragonModel] = []
	for id: StringName in [&"splinter", &"fire"]:
		var model := DragonModel.new(DragonDef.load_by_id(id))
		w.add_child(model)
		model.position = Vector3(p.x, ground, p.z + 18.0 * models.size())
		models.append(model)
	await wait_frames(20)
	if is_headless():
		return

	for m in models:
		m.set_process(false)
	var center := Vector3(p.x, ground + 1.8, p.z)
	_pose(models, DragonMode.GROUND, 0.0)
	for shot: Array in [["side", Vector3(9.5, 1.0, 0.5)], ["front", Vector3(5.0, 2.0, -8.0)], ["rear", Vector3(5.0, 3.0, 8.5)], ["top", Vector3(0.5, 11.0, 1.0)]]:
		cam.position = center + shot[1]
		cam.aim_at(center)
		await wait_frames(3)
		await screenshot(shot[0])
	# Close on the head, and on the flank.
	var head_at := models[0].global_position + Vector3(0.0, 3.6, -4.2)
	for shot: Array in [["head", head_at, Vector3(2.6, 0.5, -1.8)], ["face", head_at, Vector3(0.9, 0.2, -3.2)], ["flank", center, Vector3(4.5, 1.5, 3.0)]]:
		cam.position = (shot[1] as Vector3) + (shot[2] as Vector3)
		cam.aim_at(shot[1])
		await wait_frames(3)
		await screenshot(shot[0])
	var between := center + Vector3(0.0, 0.0, 9.0)
	cam.position = between + Vector3(22.0, 4.0, 0.0)
	cam.aim_at(between)
	await wait_frames(3)
	await screenshot("by_fire")
	_pose(models, DragonMode.AIR, 18.0)
	cam.position = center + Vector3(4.0, 17.0, 6.0)
	cam.aim_at(center)
	await wait_frames(3)
	await screenshot("gliding")


func _triangles(def: DragonDef) -> int:
	return (DragonMeshBuilder.build_arrays(DragonRig.new(def), def)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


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
