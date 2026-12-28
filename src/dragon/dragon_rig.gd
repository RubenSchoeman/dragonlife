class_name DragonRig
extends RefCounted
## The dragon's bones, placed from a DragonDef. Plain data, no nodes.
## Model space: origin on the ground under the body centre, forward is -Z,
## left is -X. Every bone rests with no rotation, so a pose rotation is a
## rotation around the model's own X (pitch), Y (yaw) or Z (roll) axis.

const LEGS: Array[StringName] = [&"fl", &"fr", &"hl", &"hr"]
const NECK_BONES := 3
const TAIL_BONES := 5
## Each tail segment's droop below the line straight back (rad), hips to tip.
const TAIL_ANGLES := [0.2, 0.3, 0.22, 0.1, 0.0]

var names: Array[StringName] = []
var parents := PackedInt32Array()
## Rest position of each bone in model space.
var positions := PackedVector3Array()
## Extra model-space points the mesh needs (tips and toes), by name.
var points := {}

var _index := {}


func _init(def: DragonDef) -> void:
	var h := def.leg_length
	# The fixed offsets below are an adult's; a young dragon's shrink.
	var k := def.model_scale
	var hl := def.body_length * 0.5
	_add(&"root", &"", Vector3.ZERO)
	_add(&"hips", &"root", Vector3(0.0, h, hl * 0.75))
	_add(&"chest", &"hips", Vector3(0.0, h + 0.1 * k, -hl * 0.75))

	# Neck: rises in a curve from the chest to the head.
	var seg := def.neck_length / NECK_BONES
	var p := Vector3(0.0, h + 0.3 * k, -hl - 0.15 * k)
	var parent := &"chest"
	var neck_angles := [0.6, 0.85, 0.65]
	for i in NECK_BONES:
		var bone := StringName("neck%d" % (i + 1))
		_add(bone, parent, p)
		p += Vector3(0.0, sin(neck_angles[i]), -cos(neck_angles[i])) * seg
		parent = bone
	_add(&"head", parent, p)
	_add(&"jaw", &"head", p + Vector3(0.0, -0.14 * k, -def.head_length * 0.2))
	points[&"head_tip"] = p + Vector3(0.0, -0.22 * k, -def.head_length)

	# Tail: droops from the hips, levelling out toward the tip.
	seg = def.tail_length / TAIL_BONES
	p = Vector3(0.0, h - 0.05 * k, hl + 0.25 * k)
	parent = &"hips"
	for i in TAIL_BONES:
		var bone := StringName("tail%d" % (i + 1))
		_add(bone, parent, p)
		p += Vector3(0.0, -sin(TAIL_ANGLES[i]), cos(TAIL_ANGLES[i])) * seg
		parent = bone
	points[&"tail_tip"] = p

	for side: float in [-1.0, 1.0]:
		var tag := "l" if side < 0.0 else "r"
		# Wing: upper arm, forearm, hand (the long finger). Rests spread out.
		var shoulder := Vector3(side * def.body_radius * 0.7, h + def.body_radius * 0.85, -hl * 0.55)
		var elbow := shoulder + Vector3(side, 0.1, -0.22).normalized() * def.wing_length * 0.27
		var wrist := elbow + Vector3(side, 0.02, -0.08).normalized() * def.wing_length * 0.33
		var tip := wrist + Vector3(side, -0.04, 0.4).normalized() * def.wing_length * 0.4
		_add(StringName("wing_%s_arm" % tag), &"chest", shoulder)
		_add(StringName("wing_%s_fore" % tag), StringName("wing_%s_arm" % tag), elbow)
		_add(StringName("wing_%s_hand" % tag), StringName("wing_%s_fore" % tag), wrist)
		points[StringName("wing_%s_tip" % tag)] = tip
		# The membrane's trailing corners behind the elbow, wrist and finger:
		# bones of their own (children of arm, forearm, hand), so a folding
		# wing can draw them in towards its bones and the membrane pleats.
		var chord := def.wing_length * 0.36
		_add(StringName("wing_%s_trail_e" % tag), StringName("wing_%s_arm" % tag),
				elbow + Vector3(-side * 0.1, -0.05, 0.0) * k + Vector3(0.0, 0.0, chord * 0.95))
		_add(StringName("wing_%s_trail_w" % tag), StringName("wing_%s_fore" % tag),
				wrist + Vector3(side * 0.1, -0.05, 0.0) * k + Vector3(0.0, 0.0, chord))
		_add(StringName("wing_%s_trail_f" % tag), StringName("wing_%s_hand" % tag),
				wrist.lerp(tip, 0.55) + Vector3(side * 0.2, -0.05, 0.0) * k + Vector3(0.0, 0.0, chord * 0.75))

		# Legs: upper, lower, foot. Front elbows point back, hind knees forward.
		for front: bool in [true, false]:
			var leg := ("f" if front else "h") + tag
			var z := -hl * 0.7 if front else hl * 0.75
			var top := Vector3(side * def.body_radius * 0.85, h * 0.85, z)
			var knee := Vector3(side * def.body_radius * 0.95, h * 0.47, z + (0.22 if front else -0.3) * k)
			var ankle := Vector3(side * def.body_radius * 0.95, h * 0.1, z + (0.0 if front else 0.18) * k)
			_add(StringName("leg_%s_upper" % leg), &"chest" if front else &"hips", top)
			_add(StringName("leg_%s_lower" % leg), StringName("leg_%s_upper" % leg), knee)
			_add(StringName("leg_%s_foot" % leg), StringName("leg_%s_lower" % leg), ankle)
			points[StringName("leg_%s_toe" % leg)] = Vector3(ankle.x, 0.03 * k, ankle.z - 0.45 * k)


func bone_count() -> int:
	return names.size()


## Index of a bone, or -1.
func index(bone: StringName) -> int:
	return _index.get(bone, -1)


## Rest position of a bone in model space.
func position_of(bone: StringName) -> Vector3:
	return positions[_index[bone]]


## Rest position of bone `i` relative to its parent.
func local_position(i: int) -> Vector3:
	return positions[i] if parents[i] < 0 else positions[i] - positions[parents[i]]


func _add(bone: StringName, parent: StringName, pos: Vector3) -> void:
	_index[bone] = names.size()
	names.append(bone)
	parents.append(_index.get(parent, -1))
	positions.append(pos)
