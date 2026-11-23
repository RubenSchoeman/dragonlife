extends GutTest
## Every ancient tree's crown floor stands over the highest point any missile
## in the game can reach (straight up, from a shooter's hand), plus a margin:
## the owner wants a tree nest truly out of range. Reads the numbers from
## content, so a faster bow breaks this test, not the promise.
## See docs/design/ancient_trees.md, decision 3.

## Metres between the highest reach and the crown floor.
const MARGIN := 5.0
## Height a missile leaves from (m): over any shooter's hand.
const HAND := 3.0
## Missiles allowed to reach a crown (decision in docs/DECISIONS.md, Phase
## 30): the player's crossbow, a slow heavy foot weapon, is the one answer a
## human has to a tree nest besides climbing.
const EXEMPT := ["weapon crossbow"]


## Highest point (m over the hand) of a missile shot straight up at `speed`,
## within the ability's flight time.
static func apex(speed: float, ability: AbilityDef) -> float:
	var t := minf(speed / ability.gravity, ability.max_flight)
	return speed * t - 0.5 * ability.gravity * t * t + HAND


func _highest() -> Dictionary:
	var out := {}
	for def: HumanDef in ContentRegistry.all("humans"):
		if def.missile != &"":
			var ab: AbilityDef = ContentRegistry.get_def("abilities", def.missile)
			out["human " + String(def.id)] = apex(ab.speed, ab)
	for def: SiegeDef in ContentRegistry.all("siege"):
		if def.missile != &"":
			var ab: AbilityDef = ContentRegistry.get_def("abilities", def.missile)
			out["siege " + String(def.id)] = apex(ab.speed, ab)
	for def: WeaponDef in ContentRegistry.all("weapons"):
		if def.missile != &"":
			var ab: AbilityDef = ContentRegistry.get_def("abilities", def.missile)
			out["weapon " + String(def.id)] = apex(def.missile_speed * WeaponRules.draw_power(1.0), ab)
	return out


func test_some_missiles_are_found() -> void:
	var all := _highest()
	assert_true(all.has("human archer"), "the archer's arrow")
	assert_true(all.has("weapon bow"), "the player's bow")
	for k: String in EXEMPT:
		assert_true(all.has(k), "%s is still in the game (else drop it from EXEMPT)" % k)
	gut.p(str(all))


func test_every_crown_is_out_of_every_missiles_reach() -> void:
	var all := _highest()
	var top := 0.0
	for k: String in all:
		if not k in EXEMPT:
			top = maxf(top, all[k])
	for def: AncientTreeDef in ContentRegistry.all("ancient_trees"):
		var s := AncientTreeShape.new(def)
		assert_gt(s.crown_floor(), top + MARGIN, "%s: crown floor %.0f m over the highest reach %.0f m" % [def.id, s.crown_floor(), top])
