extends GutTest
## CombatService.drop: a human player (no dragon) has nothing in a mouth to
## drop; leaving or dying as one must not fail (it used to call carry_point
## on a missing dragon when a human player disconnected).


func test_human_player_drops_nothing() -> void:
	var body := HumanBody.new()
	var player := NetPlayer.new(5, "Walker", body)
	player.carried_item = 3
	var combat := CombatService.new(null)
	combat.drop(player)
	assert_null(player.dragon)
	assert_eq(player.carried_item, 0)
	assert_eq(player.held_creature, 0)
	combat.free()
	body.free()
