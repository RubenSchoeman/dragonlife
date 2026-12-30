extends AbilityScenario
## Phase 31 task a2: a fire dragon with a water mate lays eggs; each young
## takes one element from each parent (fire + water, a hybrid) and the body
## of one of them (both bodies come up in a few eggs), and eats the young
## foods of both parents' species. A mate of its own species gives pure
## fire young. See docs/design/kin.md, "Lineage".
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 200.0


func run() -> void:
	var d := dragon()
	var s := session()
	var nesting := s.nesting
	check(await wait_for_landing(60.0), "The dragon lands")
	var said := DebugConsole.execute("nest spot")
	check(said.begins_with("Moved to"), "nest spot finds hot open land (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands there")
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	check(d.elements == ([&"fire"] as Array[StringName]), "A fire dragon is pure fire (%s)" % str(d.elements))

	# A water mate (as if settled from the wild).
	nest.mate = {"species": "water", "elements": ["water"], "health": -1.0, "seed": 5, "cell": [], "since_day": 0.0, "health_at": 0.0}
	var bodies := {}
	for i in 6:
		DebugConsole.execute("young lay")
	await wait_physics_frames(3)
	check(nest.young.size() == 6, "Six eggs laid (%d)" % nest.young.size())
	var all_hybrid := true
	var kin_ok := true
	for rec in nest.young:
		all_hybrid = all_hybrid and rec.get("elements", []) == ["fire", "water"]
		kin_ok = kin_ok and str(rec.get("kin", "")) != str(rec.get("species", "")) and str(rec["species"]) in ["fire", "water"]
		bodies[str(rec["species"])] = true
	check(all_hybrid, "Every egg of fire and water is a fire + water hybrid (%s)" % str(nest.young.map(func(r: Dictionary) -> Variant: return r.get("elements"))))
	check(kin_ok, "Each takes one parent's body; kin is the other")
	check(bodies.size() == 2, "Both bodies come up (%s)" % str(bodies.keys()))
	var young := s.brood.of_nest(nest.id)
	var spawned_ok := young.size() == 6
	for y in young:
		var rec := nest.young_by_id(y.young_id)
		spawned_ok = spawned_ok and String(y.dragon.species.id) == str(rec["species"]) and y.dragon.elements == ([&"fire", &"water"] as Array[StringName])
	check(spawned_ok, "The egg dragons have their record's body and elements")
	var y0: NestYoung = young[0] if not young.is_empty() else null
	if y0 != null:
		check(BroodRules.eats(y0.dragon.species, &"lizard_meat") or BroodRules.eats(y0.kin, &"lizard_meat"), "A hybrid young eats fire young food")
		check(BroodRules.eats(y0.dragon.species, &"fish_meat") or BroodRules.eats(y0.kin, &"fish_meat"), "and water young food")

	# A fire mate: pure fire young.
	nest.young.clear()
	for y in young:
		s.remove_npc_dragon(y.dragon.net_id)
	s.brood.young.clear()
	nest.mate = {"species": "fire", "elements": ["fire"], "health": -1.0, "seed": 6, "cell": [], "since_day": 0.0, "health_at": 0.0}
	DebugConsole.execute("young lay")
	await wait_physics_frames(3)
	check(nest.young.size() == 1 and nest.young[0].get("elements") == ["fire"] and nest.young[0]["species"] == "fire", "Two fire parents: a pure fire egg (%s)" % str(nest.young))

	# Saved and loaded, the record keeps its elements.
	var back := BuiltNest.from_dict(nest.to_dict())
	check(back != null and back.young[0].get("elements") == ["fire"] and back.young[0].get("kin") == "fire", "The save keeps elements and kin")
