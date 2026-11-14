extends GutTest
## Dragon against dragon: the numbers the Phase 9 play-test rests on, worked
## out from the content and held here. Changing a species, a growth stage
## or an NPC fight constant shows up as a failure with the new number in
## the message. See docs/design/npc_dragons.md, "Play-test, multiplayer,
## balance".

const WILD_STAGES: Array[StringName] = [&"juvenile", &"adolescent", &"adult"]

var _species: Array[DragonDef] = []
var _player: DragonDef


func before_all() -> void:
	for id in ContentRegistry.ids("dragons"):
		_species.append(DragonDef.load_by_id(StringName(id)))
	_player = _grown(DragonDef.load_by_id(&"fire"), &"adult")


func _grown(species: DragonDef, stage: StringName) -> DragonDef:
	return GrowthRules.grown_def(species, GrowthRules.by_id(stage))


## Strikes (teeth and claw in turn, teeth first) until `damage` is dealt.
func _strikes(attacker: DragonDef, damage: float) -> int:
	var dealt := 0.0
	var n := 0
	while dealt < damage and n < 100:
		dealt += attacker.bite_damage if n % 2 == 0 else attacker.claw_damage
		n += 1
	return n


func test_hits_to_kill_by_stage() -> void:
	var wanted := {&"juvenile": [2, 3], &"adolescent": [3, 5], &"adult": [5, 7]}
	for species in _species:
		for stage in WILD_STAGES:
			var wild := _grown(species, stage)
			var hits := _strikes(_player, wild.max_health)
			gut.p("an adult fire player kills a wild %s %s (%.0f health) in %d hits" % [species.id, stage, wild.max_health, hits])
			assert_between(hits, wanted[stage][0], wanted[stage][1], "%s %s" % [species.id, stage])


func test_a_wild_dragon_flees_before_it_dies() -> void:
	for species in _species:
		var wild := _grown(species, &"adult")
		var to_flee := _strikes(_player, wild.max_health * (1.0 - wild.flee_health) + 0.01)
		var to_kill := _strikes(_player, wild.max_health)
		gut.p("a wild %s adult flees after %d hits, dies after %d" % [species.id, to_flee, to_kill])
		assert_between(to_flee, 3, 5, String(species.id))
		assert_lt(to_flee, to_kill, "%s: there is a moment to let it go" % species.id)


func test_a_standing_dragon_is_not_killed_at_once() -> void:
	# A wild adult's strikes alone (its breath or rocks come on top): seconds
	# until a dragon that just stands there is dead.
	for species in _species:
		var wild := _grown(species, &"adult")
		for stage: StringName in [&"juvenile", &"adult"]:
			var target := _grown(DragonDef.load_by_id(&"fire"), stage)
			var seconds := (_strikes(wild, target.max_health) - 1) * StrikeTurn.PAUSE
			gut.p("a wild %s adult's strikes kill a standing fire %s in %.1f s" % [species.id, stage, seconds])
			if stage == &"adult":
				assert_gt(seconds, 3.5, "%s: an adult has time to fight or leave" % species.id)
			else:
				assert_gt(seconds, 1.0, "%s: no single strike kills a juvenile" % species.id)


func test_an_adult_player_out_hits_a_wild_adult() -> void:
	# Striking as fast as it can, the player deals more per second than a
	# wild adult of any species does with its strikes.
	var player_rate := (_player.bite_damage + _player.claw_damage) / maxf(_player.bite_cooldown + _player.claw_cooldown, 0.01)
	for species in _species:
		var wild := _grown(species, &"adult")
		var wild_rate := (wild.bite_damage + wild.claw_damage) / (2.0 * StrikeTurn.PAUSE)
		gut.p("player %.0f a second, wild %s adult %.0f" % [player_rate, species.id, wild_rate])
		assert_gt(player_rate, wild_rate * 1.5, String(species.id))
		# ...and wins the exchange: the wild one is dead or fleeing first.
		var player_seconds := wild.max_health * (1.0 - wild.flee_health) / player_rate
		var wild_seconds := _player.max_health / wild_rate
		assert_lt(player_seconds, wild_seconds * 0.75, "%s: %.1f s against %.1f s" % [species.id, player_seconds, wild_seconds])


func test_a_juvenile_that_flies_away_is_not_caught() -> void:
	# Noticed 100 m from the lair and gliding straight away, it reaches the
	# end of the chase before the adult is within reach of breath or rocks.
	var start := 100.0
	var limit := WildBrain.new().radius * AggressionRules.CHASE_RADII
	for species in _species:
		var chase := _grown(species, &"adult").flap_speed * WildBrain.CHASE_PACE
		for small in _species:
			var glide := _grown(small, &"juvenile").glide_speed
			var seconds := (limit - start) / glide
			var gap := start - maxf(chase - glide, 0.0) * seconds
			gut.p("a %s juvenile (%.1f m/s) chased by a %s adult (%.1f m/s): %.0f m ahead after %.0f s" % [small.id, glide, species.id, chase, gap, seconds])
			assert_gt(gap, NpcFight.SHOT_RANGE, "%s juvenile, %s adult" % [small.id, species.id])
	assert_lt(WildBrain.CHASE_PACE, 1.0)


func test_who_stands_up_to_whom() -> void:
	var fire := DragonDef.load_by_id(&"fire")
	var stance := func(me: StringName, other: StringName) -> int:
		return AggressionRules.stance(AggressionRules.size_ratio(_grown(fire, me), _grown(fire, other)), true, 30.0, false, 1.0, 0.3)
	assert_eq(stance.call(&"adult", &"adult"), AggressionRules.Stance.WARN)
	assert_eq(stance.call(&"adult", &"adolescent"), AggressionRules.Stance.WARN)
	assert_eq(stance.call(&"adult", &"juvenile"), AggressionRules.Stance.ATTACK)
	assert_eq(stance.call(&"adolescent", &"adult"), AggressionRules.Stance.WARN, "an adolescent stands up to an adult")
	assert_eq(stance.call(&"adolescent", &"juvenile"), AggressionRules.Stance.ATTACK)
	assert_eq(stance.call(&"juvenile", &"adolescent"), AggressionRules.Stance.FLEE)
	assert_eq(stance.call(&"juvenile", &"adult"), AggressionRules.Stance.FLEE)


func test_fight_constants() -> void:
	assert_eq(StrikeTurn.PAUSE, 1.2, "seconds between an NPC's strikes")
	assert_eq(NpcFight.SHOT_PAUSE, 2.5, "seconds between an NPC's shots")
	assert_eq(NpcFight.SHOT_RANGE, 30.0)
	assert_eq(WildBrain.CHASE_PACE, 0.9, "share of its flight speed in a chase through the air")
	assert_eq(AggressionRules.BIGGER, 1.4)
	assert_eq(AggressionRules.SMALLER, 0.7)


func test_wild_dragons_met_per_kilometre() -> void:
	var shape := TerrainShape.new(1)
	var biomes := BiomeSet.load_content()
	var sites := NestSites.new(shape, biomes)
	var nests: Array[Vector2] = []
	for def in _species:
		if sites.site_of(def) != Vector2.INF:
			nests.append(sites.site_of(def))
	var map := Territories.new(shape, biomes, _species, nests, GrowthRules.stages())
	var span := 10
	var count := 0
	for x in range(-span, span + 1):
		for z in range(-span, span + 1):
			if map.territory_of(Vector2i(x, z)) != null:
				count += 1
	var km := (span * 2 + 1) * Territories.CELL / 1000.0
	var per_km2 := count / (km * km)
	# Flying a straight kilometre: the territories whose ground it crosses
	# (it is warned or attacked there), and the dragons brought into the game.
	var crossed := per_km2 * 2.0 * WildBrain.new().radius / 1000.0
	var brought_in := per_km2 * 2.0 * Territories.SPAWN_RADIUS / 1000.0
	gut.p("seed 1: %d territories, %.2f per km2; a kilometre flown crosses %.2f territories and brings %.2f wild dragons into the game" % [count, per_km2, crossed, brought_in])
	assert_between(per_km2, 0.3, 0.5, "wild dragons per km2")
	assert_between(crossed, 0.2, 0.4, "territories crossed per kilometre flown")
