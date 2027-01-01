extends Scenario
## The scent compass: a wild adult close by that could be courted smells
## green to an adult player and red to a juvenile one (it would attack it);
## a still dragon is smelled inside the range only. See docs/design/scent_compass.md.
const TAGS := []

const TEST_LEVEL := true
const FAST := true
const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var s := main().session
	var M := ScentRules.Mood
	check(await wait_for_landing(60.0), "The dragon lands")
	s.fauna.paused = true
	DebugConsole.execute("grow adult")
	var ahead := Vector3(-sin(d.heading()), 0.0, -cos(d.heading()))
	# Out of its sight (AggressionRules.SIGHT), within the player's smell.
	var adult := GrowthRules.adult(GrowthRules.stages())
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"water"), adult, d.global_position + ahead * 200.0)
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0
	w.brain.hours_to_patrol = 1000.0
	await wait_seconds(1.5)
	check(s.scents.smelled.get(w.dragon.net_id, -1) == M.INTERESTED, "A lone adult might show interest in an adult (%s)" % s.scents.smelled)
	DebugConsole.execute("grow juvenile")
	await wait_seconds(1.5)
	check(s.scents.smelled.get(w.dragon.net_id, -1) == M.HOSTILE, "and would attack a juvenile (%s)" % s.scents.smelled)
	s.wild.clear()

	var still := NpcCommands.spawn_still(s, DragonDef.load_by_id(&"earth"), adult, d.global_position + ahead * 150.0, 0.0)
	await wait_seconds(1.5)
	check(s.scents.smelled == {still.net_id: M.CALM}, "A still one takes no notice; the wild one is gone (%s)" % s.scents.smelled)
	s.scents.reach = 100.0
	await wait_seconds(1.5)
	check(s.scents.smelled.is_empty(), "Past the range nothing is smelled (%s)" % s.scents.smelled)
	s.scents.reach = ScentRules.BASE_RANGE
	s.remove_npc_dragon(still.net_id)
	s.fauna.paused = false
