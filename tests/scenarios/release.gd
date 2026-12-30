extends Scenario
## Phase 13 task 7: the release build's smoke test, run on the exported
## Linux build by tools/export.sh (and by check.sh like any scenario): the
## content is all there, the voxel add-on's library loads, terrain is made
## under the dragon, it walks, and a sound bakes. (The server half — saving,
## answering a bot — is tests/release/bot.gd.)

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	note("version", ProjectSettings.get_setting("application/config/version", ""))
	note("exported", OS.has_feature("template"))
	note("release", OS.has_feature("release"))
	for kind: String in ContentRegistry.KINDS:
		var n := ContentRegistry.all(kind).size()
		note("content_" + kind, n)
		check(n > 0, "The %s are in the build (%d)" % [kind, n])
	check(ContentRegistry.all("dragons").size() >= 4, "Every dragon type is in the build")
	var wiki := WikiPages.new().files().size()
	note("wiki_pages", wiki)
	check(wiki > 10 and WikiMarkdown.title(WikiPages.new().text(WikiPages.HOME)) != "", "The player wiki is in the build (%d pages)" % wiki)
	check(ClassDB.class_exists(&"VoxelLodTerrain"), "The voxel add-on's library is loaded")
	var d := dragon()
	check(d != null, "The game starts with a dragon")
	if d == null:
		return
	check(await wait_for_landing(60.0), "Terrain is made under the dragon and it lands")
	var start := d.global_position
	d.input.look_yaw = d.motion.yaw
	d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(2.0)
	d.input.move = Vector2.ZERO
	var walked := Vector2(d.global_position.x - start.x, d.global_position.z - start.z).length()
	note("walked_m", walked)
	check(walked > 3.0, "It walks (%.1f m in 2 s)" % walked)
	check(SoundBank.stream(&"footstep") is AudioStreamWAV, "A sound is made from its recipe")
