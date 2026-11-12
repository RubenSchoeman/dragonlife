class_name World
extends Node3D
## The game world for one seed: voxel terrain plus (on clients) its visuals.
## Create with `World.new(seed)` and add to the tree. See docs/design/world.md.

const TERRAIN_SHADER := preload("res://src/world/shaders/terrain.gdshader")

var world_seed := 1
## How far terrain is loaded and drawn around each viewer, in metres.
var view_distance := 2048
var shape: TerrainShape
var terrain: VoxelLodTerrain


func _init(p_seed: int = 1) -> void:
	world_seed = p_seed
	shape = TerrainShape.new(world_seed)


func _ready() -> void:
	terrain = VoxelLodTerrain.new()
	terrain.name = "Terrain"
	terrain.generator = TerrainGraphBuilder.build(shape)
	terrain.mesher = VoxelMesherTransvoxel.new()
	terrain.view_distance = view_distance
	terrain.lod_count = 7
	terrain.lod_distance = 64.0
	terrain.mesh_block_size = 32
	terrain.generate_collisions = true
	if has_visuals():
		var material := ShaderMaterial.new()
		material.shader = TERRAIN_SHADER
		terrain.material = material
	add_child(terrain)


## False on a headless (dedicated server) run: skip everything that only draws.
static func has_visuals() -> bool:
	return DisplayServer.get_name() != "headless"


## Makes terrain load around `node`. The server needs one (with collisions) at
## every player and wherever AI must collide or dig.
func add_viewer(node: Node3D, collisions: bool = true) -> VoxelViewer:
	var viewer := VoxelViewer.new()
	viewer.view_distance = view_distance
	viewer.requires_collisions = collisions
	viewer.requires_visuals = has_visuals()
	node.add_child(viewer)
	return viewer


## Height of the loaded, collidable ground at (x, z), including digging and
## caves open to the sky. NAN if nothing is loaded there yet.
func loaded_ground_height(x: float, z: float) -> float:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 2000.0, z), Vector3(x, -2000.0, z), terrain.collision_layer)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var pos: Vector3 = hit["position"]
	return pos.y


## True when voxels in the box around `center` are loaded and can be read or edited.
func is_area_loaded(center: Vector3, half_size: float) -> bool:
	var box := AABB(center - Vector3.ONE * half_size, Vector3.ONE * half_size * 2.0)
	return terrain.get_voxel_tool().is_area_editable(box)


## Raw voxel value at a loaded position: negative = solid, positive = air.
func voxel_sdf(pos: Vector3) -> float:
	var tool := terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_SDF
	return tool.get_voxel_f(Vector3i(pos.floor()))
