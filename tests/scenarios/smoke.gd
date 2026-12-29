extends Scenario
## Checks that the project boots, autoloads work and the voxel add-on is loaded.
const TAGS := ["world"]


func run() -> void:
	await wait_frames(10)
	check(get_tree().current_scene != null, "Main scene should be loaded")
	check(get_tree().current_scene.has_node("World"), "Main scene should contain World")
	check(DebugConsole.execute("help").contains("quit"), "Debug console help should list commands")
	check(ClassDB.class_exists("VoxelLodTerrain"), "Voxel add-on should be loaded (VoxelLodTerrain)")
	note("renderer", RenderingServer.get_current_rendering_method())
	note("headless", is_headless())
	await screenshot("main")
