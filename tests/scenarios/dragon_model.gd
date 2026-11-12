extends Scenario
## Phase 2: the dragon model. Builds one in front of the free camera and (with
## a renderer) takes screenshots from several sides.


func run() -> void:
	var cam := camera()
	var w := world()
	DebugConsole.execute("time 11")
	var model := DragonModel.new(DragonDef.load_by_id(&"fire"))
	w.add_child(model)
	var p := cam.position
	model.position = Vector3(p.x, w.shape.height_at(p.x, p.z) + 60.0, p.z)

	check(model.skeleton.get_bone_count() == model.rig.bone_count(), "Skeleton should have every rig bone")
	check(model.skeleton.find_bone("wing_l_hand") >= 0, "Skeleton should have named bones")
	check(model.mesh_instance.mesh.get_surface_count() == 1, "The dragon should be one surface")
	check(model.mesh_instance.skin != null, "The mesh should be skinned")
	note("bones", model.skeleton.get_bone_count())
	note("triangles", model.mesh_instance.mesh.surface_get_array_len(0) / 3)
	if is_headless():
		return
	var center := model.position + Vector3(0.0, 1.6, 0.5)
	var views := {
		"side": Vector3(9.0, 1.0, 0.0), "front": Vector3(-4.0, 2.0, -9.0),
		"top": Vector3(0.5, 13.0, 3.0), "back": Vector3(5.0, 4.0, 9.0), "below": Vector3(4.0, -7.0, -6.0)}
	for label: String in views:
		cam.position = center + views[label]
		cam.aim_at(center)
		await wait_frames(4)
		await screenshot(label)
