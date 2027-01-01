extends GutTest
## ScentRules (moods), ScentService's wire format and ScentCompass's
## geometry. See docs/design/scent_compass.md.

const SIZE := Vector2(1920.0, 1080.0)
const S := AggressionRules.Stance
const M := ScentRules.Mood


func test_moods() -> void:
	assert_eq(ScentRules.wild_mood(true, false, false, S.WARN, true), M.HOSTILE, "A fight beats interest")
	assert_eq(ScentRules.wild_mood(false, false, false, S.ATTACK, true), M.HOSTILE)
	assert_eq(ScentRules.wild_mood(false, false, true, S.WARN, true), M.INTERESTED)
	assert_eq(ScentRules.wild_mood(false, false, false, S.WARN, true), M.INTERESTED)
	assert_eq(ScentRules.wild_mood(false, false, false, S.WARN, false), M.WARY)
	assert_eq(ScentRules.wild_mood(false, false, false, S.FLEE, false), M.AFRAID)
	assert_eq(ScentRules.wild_mood(false, false, false, S.IGNORE, false), M.CALM)
	assert_eq(ScentCompass.COLORS.size(), M.size(), "A colour for each mood")
	assert_eq(ScentRules.MOOD_NAMES.size(), M.size())


func test_wire() -> void:
	var service := ScentService.new()
	service.receive(ScentService.pack({12: M.HOSTILE, 5: M.PLAYER}, [Vector3i(-1500, 20, M.WARY)], 300.0))
	assert_eq(service.lairs, [Vector3i(-1500, 20, M.WARY)] as Array[Vector3i])
	assert_eq(service.smelled, {5: M.PLAYER, 12: M.HOSTILE})
	assert_eq(service.reach, 300.0)


func test_directions() -> void:
	assert_almost_eq(ScentCompass.bearing(Vector3.FORWARD), 0.0, 0.001, "North is -Z")
	assert_almost_eq(ScentCompass.bearing(Vector3.RIGHT), PI * 0.5, 0.001, "East is +X")
	assert_almost_eq(float(ScentCompass.place(PI * 0.25, 0.0)[0]), 0.5, 0.001, "Right of the view")
	assert_almost_eq(float(ScentCompass.place(0.0, PI * 0.25)[0]), -0.5, 0.001)
	var back := ScentCompass.place(PI * 0.9, 0.0)
	assert_eq(back, [1.0, true], "Behind: at the nearer end")


func test_further_is_flatter() -> void:
	var near := ScentCompass.marker_size(20.0, 300.0)
	var far := ScentCompass.marker_size(280.0, 300.0)
	assert_gt(near.y, far.y * 3.0)
	assert_lt(near.x, far.x)
	# Over the whole range a marker keeps growing visibly as you come nearer.
	var last := 0.0
	for d: float in [800.0, 500.0, 300.0, 150.0, 30.0]:
		var h := ScentCompass.marker_size(d, ScentRules.RANGE).y
		assert_gt(h, last + 0.2)
		last = h


func test_arch_is_open_at_the_bottom() -> void:
	var pts := ScentCompass.arch(0.0, Vector2(13.0, 40.0), SIZE, 1.0)
	var middle := pts[pts.size() / 2]
	assert_lt(middle.y, pts[0].y)
	assert_almost_eq(pts[0].y, pts[pts.size() - 1].y, 0.001)
	assert_gt(middle.y, 0.0, "On the screen")
