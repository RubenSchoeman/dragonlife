class_name DragonModel
extends Node3D
## The visible dragon: a Skeleton3D and one skinned mesh built in code from a
## DragonDef. Client only. See docs/design/dragon.md.

var def: DragonDef
var rig: DragonRig
var skeleton: Skeleton3D
var mesh_instance: MeshInstance3D
## Turns and bobs the whole body (pitch, bank); sits at hip height.
var pivot: Node3D
## Set its state fields; the model applies its output every frame.
var animator: DragonAnimator
## Streaks off the wing tips in fast flight and tight turns.
var streaks: WingStreaks
## The eyes, drawn apart from the body so they can glow in the dark.
var eyes: MeshInstance3D
var _eye_material: StandardMaterial3D

var _bone_index := {}
## Parts torn off (a dead dragon), kept for a rebuild.
var _missing := {}

## Every DragonModel is in this group (console `scales` rebuilds them).
const GROUP := &"dragon_models"


func _init(p_def: DragonDef = null) -> void:
	def = p_def if p_def != null else DragonDef.new()
	rig = DragonRig.new(def)
	animator = DragonAnimator.new(def)


func _ready() -> void:
	add_to_group(GROUP)
	pivot = Node3D.new()
	pivot.name = "Pivot"
	pivot.position = Vector3(0.0, def.leg_length, 0.0)
	add_child(pivot)

	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	skeleton.position = -pivot.position
	for i in rig.bone_count():
		skeleton.add_bone(rig.names[i])
	for i in rig.bone_count():
		skeleton.set_bone_parent(i, rig.parents[i])
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, rig.local_position(i)))
	skeleton.reset_bone_poses()
	pivot.add_child(skeleton)

	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.85
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = DragonMeshBuilder.build(rig, def)
	mesh_instance.material_override = material
	mesh_instance.skin = skeleton.create_skin_from_rest_transforms()
	skeleton.add_child(mesh_instance)
	mesh_instance.skeleton = mesh_instance.get_path_to(skeleton)
	# The skinned mesh moves outside its rest bounds (wings, tail).
	mesh_instance.extra_cull_margin = def.wing_length

	# The eyes glow in the dark (emission only: they light nothing round them).
	_eye_material = StandardMaterial3D.new()
	_eye_material.vertex_color_use_as_albedo = true
	_eye_material.vertex_color_is_srgb = true
	_eye_material.roughness = 0.4
	_eye_material.emission_enabled = true
	_eye_material.emission = def.glow_color
	_eye_material.emission_energy_multiplier = 0.0
	eyes = MeshInstance3D.new()
	eyes.name = "Eyes"
	eyes.mesh = DragonMeshBuilder.build_eyes(rig, def)
	eyes.material_override = _eye_material
	eyes.skin = mesh_instance.skin
	eyes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skeleton.add_child(eyes)
	eyes.skeleton = eyes.get_path_to(skeleton)
	eyes.extra_cull_margin = def.wing_length

	streaks = WingStreaks.new(self)
	add_child(streaks)


## How far from the jaw bone to the tip of the head something held sits
## (part of the way), and how far under the jaw line (m at adult size).
const HOLD_ALONG := 0.55
const HOLD_DROP := 0.04
## The first-person eye: on the nose, this share of the way from the head
## bone to the snout tip, this many body radii up (just over the snout's top),
## so little of the head is in front of it to clip into.
const EYE_ALONG := 0.9
const EYE_UP := 0.4


## The frame of the mouth, as drawn this frame: at the bite between the jaws,
## turned with the jaw bone (so with the head, neck and body). Forward is -Z
## along the snout, up is +Y. For carried items and held animals.
func mouth_transform() -> Transform3D:
	var jaw := rig.index(&"jaw")
	var tip: Vector3 = rig.points[&"head_tip"]
	var offset := (tip - rig.position_of(&"jaw")) * HOLD_ALONG
	offset.y -= HOLD_DROP * def.model_scale
	var pose := skeleton.get_bone_global_pose(jaw)
	return skeleton.get_global_transform_interpolated() * pose * Transform3D(Basis.IDENTITY, offset)


## Where the first-person camera sits, as drawn this frame: on the nose,
## carried by the head bone (so with the neck's
## turn, the body's bob and pitch).
func eye_position() -> Vector3:
	var head := rig.index(&"head")
	var tip: Vector3 = rig.points[&"head_tip"]
	var offset := (tip - rig.position_of(&"head")) * EYE_ALONG + Vector3.UP * def.body_radius * EYE_UP
	var pose := skeleton.get_bone_global_pose(head)
	return skeleton.get_global_transform_interpolated() * pose * offset


## The neck's base (the first neck bone), as drawn this frame.
func neck_base() -> Vector3:
	return skeleton.get_global_transform_interpolated() * skeleton.get_bone_global_pose(rig.index(&"neck1")).origin


## The tip of the snout, as drawn this frame (with the head bone).
func snout_tip() -> Vector3:
	var head := rig.index(&"head")
	var offset: Vector3 = rig.points[&"head_tip"] - rig.position_of(&"head")
	return skeleton.get_global_transform_interpolated() * skeleton.get_bone_global_pose(head) * offset


## How brightly the eyes glow (0..1; DragonEyes sets it from the dark).
func set_eye_glow(amount: float) -> void:
	if _eye_material != null:
		_eye_material.emission_energy_multiplier = NightVisionRules.EYE_GLOW * amount


## Draws the body without the parts torn off it (a dead dragon): shape ->
## how many are gone (PartRules.missing).
func show_missing(missing: Dictionary) -> void:
	_missing = missing
	rebuild()


## Builds the mesh again (after `DragonMeshBuilder.scales_enabled` changed).
func rebuild() -> void:
	mesh_instance.mesh = DragonMeshBuilder.build(rig, def, _missing)


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"dragon_pose", t)


func _do_process(delta: float) -> void:
	animator.update(delta)
	apply_pose()
	streaks.advance(delta)


## Copies the animator's output to the skeleton and the body pivot.
func apply_pose() -> void:
	for bone: StringName in animator.rotations:
		if not _bone_index.has(bone):
			_bone_index[bone] = rig.index(bone)
		skeleton.set_bone_pose_rotation(_bone_index[bone], animator.rotations[bone])
	for bone: StringName in animator.positions:
		if not _bone_index.has(bone):
			_bone_index[bone] = rig.index(bone)
		skeleton.set_bone_pose_position(_bone_index[bone], animator.positions[bone])
	var wing_scale := Vector3.ONE * animator.wing_scale
	skeleton.set_bone_pose_scale(_bone_index[&"wing_l_arm"], wing_scale)
	skeleton.set_bone_pose_scale(_bone_index[&"wing_r_arm"], wing_scale)
	pivot.basis = animator.pose_basis()
	pivot.position = Vector3(animator.body_shift.x, def.leg_length + animator.body_bob + animator.body_shift.y, animator.body_shift.z)
