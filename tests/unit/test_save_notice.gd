extends GutTest
## The pause menu's "last saved" line and the HUD's fading "Saved" line.


func test_saved_ago() -> void:
	assert_eq(PauseMenu.saved_ago(-1, 5000), "Not saved since the game started")
	assert_eq(PauseMenu.saved_ago(1000, 1000), "Saved just now")
	assert_eq(PauseMenu.saved_ago(0, 29_000), "Saved just now")
	assert_eq(PauseMenu.saved_ago(0, 45_000), "Last saved a minute ago")
	assert_eq(PauseMenu.saved_ago(0, 180_000), "Last saved 3 min ago")
	assert_eq(PauseMenu.saved_ago(0, 610_000), "Last saved 10 min ago")


func test_saved_alpha() -> void:
	assert_eq(Hud.saved_alpha(-1, 0), 0.0, "never saved: nothing shown")
	assert_eq(Hud.saved_alpha(1000, 1000), 1.0, "right after a save: fully shown")
	assert_eq(Hud.saved_alpha(0, 1000), 1.0, "still full in the first half")
	assert_almost_eq(Hud.saved_alpha(0, 1875), 0.5, 0.01, "fading in the second half")
	assert_eq(Hud.saved_alpha(0, 2500), 0.0, "gone after 2.5 s")
	assert_eq(Hud.saved_alpha(5000, 1000), 0.0, "a clock that went back shows nothing")
