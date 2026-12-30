extends Scenario
## Phase 11 task 3: the upgrade screen. The `upgrades` key opens it (the
## mouse is let go, the game runs on); at level 1 every buy button is
## greyed with the reason; with points a row shows "now -> next" and its
## button buys a rank (pips, points, the dragon's numbers); out of points
## everything is greyed again; a new level tells the player to press the
## key; Esc and the key close it. Screenshots: level1, open, spent.
## See docs/design/levelling.md.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var m := main()
	var s := m.session
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	var screen := m.upgrade_screen
	check(screen != null and screen.is_inside_tree() and not screen.is_open(), "There is an upgrade screen, closed")
	if screen == null:
		return

	# The key opens it.
	_key("upgrades")
	await wait_frames(3)
	check(screen.is_open(), "The upgrades key opens it")
	if not is_headless():
		check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "The mouse is free while it is open")
	check(not m.get_tree().paused, "The game does not pause")
	var rows: Control = screen.get_node("Panel/Box/Scroll/Rows")
	check(rows.get_child_count() == UpgradeRules.all().size(), "One row per upgrade (%d)" % rows.get_child_count())
	var points: Label = screen.get_node("Panel/Box/Points")
	check(points.text.begins_with("0 upgrade points"), "Level 1: no points (%s)" % points.text)
	var hide := screen.row_of(&"tough_hide")
	var buy := hide["buy"] as Button
	check(buy.disabled and buy.tooltip_text.contains("costs") and not (hide["why"] as Label).visible,
			"Without points the button is greyed, the reason in its tooltip (%s)" % buy.tooltip_text)
	await screenshot("level1")

	# Points: a row shows now -> next and its button buys a rank.
	DebugConsole.execute("xp set %f" % LevelRules.xp_for_level(4))
	await wait_frames(2)
	check(points.text.begins_with("3 upgrade points"), "Level 4: three points (%s)" % points.text)
	check(not buy.disabled and not (hide["why"] as Label).visible, "With points the button can be pressed")
	var max0 := d.vitals.health.max_value
	var value := (hide["value"] as Label).text
	note("tough_hide_value", value)
	check(value.begins_with("Health %s → %s" % [UpgradeScreen._num(max0), UpgradeScreen._num(max0 * 1.1)]), "It shows health now and after (%s)" % value)
	check(value.ends_with("Size ×1.00 → ×1.03"), "and the size it grows to (%s)" % value)
	buy.pressed.emit()
	await wait_frames(2)
	check(int(d.experience.upgrades.get("tough_hide", 0)) == 1, "The button buys a rank")
	check(is_equal_approx(d.vitals.health.max_value, max0 * 1.1), "and the dragon has more health (%.1f)" % d.vitals.health.max_value)
	check((hide["pips"] as RichTextLabel).get_parsed_text() == "●○○○○", "One pip of five is filled (%s)" % (hide["pips"] as RichTextLabel).get_parsed_text())
	check(points.text.begins_with("2 upgrade points"), "Two points are left (%s)" % points.text)
	var status: Label = screen.get_node("Panel/Box/Status")
	note("status", status.text)
	check(status.text.contains("Tough hide rank 1"), "The screen says what was bought (%s)" % status.text)
	var fire := screen.row_of(&"inner_fire")
	note("inner_fire_value", (fire["value"] as Label).text)
	check((fire["value"] as Label).text.begins_with("Ability"), "The ability row shows the ability's number (%s)" % (fire["value"] as Label).text)
	await screenshot("open")

	# Out of points: all greyed again.
	(screen.row_of(&"digger")["buy"] as Button).pressed.emit()
	(screen.row_of(&"lean_body")["buy"] as Button).pressed.emit()
	await wait_frames(2)
	var all_grey := true
	for u in UpgradeRules.all():
		all_grey = all_grey and (screen.row_of(u.id)["buy"] as Button).disabled
	check(all_grey and points.text.begins_with("0 upgrade points"), "Out of points every button is greyed (%s)" % points.text)
	var dig_why := screen.row_of(&"digger")["why"] as Label
	check(not dig_why.visible, "Being short of points is not repeated under every row")
	await screenshot("spent")

	# Tiers (owner request 2026-11-24): past five ranks the pips turn orange
	# one by one, then the next colour; all points may go into one upgrade.
	DebugConsole.execute("xp set %f" % LevelRules.xp_for_level(LevelRules.def().max_level))
	await wait_frames(2)
	check(LevelRules.level_for(d.experience.xp) == 100, "Level 100 can be reached")
	var claws_row := screen.row_of(&"strong_claws")
	var claws_buy := claws_row["buy"] as Button
	var claws_pips := claws_row["pips"] as RichTextLabel
	for i in 6:
		claws_buy.pressed.emit()
		await wait_frames(1)
	await wait_frames(2)
	check(int(d.experience.upgrades.get("strong_claws", 0)) == 6, "A sixth rank can be bought (%d)" % int(d.experience.upgrades.get("strong_claws", 0)))
	var orange := UpgradeScreen.tier_color(1).to_html()
	var green := UpgradeScreen.tier_color(0).to_html()
	note("pips_6", claws_pips.text)
	check(claws_pips.text.count(orange) == 1 and claws_pips.text.count(green) == 4, "Rank 6: one orange pip, four green")
	(screen.get_node("Panel/Box/Scroll") as ScrollContainer).ensure_control_visible(claws_buy)
	await wait_frames(3)
	await screenshot("tier2")
	var left := UpgradeRules.points_left(d.experience.xp, d.experience.upgrades)
	var before := d.def.bite_damage
	for i in left:
		claws_buy.pressed.emit()
		await wait_frames(1)
	await wait_frames(2)
	note("claws_ranks", d.experience.upgrades.get("strong_claws", 0))
	check(UpgradeRules.points_left(d.experience.xp, d.experience.upgrades) == 0, "Every point went into strong claws")
	check(d.def.bite_damage > before, "and every rank still added damage (%.1f → %.1f)" % [before, d.def.bite_damage])
	(screen.get_node("Panel/Box/Scroll") as ScrollContainer).ensure_control_visible(claws_buy)
	await wait_frames(3)
	await screenshot("all_in_one")
	d.experience.upgrades = {}
	d.regrow()
	DebugConsole.execute("xp set %f" % LevelRules.xp_for_level(4))

	# A reason about the upgrade itself is shown under its row.
	d.experience.upgrades["strong_claws"] = UpgradeRules.rank_cap(UpgradeRules.by_id(&"strong_claws"))
	await wait_frames(2)
	var claws_why := screen.row_of(&"strong_claws")["why"] as Label
	check(claws_why.visible and claws_why.text.contains("last rank"), "At the last rank the row says so (%s)" % claws_why.text)
	var panel: Control = screen.get_node("Panel")
	var view := m.get_viewport().get_visible_rect()
	note("panel_rect", [panel.get_global_rect(), view.size])
	if not is_headless():
		check(view.encloses(panel.get_global_rect()), "The panel fits on the screen")
	d.experience.upgrades.erase("strong_claws")

	# A new level says which key to press.
	DebugConsole.execute("xp add %f" % (LevelRules.xp_for_level(5) - d.experience.xp + 0.5))
	var lines := "\n".join(s.nesting.current_message())
	note("level_message", lines)
	check(lines.contains("press %s" % InputDefaults.key_name("upgrades")), "The level-up line says to press the key (%s)" % lines)

	# Esc closes it; the key opens and closes it.
	_key("ui_cancel")
	await wait_frames(3)
	check(not screen.is_open(), "Esc closes it")
	_key("upgrades")
	await wait_frames(3)
	_key("upgrades")
	await wait_frames(3)
	check(not screen.is_open(), "The key opens and closes it")


func _key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
