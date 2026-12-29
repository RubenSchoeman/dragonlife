extends Scenario
## Side branch feature/dragon-scales: how the dragons look up close. Builds
## every species at each grown stage (and two hybrids) in the air in front of
## the free camera, poses them by hand and (with a renderer) takes close
## shots of the legs standing, walking and flying (no see-through gaps), a
## line-up of them all, and measures the frame cost of a crowd of animated
## dragons with the scales on and off (console `scales`).
## See docs/design/dragon.md, "Scales and closed legs".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := ["visual"]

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

	# Folded wings on the ground, every species and stage, as a big bird
	# folds: a flat Z along the flank (the arm back, the forearm forward to a
	# wrist at the front of the ribcage, the hand back to a tip over the
	# lower back), a little above the body's middle, nothing sticking out or
	# up, the membrane pleated, clear of the body and of the legs through a
	# walk and a gallop.
	for key: String in defs:
		var def: DragonDef = defs[key]
		var model := DragonModel.new(def)
		world().add_child(model)
		model.position = base + Vector3(0.0, 0.0, 30.0)
		model.set_process(false)
		_pose(model, {"speed": 3.0, "time": 2.0})
		var w := _wing_points(model, "r")
		var r := def.body_radius
		var mid_y: float = w["hips"].y
		note("fold_%s" % key, "elbow %s wrist %s tip %s (hips %s)" % [(w["elbow"] - w["hips"]).snappedf(0.01),
				(w["wrist"] - w["hips"]).snappedf(0.01), (w["tip"] - w["hips"]).snappedf(0.01), w["hips"].snappedf(0.01)])
		check(w["elbow"].z > w["shoulder"].z and w["wrist"].z < w["elbow"].z and w["tip"].z > w["wrist"].z,
				"%s: a Z: the arm back, the forearm forward, the hand back" % key)
		check(w["elbow"].z > w["hips"].z - r, "%s: the elbow back by the hips" % key)
		check(w["wrist"].z < w["chest"].z + r, "%s: the wrist at the front of the ribcage" % key)
		check(w["tip"].z > w["hips"].z - r * 0.5 and absf(w["tip"].x) < r * 1.3, "%s: the tip over the hips (out %.2f radii)" % [key, w["tip"].x / r])
		for j: String in ["elbow", "wrist"]:
			check(w[j].y > mid_y and w[j].y < mid_y + r * 1.0, "%s: the %s a little above the body's middle" % [key, j])
			check(absf(w[j].x) > r * 0.85 and absf(w[j].x) < r * 1.7, "%s: the %s against the flank (out %.2f, radius %.2f)" % [key, j, w[j].x, r])
		check(w["tip"].y < mid_y + r * 1.4, "%s: nothing sticks up (tip %.2f over the middle)" % [key, w["tip"].y - mid_y])
		var pleat := 0.0
		for t: String in ["trail_e", "trail_w", "trail_f"]:
			pleat = maxf(pleat, _segment_distance(w[t], w))
		check(pleat < r * 0.6, "%s: the membrane pleated (corners within %.2f of the bones)" % [key, pleat])
		var layers := _layers(model)
		note("fold_layers_%s" % key, layers)
		var worst := {"legs": INF, "body": INF, "low": INF}
		for gait: float in [3.0, 11.0]:
			model.animator.speed = gait
			for i in 90:
				model.animator.update(1.0 / 60.0)
				model.apply_pose()
				var lay := _layers(model)
				layers["gap"] = minf(layers["gap"], lay["gap"])
				layers["membrane_gap"] = minf(layers["membrane_gap"], lay["membrane_gap"])
				if lay["crossings"] > layers["crossings"]:
					layers["crossings"] = lay["crossings"]
					layers["where"] = lay["where"]
				var c := _wing_clearance(model)
				for k: String in ["legs", "body", "low"]:
					if c[k] < worst[k]:
						worst[k] = c[k]
						if k == "body":
							worst["body_at"] = c.get("body_at", "")
		note("fold_clear_%s" % key, worst)
		check(worst["legs"] > r * 0.3, "%s: the folded wing clear of the legs walking and galloping (%.2f m)" % [key, worst["legs"]])
		check(worst["body"] > 0.85, "%s: the folded wing does not go into the body (%.2f)" % [key, worst["body"]])
		check(layers["gap"] > r * 0.03, "%s: the folded bones lie in layers, apart (smallest gap %.3f m, standing, walking, galloping)" % [key, layers["gap"]])
		check(layers["membrane_gap"] > r * 0.03, "%s: no bone touches a membrane pleat it does not border (smallest gap %.3f m)" % [key, layers["membrane_gap"]])
		check(layers["crossings"] == 0, "%s: no bone or membrane pleat passes through another (%d crossings %s)" % [key, layers["crossings"], layers["where"]])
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
		check(r["seconds"] > 0.6 and r["seconds"] < 1.2, "%s: the wings take %.2f s to change" % [change["label"], r["seconds"]])
		var r_fire: float = defs["fire_adult"].body_radius
		check(r["gap"] > r_fire * 0.03 and r["membrane_gap"] > r_fire * 0.03 and r["crossings"] == 0,
				"%s: no wing part passes through another on the way (bone gap %.3f m, membrane gap %.3f m, %d crossings %s)" % [change["label"], r["gap"], r["membrane_gap"], r["crossings"], r["where"]])
		if change["label"] == "takeoff":
			check(r["in_order"], "takeoff: the shoulder opens before the elbow, the elbow before the finger")
		if change["label"] == "landing":
			check(r["in_order"], "landing: the finger folds first, the shoulder last")
	if is_headless():
		unfold_model.queue_free()
		return

	# Mid-unfold (taking off) and mid-fold (landed), from the side, above and
	# behind.
	for change: Array in [["unfold", DragonMode.AIR, [0.2, 0.45]], ["fold", DragonMode.GROUND, [0.45]]]:
		_pose(unfold_model, {} if change[0] == "unfold" else {"mode": DragonMode.AIR, "time": 2.0})
		unfold_model.animator.mode = change[1]
		var t_now := 0.0
		for at: float in change[2]:
			while t_now < at:
				unfold_model.animator.update(1.0 / 60.0)
				t_now += 1.0 / 60.0
			unfold_model.apply_pose()
			await _fold_shots(unfold_model, "fire_adult_%s_%dms" % [change[0], int(at * 1000.0)])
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
			if species.id == &"fire" and stage_id == &"adult":
				# Mid-stride, walking and galloping.
				_pose(model, poses["walk"])
				await _fold_shots(model, "fire_adult_walking")
				_pose(model, poses["run"])
				await _fold_shots(model, "fire_adult_galloping")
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


## The folded wings, near: from the side, above, behind and below.
func _fold_shots(model: DragonModel, label: String) -> void:
	var cam := camera()
	var r := model.def.body_radius
	var mid := _bone_at(model, &"hips").lerp(_bone_at(model, &"chest"), 0.5) + Vector3(0.0, r * 0.4, 0.0)
	# Near: the right wing from the side, both from above, behind and below.
	var views := {
		"side": Vector3(r * 4.5, r * 0.8, r * 0.5),
		"top": Vector3(r * 0.3, r * 5.5, r * 1.5),
		"back": Vector3(r * 1.2, r * 1.6, r * 6.5),
		"below": Vector3(r * 2.6, r * -2.6, r * 1.0),
	}
	for v: String in views:
		cam.position = mid + views[v]
		cam.aim_at(mid)
		await wait_frames(3)
		await screenshot("%s_fold_%s" % [label, v])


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
	var gap := INF
	var gap_at := 0.0
	var membrane := INF
	var crossings := 0
	var where := ""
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
		var lay := _layers(model)
		if lay["gap"] < gap:
			gap = lay["gap"]
			gap_at = seconds
		membrane = minf(membrane, lay["membrane_gap"])
		if lay["crossings"] > crossings:
			crossings = lay["crossings"]
			where = "%s at %.2f s" % [lay["where"], seconds]
	return {"biggest_step": snappedf(biggest, 0.001), "seconds": snappedf(seconds, 0.01), "in_order": in_order,
			"gap": snappedf(gap, 0.001), "gap_at_s": snappedf(gap_at, 0.01), "membrane_gap": snappedf(membrane, 0.001), "crossings": crossings, "where": where}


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
	out["chest"] = sk.get_bone_global_pose(sk.find_bone("chest")).origin
	for t: String in ["trail_e", "trail_w", "trail_f"]:
		out[t] = sk.get_bone_global_pose(sk.find_bone("wing_%s_%s" % [tag, t])).origin
	return out


## Both wings' layering as posed now (WingFold.clearance): the smaller gap
## between bones and the larger number of crossings of the two wings.
func _layers(model: DragonModel) -> Dictionary:
	var sk := model.skeleton
	var rig := model.rig
	var r := model.def.body_radius
	var radii: Array[float] = []
	for k in WingFold.BONE_RADII:
		radii.append(k * r * model.animator.wing_scale)
	var out := {"gap": INF, "membrane_gap": INF, "crossings": 0, "where": ""}
	for tag: String in ["l", "r"]:
		var side := -1.0 if tag == "l" else 1.0
		var w := _wing_points(model, tag)
		var hips_pose := sk.get_bone_global_pose(sk.find_bone("hips"))
		var hips_rest := rig.position_of(&"hips")
		w["body_edge"] = hips_pose * (Vector3(side * r * 0.6, hips_rest.y + r * 0.5, hips_rest.z) - hips_rest)
		var c := WingFold.clearance(w, radii)
		out["gap"] = minf(out["gap"], c["gap"])
		out["membrane_gap"] = minf(out["membrane_gap"], c["membrane_gap"])
		if c["crossings"] > out["crossings"]:
			out["crossings"] = c["crossings"]
			out["where"] = str(c["where"])
	return out


## How far `p` is from the nearest of the wing's three bones.
func _segment_distance(p: Vector3, w: Dictionary) -> float:
	var best := INF
	for seg: Array in [["shoulder", "elbow"], ["elbow", "wrist"], ["wrist", "tip"]]:
		var a: Vector3 = w[seg[0]]
		var b: Vector3 = w[seg[1]]
		var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a.lerp(b, t)))
	return best


## For both folded wings as posed now: the nearest any point of a wing (along
## its bones from the arm's middle out, and its membrane corners) comes to a
## leg's thigh or shin less their thickness ("legs", m), the deepest its
## bones reach into the body's cross-section ("body": 1 = on the skin, below
## 1 inside; the membrane corners tuck in and do not count), and how low it
## hangs under the body's middle ("low", m).
func _wing_clearance(model: DragonModel) -> Dictionary:
	var sk := model.skeleton
	var r := model.def.body_radius
	var out := {"legs": INF, "body": INF, "low": INF}
	var legs: Array[Vector3] = []
	for leg in DragonRig.LEGS:
		var top := sk.get_bone_global_pose(sk.find_bone("leg_%s_upper" % leg)).origin
		var knee := sk.get_bone_global_pose(sk.find_bone("leg_%s_lower" % leg)).origin
		var ankle := sk.get_bone_global_pose(sk.find_bone("leg_%s_foot" % leg)).origin
		for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			legs.append(top.lerp(knee, t))
			legs.append(knee.lerp(ankle, t))
	for tag: String in ["l", "r"]:
		var w := _wing_points(model, tag)
		# The membrane's corners tuck into the flank (hidden): they count for
		# the legs, not for the body.
		var corners: Array[Vector3] = [w["trail_e"], w["trail_w"], w["trail_f"]]
		var pts: Array[Vector3] = []
		for t: float in [0.6, 0.8, 1.0]:
			pts.append((w["shoulder"] as Vector3).lerp(w["elbow"], t))
		for t: float in [0.25, 0.5, 0.75, 1.0]:
			pts.append((w["elbow"] as Vector3).lerp(w["wrist"], t))
			pts.append((w["wrist"] as Vector3).lerp(w["tip"], t))
		var hips: Vector3 = w["hips"]
		var chest: Vector3 = w["chest"]
		for p in pts + corners:
			for q in legs:
				# Less the legs' own thickness (thigh 0.46, shin 0.3 body radii).
				out["legs"] = minf(out["legs"], p.distance_to(q) - r * 0.4)
			var along := clampf((p.z - chest.z) / (hips.z - chest.z), 0.0, 1.0)
			var centre := chest.lerp(hips, along)
			if p.z > chest.z - r and p.z < hips.z + r and not p in corners:
				var e := Vector2(p.x / (r * 1.05), (p.y - centre.y) / r).length()
				if e < out["body"]:
					out["body"] = e
					out["body_at"] = "%d of %d at %s" % [pts.find(p), pts.size(), ((p - centre) / r).snappedf(0.01)]
			out["low"] = minf(out["low"], p.y - hips.y)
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
