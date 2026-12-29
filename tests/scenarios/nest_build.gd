extends Scenario
## Phase 10 task 1: building a nest. An earth dragon on open ground is told
## the spot is too open and not deep enough (tap the nest key) and cannot
## build there (hold it); in a hollow dug into the same land it can. Too
## young, it cannot. A second nest replaces the first. Other species want
## other places. Screenshots: report, built.
const TAGS := ["world"]

const DRAGON_TYPE := &"earth"


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var nesting := session.nesting
	check(await wait_for_landing(60.0), "The dragon lands")
	check(d.stage.can_nest, "An adult may build nests")

	# Open ground: a tap shows the report, and it is not good enough.
	await _press(0.2)
	var report := "\n".join(nesting.current_message())
	note("report_open", report)
	check(report.contains("too open") and report.contains("not deep enough"), "On open ground the report says what is wrong (%s)" % report)
	check(report.contains("Not good enough"), "and that it is not good enough")
	check(nesting.nests.is_empty() and nesting.refused == 0, "A tap builds nothing and asks nothing")
	await _shot("report")
	await _press(NestService.HOLD_SECONDS + 0.4)
	check(nesting.nests.is_empty() and nesting.refused == 1, "Holding the key there is refused (%s)" % nesting.last_refusal)

	# A hollow in the right land (dug by the console).
	var said := DebugConsole.execute("nest spot")
	note("spot", said)
	check(said.begins_with("Moved to") and said.contains("Good enough"), "nest spot finds a place and digs a hollow (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands in the hollow")
	var survey := nesting.survey(NestDef.of(&"earth"), d.global_position)
	note("hollow", {"enclosure": survey.enclosure, "depth": survey.depth, "water": survey.water, "biome": String(survey.biome)})
	check(survey.enclosure >= 0.6 and survey.depth >= 3.0, "It is enclosed and deep (%.2f, %.1f m)" % [survey.enclosure, survey.depth])
	check(DebugConsole.execute("nest check").contains("Good enough"), "nest check agrees")
	check(DebugConsole.execute("nest check water").contains("Not good enough"), "A water dragon would not nest here")

	# Too young: no.
	DebugConsole.execute("grow juvenile")
	await wait_physics_frames(5)
	await _press(NestService.HOLD_SECONDS + 0.4)
	check(nesting.nests.is_empty() and nesting.last_refusal.contains("Too young"), "A juvenile cannot build (%s)" % nesting.last_refusal)
	DebugConsole.execute("grow adult")
	check(await wait_for_landing(30.0), "Grown up again, it stands")

	# Hold the key: a nest.
	await _press(0.2)
	check("\n".join(nesting.current_message()).contains("Hold the nest key"), "The report offers to build")
	await _press(NestService.HOLD_SECONDS + 0.4)
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "Holding the key builds a nest (%s)" % "\n".join(nesting.current_message()))
	if nest == null:
		return
	note("nest", nest.describe())
	check(nest.species == &"earth" and nest.quality >= NestRules.MIN_QUALITY, "of its species, with the spot's quality (%.2f)" % nest.quality)
	check(nest.position.distance_to(d.global_position) < 1.5, "where it stands (%.1f m)" % nest.position.distance_to(d.global_position))
	check(nest.position.y < world().shape.height_at(nest.position.x, nest.position.z) - 3.0, "on the hollow's floor, below the land")
	check("\n".join(nesting.current_message()).contains("You built a nest"), "The player is told")
	check(main().session.cues.count(&"nest_built") == 1, "and hears it built")
	if World.has_visuals():
		var model := nesting.model_of(nest.id)
		check(model != null and model.position.distance_to(nest.position) < 0.01, "The nest is drawn there")
	await _shot("built")
	check(DebugConsole.execute("nest list").contains("nest %d of %s" % [nest.id, d.player_name]), "nest list shows it")
	check(DebugConsole.execute("nest").contains("Your nest %d" % nest.id), "and nest names it as yours")

	# The save holds it.
	var saved := nesting.to_save()
	check((saved["nests"] as Array).size() == 1 and int(saved["next_id"]) == nest.id + 1, "The nest goes into the save")

	# A second nest elsewhere replaces the first.
	said = DebugConsole.execute("nest spot 80")
	check(said.begins_with("Moved to"), "Another place 80 m off (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands in the second hollow")
	check(d.global_position.distance_to(nest.position) > 60.0, "well away from the first nest")
	await _press(NestService.HOLD_SECONDS + 0.4)
	var second := nesting.nest_of(d.player_name)
	check(second != null and second.id != nest.id and nesting.nests.size() == 1, "A new nest replaces the old one (%d nests)" % nesting.nests.size())
	check("\n".join(nesting.current_message()).contains("old nest is given up"), "and the player is told so")
	if World.has_visuals() and second != null:
		check(nesting.model_of(nest.id) == null and nesting.model_of(second.id) != null, "Only the new one is drawn")

	# Not beside another dragon's nest, nor beside a species' nest.
	if second != null:
		check(nesting.spacing_refusal(second.position + Vector3(10.0, 0.0, 0.0), "Other").contains("Too close"), "Another player may not build 10 m from it")
		check(nesting.spacing_refusal(second.position + Vector3(10.0, 0.0, 0.0), d.player_name) == "", "its owner may (the old one is given up)")
	var site := world().nests.ground_of(d.species)
	check(nesting.spacing_refusal(site + Vector3(5.0, 0.0, 0.0), d.player_name).contains("Too close"), "Nobody builds beside the species' nest")

	check(DebugConsole.execute("nest remove").begins_with("Removed"), "nest remove takes it away")
	check(nesting.nests.is_empty(), "No nests are left")


## Holds the nest key for `seconds`, then lets go.
func _press(seconds: float) -> void:
	var d := dragon()
	d.input.nest = true
	await wait_seconds(seconds)
	d.input.nest = false
	await wait_physics_frames(3)


func _shot(label: String) -> void:
	if is_headless():
		return
	var d := dragon()
	main().dragon_camera.yaw = d.motion.yaw + PI * 0.7
	main().dragon_camera.pitch = -0.6
	await wait_seconds(0.8)
	await screenshot(label)
