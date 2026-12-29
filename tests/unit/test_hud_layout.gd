extends GutTest
## The RPG HUD's plain parts (docs/design/rpg_hud.md): HudLayout,
## ActionCooldowns, StatusRow, HudKeys.


func test_layout_fits_and_is_centred() -> void:
	for size: Vector2 in [Vector2(1920, 1080), Vector2(1280, 720), Vector2(800, 600), Vector2(3840, 2160)]:
		var l := HudLayout.compute(size)
		var b := l.bounds()
		assert_true(Rect2(Vector2.ZERO, size).encloses(b), "%s: inside the screen (%s)" % [size, b])
		assert_almost_eq(l.bar.get_center().x, size.x * 0.5, 0.5, "%s: the bar is centred" % size)
		assert_gt(l.ability_centre.x, (l.slots[&"gust"] as Rect2).end.x, "%s: the ability between gust and dig" % size)
		assert_lt(l.ability_centre.x, (l.slots[&"dig"] as Rect2).position.x, "%s: the ability between gust and dig" % size)
		assert_lt(l.health.end.y, l.stamina.position.y + 0.01, "health over stamina")
		assert_lt(l.stamina.end.y, l.ability_centre.y - l.ability_radius + 0.01, "stamina over the bar")
		assert_lt(l.chip_y + l.chip_radius, l.health.position.y, "chips over health")
		assert_gt(l.xp.position.y, (l.slots[&"bite"] as Rect2).end.y, "XP under the slots")
		assert_lt(l.food.end.x, l.bar.position.x, "food left of the bar")
		assert_gt(l.water.position.x, l.bar.end.x, "water right of the bar")


func test_slots_do_not_overlap() -> void:
	var l := HudLayout.compute(Vector2(1920, 1080))
	var rects: Array[Rect2] = []
	for name: StringName in [&"bite", &"claw", &"tail", &"gust", &"dig", &"display", &"night"]:
		rects.append(l.slots[name])
	var circle := Rect2(l.ability_centre - Vector2.ONE * l.ability_radius, Vector2.ONE * l.ability_radius * 2.0)
	for i in rects.size():
		assert_false(rects[i].intersects(circle), "slot %d clear of the circle" % i)
		for j in range(i + 1, rects.size()):
			assert_false(rects[i].intersects(rects[j]), "slots %d and %d apart" % [i, j])
	assert_lt((l.slots[&"bite"] as Rect2).position.x, (l.slots[&"claw"] as Rect2).position.x, "bite then claw")
	assert_lt((l.slots[&"claw"] as Rect2).end.x, (l.slots[&"tail"] as Rect2).position.x, "claw then tail")
	assert_lt((l.slots[&"tail"] as Rect2).end.x, (l.slots[&"gust"] as Rect2).position.x, "tail then gust")
	assert_lt((l.slots[&"gust"] as Rect2).end.x, l.ability_centre.x, "gust left of the ability")
	assert_gt((l.slots[&"dig"] as Rect2).position.x, l.ability_centre.x, "dig right of it")


func test_scale_follows_height() -> void:
	assert_eq(HudLayout.scale_for(Vector2(1920, 1080)), 1.0)
	assert_eq(HudLayout.scale_for(Vector2(800, 400)), HudLayout.MIN_SCALE)
	assert_eq(HudLayout.scale_for(Vector2(5000, 4000)), HudLayout.MAX_SCALE)
	var small := HudLayout.compute(Vector2(1280, 720))
	assert_lt(small.ability_radius, HudLayout.ABILITY_RADIUS, "smaller on a small screen")


func test_chips_centre_over_health() -> void:
	var l := HudLayout.compute(Vector2(1920, 1080))
	assert_almost_eq(l.chip_at(0, 1).x, l.health.get_center().x, 0.01)
	var a := l.chip_at(0, 3)
	var c := l.chip_at(2, 3)
	assert_almost_eq((a.x + c.x) * 0.5, l.health.get_center().x, 0.01)
	assert_gt(l.chip_at(1, 3).x - a.x, l.chip_radius * 2.0, "chips do not touch")


func test_cooldowns() -> void:
	var cd := ActionCooldowns.new()
	assert_eq(cd.fraction(ActionCooldowns.BITE), 0.0, "ready at first")
	assert_true(cd.press(ActionCooldowns.BITE, 0.4))
	assert_eq(cd.fraction(ActionCooldowns.BITE), 1.0)
	cd.step(0.1)
	assert_false(cd.press(ActionCooldowns.BITE, 0.4), "a press while cooling does not restart it")
	assert_almost_eq(cd.fraction(ActionCooldowns.BITE), 0.75, 0.001)
	assert_almost_eq(cd.left(ActionCooldowns.BITE), 0.3, 0.001)
	assert_eq(cd.fraction(ActionCooldowns.CLAW), 0.0, "slots are apart")
	assert_true(cd.press(ActionCooldowns.TAIL, 1.2), "the tail has its own sweep")
	assert_almost_eq(cd.fraction(ActionCooldowns.BITE), 0.75, 0.001, "and leaves the bite's alone")
	cd.step(0.4)
	assert_eq(cd.fraction(ActionCooldowns.BITE), 0.0, "ready again")
	assert_true(cd.press(ActionCooldowns.BITE, 0.4))
	assert_false(cd.press(ActionCooldowns.ABILITY, 0.0), "no cooldown, no sweep")
	cd.clear()
	assert_eq(cd.left(ActionCooldowns.BITE), 0.0)


func test_status_row_order_and_rings() -> void:
	var row := StatusRow.new()
	var chips := row.update({StatusRow.WET: 30.0, StatusRow.BURNING: 4.0, StatusRow.CARRYING: 0.4})
	var ids := chips.map(func(c: Dictionary) -> StringName: return c["id"])
	assert_eq(ids, [StatusRow.BURNING, StatusRow.WET, StatusRow.CARRYING], "fixed order")
	assert_eq(chips[0]["text"], "4s")
	assert_eq(chips[2]["text"], "40%")
	chips = row.update({StatusRow.WET: 15.0})
	assert_eq(chips.size(), 1, "gone when off")
	assert_almost_eq(float(chips[0]["ring"]), 0.5, 0.001, "half of its 30 s left")
	chips = row.update({StatusRow.WET: 30.0})
	assert_almost_eq(float(chips[0]["ring"]), 1.0, 0.001, "topped up")
	row.update({})
	chips = row.update({StatusRow.WET: 10.0})
	assert_almost_eq(float(chips[0]["ring"]), 1.0, 0.001, "a new wet starts a new peak")


func test_status_row_untimed_and_hunt() -> void:
	var row := StatusRow.new()
	var chips := row.update({StatusRow.FROZEN: INF, StatusRow.EXHAUSTED: 0.3})
	assert_eq(chips[0]["id"], StatusRow.FROZEN)
	assert_eq(chips[0]["text"], "", "standing in frost: no timer")
	assert_eq(chips[0]["ring"], 1.0)
	assert_almost_eq(float(chips[1]["ring"]), 0.3, 0.001, "exhausted: recovery so far")
	chips = row.update({StatusRow.HUNTING: 20.0})
	assert_false(chips[0]["dim"])
	chips = row.update({&"hunt_wait": 40.0})
	assert_eq(chips[0]["id"], StatusRow.HUNTING)
	assert_true(chips[0]["dim"], "dim while the sense charges")
	assert_eq(chips[0]["ring"], 1.0)
	chips = row.update({&"hunt_wait": 20.0})
	assert_almost_eq(float(chips[0]["ring"]), 0.5, 0.001)
	assert_true(row.update({}).is_empty())


func test_keys() -> void:
	assert_eq(HudKeys.short("Left mouse"), "LMB")
	assert_eq(HudKeys.short("Q"), "Q")
	assert_eq(HudKeys.short("PageDown"), "Page", "cut to four")
