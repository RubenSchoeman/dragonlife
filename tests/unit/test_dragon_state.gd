extends GutTest


func _state(id: int, pos: Vector3, yaw: float) -> DragonState:
	var s := DragonState.new()
	s.id = id
	s.position = pos
	s.velocity = Vector3(12.5, -3.25, 0.5)
	s.yaw = yaw
	s.look_yaw = -2.0
	s.look_pitch = 0.4
	s.mode = DragonMode.AIR
	s.flapping = true
	return s


func test_pack_round_trip() -> void:
	var a := _state(70000, Vector3(1234.5, 87.25, -5678.75), 3.0)
	var bytes := a.pack()
	assert_eq(bytes.size(), DragonState.SIZE)
	var b := DragonState.unpack(bytes)
	assert_eq(b.id, 70000)
	assert_eq(b.position, a.position, "positions are exact (32-bit floats)")
	assert_almost_eq(b.velocity.x, 12.5, 0.01)
	assert_almost_eq(b.velocity.y, -3.25, 0.01)
	assert_almost_eq(b.yaw, 3.0, 0.002)
	assert_almost_eq(b.look_yaw, -2.0, 0.002)
	assert_almost_eq(b.look_pitch, 0.4, 0.001)
	assert_eq(b.mode, DragonMode.AIR)
	assert_true(b.flapping)
	assert_false(b.digging)
	a.digging = true
	a.flapping = false
	var c := DragonState.unpack(a.pack())
	assert_true(c.digging, "the digging flag travels too")
	assert_false(c.flapping)
	assert_false(c.eating)
	a.eating = true
	assert_true(DragonState.unpack(a.pack()).eating, "and the eating flag")
	assert_false(DragonState.unpack(a.pack()).wobbling)
	a.wobbling = true
	assert_true(DragonState.unpack(a.pack()).wobbling, "and an egg's rocking (second flags byte)")
	a.displaying = true
	var shown := DragonState.unpack(a.pack())
	assert_true(shown.displaying and shown.wobbling, "and a courtship display beside it")
	assert_true(shown.duplicate_state().displaying)
	a.dead = true
	var d := DragonState.unpack(a.pack())
	assert_true(d.dead and d.eating, "and the dead flag, without touching the others")
	assert_true(d.duplicate_state().dead)
	a.breathing = true
	var e := DragonState.unpack(a.pack())
	assert_true(e.breathing and e.dead and e.eating, "and the breath flag (the last free bit)")
	assert_true(e.duplicate_state().breathing)


func test_pack_all_and_unpack_all() -> void:
	var list: Array[DragonState] = [_state(1, Vector3.ONE, 0.0), _state(2, Vector3(5, 6, 7), 1.0)]
	var bytes := DragonState.pack_all(list)
	bytes.append(99)  # a broken tail is ignored
	var out := DragonState.unpack_all(bytes)
	assert_eq(out.size(), 2)
	assert_eq(out[1].id, 2)
	assert_eq(out[1].position, Vector3(5, 6, 7))
	assert_null(DragonState.unpack(PackedByteArray([1, 2, 3])), "too short")


func test_bad_mode_byte_is_clamped() -> void:
	var bytes := _state(1, Vector3.ZERO, 0.0).pack()
	bytes[28] = 200
	assert_eq(DragonState.unpack(bytes).mode, DragonMode.CLING, "the highest mode")


func test_combat_flags_round_trip() -> void:
	var s := _state(1, Vector3.ZERO, 0.0)
	s.biting = true
	s.grip = true
	s.mode = DragonMode.CLING
	var back := DragonState.unpack(s.pack())
	assert_true(back.biting)
	assert_true(back.grip)
	assert_false(back.clawing)
	assert_eq(back.mode, DragonMode.CLING)


func test_interpolate_takes_short_way_round() -> void:
	var a := _state(1, Vector3(0, 0, 0), 3.0)
	var b := _state(1, Vector3(10, 20, 0), -3.0)
	b.mode = DragonMode.GROUND
	var m := DragonState.interpolate(a, b, 0.5)
	assert_eq(m.position, Vector3(5, 10, 0))
	assert_true(absf(m.yaw) > 3.0, "halfway from 3 to -3 through pi, not through 0 (got %f)" % m.yaw)
	assert_eq(m.mode, DragonMode.AIR, "discrete values come from the older state")


func test_capture_and_apply_to_puppet() -> void:
	var d := Dragon.new()
	add_child_autofree(d)
	d.global_position = Vector3(3, 4, 5)
	d.motion.yaw = 1.0
	d.motion.mode = DragonMode.SWIM
	d.input.look_pitch = -0.2
	var s := DragonState.capture(d, 9)
	assert_eq(s.id, 9)
	assert_eq(s.position, Vector3(3, 4, 5))
	assert_eq(s.mode, DragonMode.SWIM)
	s.position = Vector3(10, 0, 0)
	s.yaw = 1.5
	s.apply_to_puppet(d, 0.5)
	assert_eq(d.global_position, Vector3(10, 0, 0))
	assert_almost_eq(d.rotation.y, 1.5, 0.0001)
	assert_almost_eq(d.motion.turn_rate, 1.0, 0.0001, "0.5 rad in 0.5 s")
	assert_almost_eq(d.input.look_pitch, -0.2, 0.0001)


func test_weapon_index_round_trip() -> void:
	var a := _state(5, Vector3.ZERO, 0.0)
	a.tucked = true
	for i in 8:
		a.weapon = i
		a.ride = i % 4
		var b := DragonState.unpack(a.pack())
		assert_eq(b.weapon, i, "weapon %d travels" % i)
		assert_eq(b.ride, i % 4, "the horse kind travels beside it")
		assert_true(b.tucked, "beside the other second-byte flags")
		assert_eq(b.duplicate_state().weapon, i)
		assert_eq(b.duplicate_state().ride, i % 4)


func test_tail_sweep_travels() -> void:
	var a := DragonState.new()
	a.first_person = true
	assert_false(DragonState.unpack(a.pack()).tailing)
	a.tailing = true
	var b := DragonState.unpack(a.pack())
	assert_true(b.tailing, "puppets see the sweep (FLAG3_TAIL)")
	assert_true(b.first_person, "beside the first-person flag in the third byte")
	assert_true(a.duplicate_state().tailing)
	assert_eq(a.pack().size(), DragonState.SIZE, "still one size")


func test_wing_gust_travels() -> void:
	var a := DragonState.new()
	a.tailing = true
	assert_false(DragonState.unpack(a.pack()).gusting)
	a.gusting = true
	var b := DragonState.unpack(a.pack())
	assert_true(b.gusting, "puppets see the gust (FLAG3_GUST)")
	assert_true(b.tailing, "beside the tail flag")
	assert_true(a.duplicate_state().gusting)
	a.down = true
	var c := DragonState.unpack(a.pack())
	assert_true(c.down and c.gusting, "a knocked-down human (FLAG3_DOWN) beside it")
	assert_true(a.duplicate_state().down)
	assert_eq(a.pack().size(), DragonState.SIZE, "still one size")


func test_first_person_travels() -> void:
	var a := _state(5, Vector3.ZERO, 0.0)
	assert_false(DragonState.unpack(a.pack()).first_person)
	a.first_person = true
	assert_true(DragonState.unpack(a.pack()).first_person, "the crosshair's ray starts at the eye (Dragon.aim_ray)")
	assert_true(a.duplicate_state().first_person)
