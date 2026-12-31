extends Scenario
## Trial: a picture of far leafy trees over the full world, to look for stray
## pixels (tools/screenshot.sh spikes/leafy_pixels). Needs the full world: the
## fault shows on thousands of trees a pixel or two wide.


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var o := GameOptions.active().copy()
	o.view_distance = 1.5
	o.tree_distance = 3072
	o.leaf_distance = 3072
	o.quality = "high"
	get_tree().root.msaa_3d = o.msaa()
	world().use_options(o)
	DebugConsole.execute("weather clear now")
	DebugConsole.execute("time 10")
	var cam := camera()
	cam.global_position = Vector3(-60.0, 75.0, 60.0)
	cam.look_at(Vector3(-260.0, 25.0, -60.0))
	await wait_seconds(3.0)
	var t0 := Time.get_ticks_msec()
	while not world().flora_layer.is_settled() and Time.get_ticks_msec() - t0 < 60000:
		await wait_frames(5)
	var stray := 0
	for shot in 6:
		await wait_seconds(0.2)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		for y in range(image.get_height() / 3, image.get_height() * 2 / 3):
			for x in range(1, image.get_width() - 1):
				var c := image.get_pixel(x, y)
				if c.r < 0.02 and c.g < 0.12 and image.get_pixel(x - 1, y).g > 0.3 and image.get_pixel(x + 1, y).g > 0.3:
					stray += 1
	note("stray_dark_pixels", stray)
	await screenshot("far")
	check(stray == 0, "no stray dark pixels (%d in 6 pictures)" % stray)
