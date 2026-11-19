extends GutTest
## A player's body (docs/design/human_player.md, Part A): the dragon answers
## the calls the session, move check and combat make.

var def := DragonDef.load_by_id(&"fire")


func _dragon(stage: GrowthStageDef = null) -> Dragon:
	var d := Dragon.new(def, null, stage)
	d.net_id = 7
	add_child_autofree(d)
	return d


func test_a_dragon_is_a_player_body() -> void:
	var d := _dragon()
	assert_true(d is PlayerBody)
	assert_eq(d.body_kind(), PlayerBody.KIND_DRAGON)


func test_net_player_holds_the_body() -> void:
	var d := _dragon()
	var p := NetPlayer.new(2, "Ash", d)
	assert_eq(p.body, d)
	assert_eq(p.dragon, d, "a dragon body reads as its dragon")
	assert_almost_eq(p.move_check.max_speed, MoveCheck.fastest_speed(d.def), 0.0001)
	assert_almost_eq(MoveCheck.for_body(d).max_speed, MoveCheck.new(d.def).max_speed, 0.0001, "same check as before")


func test_a_plain_body_has_no_dragon() -> void:
	var b := PlayerBody.new()
	autofree(b)
	var p := NetPlayer.new(3, "Nobody", b)
	assert_null(p.dragon)
	assert_eq(p.body, b)


func test_state_round_trip() -> void:
	var d := _dragon()
	d.motion.yaw = 1.2
	var s := d.capture_state(7)
	assert_eq(s.id, 7)
	assert_almost_eq(s.yaw, 1.2, 0.0001)
	var other := _dragon()
	other.simulated = false
	s.position = Vector3(3, 4, 5)
	other.apply_state(s, 0.0)
	assert_eq(other.global_position, Vector3(3, 4, 5))
	assert_almost_eq(other.heading(), 1.2, 0.0001)


func test_correction_stops_flapping() -> void:
	var d := _dragon()
	d.motion.flapping = true
	var s := DragonState.new()
	s.position = Vector3(1, 2, 3)
	s.yaw = 0.5
	s.mode = DragonMode.AIR
	d.apply_correction(s)
	assert_false(d.motion.flapping)
	assert_eq(d.motion.mode, DragonMode.AIR)
	assert_almost_eq(d.heading(), 0.5, 0.0001)


func test_teleport_keeps_heading_without_yaw() -> void:
	var d := _dragon()
	d.teleport(Vector3.ZERO, 0.8)
	d.teleport(Vector3(1, 0, 0))
	assert_almost_eq(d.heading(), 0.8, 0.0001)


func test_buried_point_is_the_body_centre() -> void:
	var d := _dragon()
	var at := Vector3(10, 20, 30)
	assert_eq(d.buried_point(at), at + Vector3.UP * (d.def.leg_length + d.def.body_radius))


func test_exhausted_flapping_is_refused() -> void:
	var d := _dragon()
	var from := DragonState.new()
	from.mode = DragonMode.AIR
	var to := from.duplicate_state()
	to.flapping = true
	assert_eq(d.move_refusal(-1.0, from, to, 0.0), "", "not exhausted")
	assert_eq(d.move_refusal(MoveCheck.FLAP_GRACE + 1.0, from, to, 0.0), "flapping while exhausted")


func test_target_record() -> void:
	var d := _dragon(GrowthRules.by_id(&"egg"))
	var e := d.target_record()
	assert_eq(e["id"], 7)
	assert_true(e["egg"])
	assert_almost_eq(float(e["length"]), d.def.body_length, 0.0001)
	assert_eq(e["centre"], CombatRules.dragon_centre(d.def, d.global_position))
	assert_eq(d.hit_centre(), e["centre"])
	assert_almost_eq(d.body_size(), d.size(), 0.0001)
