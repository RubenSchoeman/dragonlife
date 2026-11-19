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


func _human() -> HumanBody:
	var h := HumanBody.new()
	h.net_id = 9
	add_child_autofree(h)
	return h


func test_a_human_is_a_player_body() -> void:
	var h := _human()
	assert_eq(h.body_kind(), PlayerBody.KIND_HUMAN)
	assert_eq(h.def.id, &"human", "it plays content/players/human.tres")
	var p := NetPlayer.new(4, "Ann", h)
	assert_null(p.dragon, "no dragon")
	assert_almost_eq(p.move_check.max_speed, HumanMotion.fastest_speed(h.def), 0.0001)
	assert_lt(h.fastest_speed(), 60.0, "much slower than a dragon")
	assert_almost_eq(h.vitals.health.max_value, h.def.max_health, 0.0001, "vitals from its BodyDef")


func test_human_body_calls() -> void:
	var h := _human()
	h.global_position = Vector3(1, 2, 3)
	assert_almost_eq(h.buried_point(Vector3(1, 2, 3)).y, 2.0 + h.def.height * 0.5, 0.0001, "half its height up")
	var r := h.target_record()
	assert_true(r["human"], "castle humans know it for one of theirs")
	assert_eq(r["id"], 9)
	assert_false(r["egg"])
	assert_almost_eq(float(r["length"]), HumanBody.LENGTH, 0.0001)
	assert_gt(h.hit_centre().y, 2.5)
	assert_lt(h.body_size(), 0.5)
	assert_eq(h.move_refusal(10.0, DragonState.new(), DragonState.new(), 5.0), "", "no flight to refuse")


func test_every_body_has_experience() -> void:
	var h := _human()
	h.experience.xp = 70.0
	assert_eq(h.experience.level(), LevelRules.level_for(70.0), "a human levels as a dragon does")
	var d := Dragon.new()
	add_child_autofree(d)
	assert_not_null(d.experience, "a dragon's is on the base too")


func test_human_hit_ball() -> void:
	var h := _human()
	assert_almost_eq(h.hit_radius(), HumanBody.HIT_RADIUS, 0.0001, "on foot: its own")
	var horse := FaunaDef.find(&"horse")
	h.mount_horse(horse, 1.2)
	assert_almost_eq(h.hit_radius(), horse.length * 0.4 * 1.2, 0.0001, "mounted: the horse's, as an animal")
	h.dismount_horse()
	assert_almost_eq(h.hit_radius(), HumanBody.HIT_RADIUS, 0.0001)


func test_human_state_round_trip() -> void:
	var h := _human()
	h.motion.yaw = -0.7
	h.motion.mode = DragonMode.SWIM
	h.global_position = Vector3(5, -1, 2)
	var s := h.capture_state(9)
	var other := _human()
	other.simulated = false
	other.apply_state(DragonState.unpack(s.pack()), 0.0)
	assert_eq(other.global_position, Vector3(5, -1, 2))
	assert_almost_eq(other.heading(), -0.7, 0.001)
	assert_eq(other.motion.mode, DragonMode.SWIM)
	s.dead = true
	other.apply_state(s, 0.0)
	assert_true(other.is_dead(), "a puppet is dead when its state says so")


func test_human_teleport_and_correction() -> void:
	var h := _human()
	h.motion.velocity = Vector3(3, 0, 0)
	h.teleport(Vector3(10, 0, 10), 1.0)
	assert_eq(h.motion.velocity, Vector3.ZERO)
	assert_almost_eq(h.heading(), 1.0, 0.0001)
	h.teleport(Vector3(0, 0, 0))
	assert_almost_eq(h.heading(), 1.0, 0.0001, "NAN keeps the heading")
	var s := DragonState.new()
	s.position = Vector3(2, 3, 4)
	s.yaw = 0.25
	h.apply_correction(s)
	assert_eq(h.global_position, Vector3(2, 3, 4))
