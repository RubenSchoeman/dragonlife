extends Scenario
## Phase 2: the dragon model and its animation. Builds one in front of the free
## camera and (with a renderer) takes screenshots of each pose.
const TAGS := ["visual", "world"]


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
	var anim := model.animator
	await wait_frames(30)
	check(anim.wing_fold() > 0.9, "Wings should be folded when standing")
	var hand := model.skeleton.find_bone("wing_l_hand")
	check(not model.skeleton.get_bone_pose_rotation(hand).is_equal_approx(Quaternion.IDENTITY), "The animator should pose the skeleton")
	if is_headless():
		return

	# Poses are advanced by hand so each screenshot is the same every run.
	model.set_process(false)
	var poses := {
		"stand": {"view": Vector3(8.0, 1.5, -4.0)},
		"look": {"look_yaw": 1.2, "look_pitch": 0.3, "view": Vector3(-6.0, 2.5, -8.0)},
		"walk": {"speed": 5.0, "time": 2.2, "view": Vector3(9.0, 1.0, 0.0)},
		"run": {"speed": 11.0, "time": 2.1, "view": Vector3(9.0, 1.0, 0.0)},
		"flap_up": {"mode": DragonMode.AIR, "flapping": true, "speed": 2.0, "vertical_speed": 6.0, "time": 2.2, "view": Vector3(8.0, 2.0, -7.0)},
		"flap_down": {"mode": DragonMode.AIR, "flapping": true, "speed": 14.0, "vertical_speed": 4.0, "time": 2.6, "view": Vector3(8.0, 2.0, -7.0)},
		"glide": {"mode": DragonMode.AIR, "speed": 18.0, "vertical_speed": -2.2, "view": Vector3(6.0, 4.0, 9.0)},
		"turn": {"mode": DragonMode.AIR, "speed": 18.0, "vertical_speed": -2.2, "turn_rate": 1.2, "view": Vector3(1.0, 5.0, 11.0)},
		"dive": {"mode": DragonMode.AIR, "speed": 34.0, "vertical_speed": -18.0, "view": Vector3(10.0, 1.0, 0.0)},
		"swim": {"mode": DragonMode.SWIM, "speed": 4.0, "view": Vector3(8.0, 3.0, -5.0)},
	}
	var center := model.position + Vector3(0.0, 1.6, 0.5)
	for label: String in poses:
		var pose: Dictionary = poses[label]
		anim.mode = pose.get("mode", DragonMode.GROUND)
		anim.speed = pose.get("speed", 0.0)
		anim.vertical_speed = pose.get("vertical_speed", 0.0)
		anim.flapping = pose.get("flapping", false)
		anim.turn_rate = pose.get("turn_rate", 0.0)
		anim.look_yaw = pose.get("look_yaw", 0.0)
		anim.look_pitch = pose.get("look_pitch", 0.0)
		for i in int(float(pose.get("time", 2.0)) * 60.0):
			anim.update(1.0 / 60.0)
		model.apply_pose()
		cam.position = center + pose["view"]
		cam.aim_at(center)
		await wait_frames(3)
		await screenshot(label)
