extends Scenario
## Phase 0 spike (d): dig-op replication. Both peers generate the same terrain
## from the seed; the server digs and sends only the operation (centre, radius).
## Run with spikes/run_netdig.sh (one headless server + one headless client).

const PORT := 24565
const DIG_RADIUS := 5.0

var terrain: VoxelLodTerrain
var tool: VoxelTool
var role := "server"
var _client_report := {}
var _dig_op := {}


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	role = Cmdline.user_args().get("role", "server")
	get_tree().current_scene.queue_free()
	_build_terrain()

	var peer := ENetMultiplayerPeer.new()
	if role == "server":
		check(peer.create_server(PORT, 4) == OK, "Server should start")
		multiplayer.multiplayer_peer = peer
		await _run_server()
	else:
		check(peer.create_client("127.0.0.1", PORT) == OK, "Client should start")
		multiplayer.multiplayer_peer = peer
		await _run_client()


func _run_server() -> void:
	var ground := await _wait_ground()
	check(ground != Vector3.INF, "Server terrain should load")
	while multiplayer.get_peers().is_empty():
		await get_tree().process_frame
	await wait_seconds(1.0)
	var probe := Vector3i(ground - Vector3(0.0, 2.0, 0.0))
	var before: float = tool.get_voxel_f(probe)
	tool.do_sphere(ground, DIG_RADIUS)
	var after: float = tool.get_voxel_f(probe)
	apply_dig.rpc(ground, DIG_RADIUS, probe)
	while _client_report.is_empty():
		await get_tree().process_frame
	note("server_before", before)
	note("server_after", after)
	note("client_before", _client_report["before"])
	note("client_after", _client_report["after"])
	note("op_bytes_estimate", var_to_bytes([ground, DIG_RADIUS]).size())
	check(before < 0.0 and after > 0.0, "Server voxel should become air")
	check(is_equal_approx(before, _client_report["before"]), "Generated terrain should match on both peers")
	check(is_equal_approx(after, _client_report["after"]), "Edited terrain should match on both peers")
	await wait_seconds(0.5)


func _run_client() -> void:
	var ground := await _wait_ground()
	check(ground != Vector3.INF, "Client terrain should load")
	while _dig_op.is_empty():
		await get_tree().process_frame
	var probe: Vector3i = _dig_op["probe"]
	var before: float = tool.get_voxel_f(probe)
	tool.do_sphere(_dig_op["center"], _dig_op["radius"])
	var after: float = tool.get_voxel_f(probe)
	check(before < 0.0 and after > 0.0, "Client voxel should become air")
	note("client_before", before)
	note("client_after", after)
	report.rpc_id(1, before, after)
	await wait_seconds(0.5)


@rpc("authority", "call_remote", "reliable")
func apply_dig(center: Vector3, radius: float, probe: Vector3i) -> void:
	_dig_op = {"center": center, "radius": radius, "probe": probe}


@rpc("any_peer", "call_remote", "reliable")
func report(before: float, after: float) -> void:
	_client_report = {"before": before, "after": after}


func _build_terrain() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 1234
	noise.frequency = 0.003
	var generator := VoxelGeneratorNoise.new()
	generator.noise = noise
	generator.height_start = -150.0
	generator.height_range = 500.0
	terrain = VoxelLodTerrain.new()
	terrain.generator = generator
	terrain.mesher = VoxelMesherTransvoxel.new()
	terrain.view_distance = 256
	terrain.lod_count = 4
	terrain.generate_collisions = true
	add_child(terrain)
	var viewer := VoxelViewer.new()
	viewer.view_distance = 256
	viewer.requires_collisions = true
	viewer.position = Vector3(0.0, 40.0, 0.0)
	viewer.name = "Viewer"
	add_child(viewer)
	tool = terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_SDF
	tool.mode = VoxelTool.MODE_REMOVE


func _wait_ground() -> Vector3:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		var q := PhysicsRayQueryParameters3D.create(Vector3(0.0, 2000.0, 0.0), Vector3(0.0, -2000.0, 0.0))
		var hit := terrain.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			# Edits only work in loaded data, i.e. near a viewer.
			var ground: Vector3 = hit["position"]
			($Viewer as Node3D).position = ground
			var box := AABB(ground - Vector3.ONE * 8.0, Vector3.ONE * 16.0)
			while not tool.is_area_editable(box) and Time.get_ticks_msec() < deadline:
				await get_tree().physics_frame
			return ground
	return Vector3.INF
