extends Scenario
## Side branch feature/dragon-scales: how the dragons look up close. Builds
## every species at each grown stage (and two hybrids) in the air in front of
## the free camera, poses them by hand and (with a renderer) takes close
## shots of the legs standing, walking and flying (no see-through gaps), a
## line-up of them all, and measures the frame cost of a crowd of animated
## dragons with the scales on and off (console `scales`).
## See docs/design/dragon.md, "Scales and closed legs".

const STAGES: Array[StringName] = [&"hatchling", &"juvenile", &"adolescent", &"adult"]
## Hybrids: [body species, elements].
const HYBRIDS := [[&"fire", [&"fire", &"water"]], [&"earth", [&"earth", &"ice"]]]
## The crowd: how many dragons, in rings this far out (m), and how long each
## measurement runs.
const CROWD := 24
const CROWD_NEAR := 12.0
const CROWD_FAR := 160.0
const MEASURE_SECONDS := 6.0
## Species with close shots of the scales (back, flank, tail).
const SCALE_SHOTS: Array[StringName] = [&"fire", &"ice"]


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var cam := camera()
	DebugConsole.execute("time 11")
	var base := cam.position
	base.y = world().shape.height_at(base.x, base.z) + 120.0

	# Every species at every stage, and the hybrids: the mesh is closed and
	# sane at every size.
	var defs := {}
	for species: DragonDef in ContentRegistry.all("dragons"):
		for stage_id in STAGES:
			defs["%s_%s" % [species.id, stage_id]] = GrowthRules.grown_def(species, GrowthRules.by_id(stage_id))
	for h: Array in HYBRIDS:
		var d := GrowthRules.grown_def(DragonDef.load_by_id(h[0]), GrowthRules.by_id(&"adult"))
		var elements: Array[StringName] = []
		elements.assign(h[1])
		HybridRules.tint(d, elements)
		defs["hybrid_%s_%s" % [h[0], h[1][1]]] = d
	for key: String in defs:
		var def: DragonDef = defs[key]
		var rig := DragonRig.new(def)
		var parts := DragonMeshBuilder.build_parts(rig, def, {}, true)
		var arrays: Array = parts["arrays"]
		var tris: int = arrays[Mesh.ARRAY_VERTEX].size() / 3
		var scales := DragonMeshBuilder.scale_triangles(parts)
		note("mid_scale_tris_" + key, DragonMeshBuilder.mid_scale_triangles(parts))
		note("tris_" + key, tris)
		note("scale_tris_" + key, scales)
		check(tris < 1400, "%s: under 1400 triangles (%d)" % [key, tris])
		check(scales > 0, "%s: has scales (%d triangles)" % [key, scales])
		var open := DragonMeshBuilder.open_edges(arrays, DragonMeshBuilder.leg_bones(rig), parts["plain_vertices"])
		check(open == 0, "%s: the legs are closed (%d open edges)" % [key, open])
	# The console switch rebuilds the dragons drawn here (the player's too).
	var said := DebugConsole.execute("scales off")
	check(said.begins_with("Scales off"), "`scales off` (%s)" % said)
	var player_model := dragon().model
	var plain := 0
	if player_model != null:
		plain = (player_model.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	DebugConsole.execute("scales on")
	if player_model != null:
		var n := (player_model.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		check(n > plain, "`scales on` gives the player's dragon its scales back (%d > %d vertices)" % [n, plain])
	said = DebugConsole.execute("scales")
	check(said.begins_with("Scales on"), "`scales` tells the state (%s)" % said)
	note("scales_command", said)

	# Folded wings on the ground, every species and stage: the arm back,
	# the forearm forward, the tip back and up over the hips, close in.
	for key: String in defs:
		var def: DragonDef = defs[key]
		var model := DragonModel.new(def)
		world().add_child(model)
		model.position = base + Vector3(0.0, 0.0, 30.0)
		model.set_process(false)
		_pose(model, {"speed": 3.0, "time": 2.0})
		var w := _wing_points(model, "r")
		var r := def.body_radius
		note("fold_%s" % key, "tip %s over hips %s" % [(w["tip"] - w["hips"]).snappedf(0.01), w["hips"].snappedf(0.01)])
		check(w["elbow"].z > w["shoulder"].z and w["wrist"].z < w["elbow"].z, "%s: folded arm back, forearm forward" % key)
		check(w["tip"].z > w["hips"].z - r and w["tip"].y > w["hips"].y + r * 0.5, "%s: wingtip back and up over the hips" % key)
		var widest := maxf(maxf(w["elbow"].x, w["wrist"].x), w["tip"].x)
		check(widest < r * 2.0 and widest > r * 0.8, "%s: folded close along the flank (out %.2f m, body radius %.2f)" % [key, widest, r])
		model.queue_free()
	await wait_frames(2)

	# Folding and unfolding blend over time, joint by joint: take-off
	# (gliding off), landing and the display, at 60 frames a second.
	var unfold_model := DragonModel.new(defs["fire_adult"])
	world().add_child(unfold_model)
	unfold_model.position = base + Vector3(0.0, 0.0, 30.0)
	unfold_model.set_process(false)
	_pose(unfold_model, {})
	for change: Dictionary in [{"label": "takeoff", "mode": DragonMode.AIR}, {"label": "landing", "mode": DragonMode.GROUND},
			{"label": "display", "displaying": true}, {"label": "display_end", "displaying": false}]:
		var r := _blend_steps(unfold_model, change)
		note("unfold_%s" % change["label"], r)
		check(r["biggest_step"] < 0.22, "%s: no wing bone snaps (biggest turn in a frame %.3f rad)" % [change["label"], r["biggest_step"]])
		check(r["seconds"] > 0.5 and r["seconds"] < 1.0, "%s: the wings take %.2f s to change" % [change["label"], r["seconds"]])
		if change["label"] == "takeoff":
			check(r["in_order"], "takeoff: the shoulder opens before the elbow, the elbow before the finger")
		if change["label"] == "landing":
			check(r["in_order"], "landing: the finger folds first, the shoulder last")
	if is_headless():
		unfold_model.queue_free()
		return

	# Mid-unfold, from the side and from above.
	_pose(unfold_model, {})
	unfold_model.animator.mode = DragonMode.AIR
	var shot_at := [0.15, 0.3]
	var t_now := 0.0
	for at: float in shot_at:
		while t_now < at:
			unfold_model.animator.update(1.0 / 60.0)
			t_now += 1.0 / 60.0
		unfold_model.apply_pose()
		await _fold_shots(unfold_model, "fire_adult_unfold_%dms" % int(at * 1000.0))
	unfold_model.queue_free()

	# Close shots of the legs, posed by hand so each shot is the same every run.
	var poses := {
		"stand": {},
		"walk": {"speed": 5.0, "time": 2.2},
		"run": {"speed": 11.0, "time": 2.1},
		"fly": {"mode": DragonMode.AIR, "flapping": true, "speed": 14.0, "vertical_speed": 4.0, "time": 2.6},
	}
	for species: DragonDef in ContentRegistry.all("dragons"):
		for stage_id: StringName in [&"hatchling", &"adult"]:
			var def: DragonDef = defs["%s_%s" % [species.id, stage_id]]
			var model := DragonModel.new(def)
			world().add_child(model)
			model.position = base
			model.set_process(false)
			for label: String in poses:
				if stage_id == &"hatchling" and label != "walk":
					continue
				_pose(model, poses[label])
				await _leg_shots(model, "%s_%s_%s" % [species.id, stage_id, label], label == "fly")
			_pose(model, poses["stand"])
			await _fold_shots(model, "%s_%s" % [species.id, stage_id])
			if species.id in SCALE_SHOTS:
				await _scale_shots(model, "%s_%s" % [species.id, stage_id])
			model.queue_free()
			await wait_frames(2)

	# The line-up: every adult and the hybrids side by side.
	var lineup: Array[DragonModel] = []
	var x := 0.0
	for key: String in defs:
		if not key.ends_with("_adult") and not key.begins_with("hybrid_"):
			continue
		var model := DragonModel.new(defs[key])
		world().add_child(model)
		model.position = base + Vector3(x, 0.0, 0.0)
		model.set_process(false)
		_pose(model, poses["walk"])
		lineup.append(model)
		x += 6.0
	cam.position = base + Vector3(x * 0.5 - 3.0, 4.0, -16.0)
	cam.aim_at(base + Vector3(x * 0.5 - 3.0, 1.5, 0.0))
	await wait_frames(4)
	await screenshot("lineup")
	for m in lineup:
		m.queue_free()
	await wait_frames(2)

	await _crowd(base)


## Applies a pose (DragonAnimator fields) to `model`'s skeleton.
func _pose(model: DragonModel, pose: Dictionary) -> void:
	var anim := DragonAnimator.new(model.def)
	model.animator = anim
	anim.mode = pose.get("mode", DragonMode.GROUND)
	anim.speed = pose.get("speed", 0.0)
	anim.vertical_speed = pose.get("vertical_speed", 0.0)
	anim.flapping = pose.get("flapping", false)
	for i in int(float(pose.get("time", 2.0)) * 60.0):
		anim.update(1.0 / 60.0)
	model.apply_pose()


## Two close shots of the hind and fore legs: from the side, low, and from
## behind (or from below when flying).
func _leg_shots(model: DragonModel, label: String, flying: bool) -> void:
	var cam := camera()
	var r := model.def.body_radius
	var hind := _bone_at(model, &"leg_hr_lower")
	var fore := _bone_at(model, &"leg_fr_lower")
	cam.position = hind.lerp(fore, 0.3) + Vector3(r * 3.2, r * (-1.6 if flying else 0.3), r * 1.2)
	cam.aim_at(hind.lerp(fore, 0.3))
	await wait_frames(3)
	await screenshot(label + "_side")
	cam.position = hind + Vector3(r * 1.4, r * (-2.6 if flying else 0.6), r * 3.2)
	cam.aim_at(hind)
	await wait_frames(3)
	await screenshot(label + "_back")


## The folded wings standing: from the side and from above.
func _fold_shots(model: DragonModel, label: String) -> void:
	var cam := camera()
	var r := model.def.body_radius
	var mid := _bone_at(model, &"hips").lerp(_bone_at(model, &"chest"), 0.5)
	cam.position = mid + Vector3(r * 9.0, r * 1.0, r * 1.5)
	cam.aim_at(mid)
	await wait_frames(3)
	await screenshot("%s_fold_side" % label)
	cam.position = mid + Vector3(r * 0.5, r * 10.0, r * 3.0)
	cam.aim_at(mid)
	await wait_frames(3)
	await screenshot("%s_fold_top" % label)


## Close shots of the scales standing: the back from above, the flank from
## the side, the tail from behind and above.
func _scale_shots(model: DragonModel, label: String) -> void:
	var cam := camera()
	var r := model.def.body_radius
	var hips := _bone_at(model, &"hips")
	var chest := _bone_at(model, &"chest")
	var mid := hips.lerp(chest, 0.5)
	var tail := _bone_at(model, &"tail2")
	var shots := {
		"back": [mid + Vector3(r * 2.0, r * 4.0, r * 2.5), mid],
		"flank": [mid + Vector3(r * 4.5, r * 0.6, 0.0), mid],
		"tail": [tail + Vector3(r * 2.2, r * 3.0, r * 3.0), tail],
	}
	for k: String in shots:
		cam.position = shots[k][0]
		cam.aim_at(shots[k][1])
		await wait_frames(3)
		await screenshot("%s_scales_%s" % [label, k])


## Changes the animator's state (`change`: mode, displaying) on a still model
## and steps it at 60 frames a second until every joint has reached its end:
## the biggest turn of a wing bone in one frame (rad), how long it took (s),
## and whether the joints kept in order all the way (the arm never more
## folded than the forearm, nor the forearm than the finger: opening the
## shoulder goes first, folding the finger).
func _blend_steps(model: DragonModel, change: Dictionary) -> Dictionary:
	var anim := model.animator
	anim.mode = change.get("mode", anim.mode)
	anim.displaying = change.get("displaying", anim.displaying)
	var bones := ["wing_r_arm", "wing_r_fore", "wing_r_hand"]
	var last := {}
	for b: String in bones:
		last[b] = anim.rotations[StringName(b)]
	var target := Vector3.ONE if anim.wing_joint_folds().x < 0.5 else Vector3.ZERO
	var biggest := 0.0
	var seconds := 0.0
	var in_order := true
	while seconds < 3.0 and anim.wing_joint_folds() != target:
		anim.update(1.0 / 60.0)
		seconds += 1.0 / 60.0
		var j := anim.wing_joint_folds()
		if j.x > j.y + 0.001 or j.y > j.z + 0.001:
			in_order = false
		for b: String in bones:
			var q: Quaternion = anim.rotations[StringName(b)]
			biggest = maxf(biggest, (last[b] as Quaternion).angle_to(q))
			last[b] = q
	model.apply_pose()
	return {"biggest_step": snappedf(biggest, 0.001), "seconds": snappedf(seconds, 0.01), "in_order": in_order}


## The right or left wing's joints and tip, and the hips, in the model's
## frame (posed).
func _wing_points(model: DragonModel, tag: String) -> Dictionary:
	var sk := model.skeleton
	var out := {}
	var names := {"shoulder": "wing_%s_arm", "elbow": "wing_%s_fore", "wrist": "wing_%s_hand"}
	for k: String in names:
		out[k] = sk.get_bone_global_pose(sk.find_bone(names[k] % tag)).origin
	var hand := sk.get_bone_global_pose(sk.find_bone("wing_%s_hand" % tag))
	var rig := model.rig
	out["tip"] = hand * ((rig.points[StringName("wing_%s_tip" % tag)] as Vector3) - rig.position_of(StringName("wing_%s_hand" % tag)))
	out["hips"] = sk.get_bone_global_pose(sk.find_bone("hips")).origin
	return out


func _bone_at(model: DragonModel, bone: StringName) -> Vector3:
	var i := model.skeleton.find_bone(bone)
	return model.skeleton.global_transform * model.skeleton.get_bone_global_pose(i).origin


## A crowd of animated adults round the camera: frame time with the scales
## on and off.
func _crowd(base: Vector3) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var cam := camera()
	cam.position = base + Vector3(0.0, 3.0, 0.0)
	cam.aim_at(base + Vector3(0.0, 0.0, -40.0))
	var species := ContentRegistry.all("dragons")
	var models: Array[DragonModel] = []
	for i in CROWD:
		var t := float(i) / (CROWD - 1)
		var def := GrowthRules.grown_def(species[i % species.size()], GrowthRules.by_id(&"adult"))
		var model := DragonModel.new(def)
		world().add_child(model)
		# A fan in front of the camera, near to far.
		var dist := lerpf(CROWD_NEAR, CROWD_FAR, t * t)
		var side := (float(i % 5) - 2.0) * 0.18
		model.position = base + Vector3(sin(side) * dist, -1.5, -cos(side) * dist)
		model.animator.speed = 5.0 if i % 2 == 0 else 0.0
		model.animator.mode = DragonMode.AIR if i % 3 == 0 else DragonMode.GROUND
		model.animator.flapping = i % 3 == 0
		models.append(model)
	await wait_frames(30)
	await screenshot("crowd")
	for scales: bool in [false, true, false, true]:
		DebugConsole.execute("scales %s" % ("on" if scales else "off"))
		await wait_frames(20)
		var r := await _measure()
		var key := "crowd_%s" % ("scales" if scales else "plain")
		# Two runs each: keep the lower average (less noise from the world).
		if not _notes.has(key + "_avg_ms") or r["avg"] < float(_notes[key + "_avg_ms"]):
			note(key + "_avg_ms", r["avg"])
			note(key + "_p99_ms", r["p99"])
			note(key + "_primitives", r["primitives"])
			note(key + "_draw_calls", r["draws"])
	for m in models:
		m.queue_free()
	DebugConsole.execute("scales on")


var _notes := {}


func note(key: String, value: Variant) -> void:
	_notes[key] = value
	super.note(key, value)


func _measure() -> Dictionary:
	var frames := PackedFloat32Array()
	var elapsed := 0.0
	var last := Time.get_ticks_usec()
	var prims := 0
	var draws := 0
	while elapsed < MEASURE_SECONDS:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		elapsed += dt
		frames.append(dt * 1000.0)
		prims = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		draws = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var sorted := frames.duplicate()
	sorted.sort()
	var sum := 0.0
	for f in frames:
		sum += f
	return {"avg": snappedf(sum / frames.size(), 0.01), "p99": snappedf(sorted[int(sorted.size() * 0.99)], 0.01),
			"primitives": prims, "draws": draws}
