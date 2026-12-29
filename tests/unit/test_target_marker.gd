extends GutTest
## TargetMarker.wanted: what glows, and how (owner play-test 2026-12-29).


func test_hover_and_target() -> void:
	assert_eq(TargetMarker.wanted(&"", 0, &"", 0), {}, "nothing near the dot, no target")
	var deer := Targeting._key(Targeting.CREATURE, 5)
	var wolf := Targeting._key(Targeting.CREATURE, 7)
	assert_eq(TargetMarker.wanted(&"", 0, Targeting.CREATURE, 5), {deer: TargetMarker.HOVER}, "what R would pick glows softly")
	assert_eq(TargetMarker.wanted(Targeting.CREATURE, 5, &"", 0), {deer: TargetMarker.TARGET}, "the target stays lit")
	assert_eq(TargetMarker.wanted(Targeting.CREATURE, 5, Targeting.CREATURE, 7), {deer: TargetMarker.TARGET, wolf: TargetMarker.HOVER}, "the next one too")
	assert_eq(TargetMarker.wanted(Targeting.CREATURE, 5, Targeting.CREATURE, 5), {deer: TargetMarker.TARGET}, "the target over the hover")


func test_materials_are_shared_and_brighter_on_the_target() -> void:
	var hover := TargetMarker.material_for(false, TargetMarker.HOVER)
	assert_eq(TargetMarker.material_for(false, TargetMarker.HOVER), hover, "shared")
	assert_ne(TargetMarker.material_for(true, TargetMarker.HOVER), hover, "dragons apart")
	assert_gt(float(TargetMarker.material_for(false, TargetMarker.TARGET).get_shader_parameter("strength")), float(hover.get_shader_parameter("strength")))
