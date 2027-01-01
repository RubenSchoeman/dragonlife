extends Scenario
## The scent compass: a wild adult close by that could be courted smells
## green to an adult player and red to a juvenile one (it would attack it);
## a still dragon is smelled inside the range only; a wild dragon too far
## off to be in the game is smelled by its lair. See docs/design/scent_compass.md.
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
	s.scents.reach = ScentRules.RANGE
	s.remove_npc_dragon(still.net_id)

	# The test level's placed territory: its dragon comes within 600 m.
	s.wild.enabled = true
	var t := s.wild.map().nearest(d.global_position)
	var off := (d.global_position - t.lair) * Vector3(1, 0, 1)
	s.teleport_local(t.lair + off.normalized() * 800.0 + Vector3.UP * 30.0)
	var lair := Vector3i(roundi(t.lair.x), roundi(t.lair.z), M.HOSTILE)
	await wait_seconds(15.0)
	check(s.wild.wild.is_empty() and s.scents.lairs.has(lair), "800 m off its lair is smelled, the dragon not in the game (%s)" % [s.scents.lairs])
	s.teleport_local(t.lair + off.normalized() * 500.0 + Vector3.UP * 30.0)
	await wait_seconds(3.0)
	var here := s.wild.in_cell(t.cell)
	check(here != null and s.scents.smelled.has(here.dragon.net_id) and not s.scents.lairs.has(lair), "500 m off it is the dragon itself (%s)" % s.scents.smelled)
	s.wild.enabled = false
	s.fauna.paused = false
