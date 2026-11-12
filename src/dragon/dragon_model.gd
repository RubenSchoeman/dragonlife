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


func _init(p_def: DragonDef = null) -> void:
	def = p_def if p_def != null else DragonDef.new()
	rig = DragonRig.new(def)


func _ready() -> void:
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


## Sets one bone's rotation (relative to its rest pose).
func set_bone_rotation(bone: StringName, rotation_quat: Quaternion) -> void:
	var i := rig.index(bone)
	if i >= 0:
		skeleton.set_bone_pose_rotation(i, rotation_quat)
