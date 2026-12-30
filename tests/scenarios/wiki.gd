extends Scenario
## Owner request 2026-11-27: the player wiki in the game. Esc opens the pause
## menu; Wiki opens the wiki at its home page with the contents beside it;
## a page from the contents, a link to another page's heading, Back, a
## search, Home; the game's keys do nothing while it is open; Esc closes it
## back to the pause menu, and Esc again plays.
## Real renderer: `tools/screenshot.sh wiki` (home, page, search).
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := ["visual"]


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var m := main()
	check(dragon() != null and await wait_for_landing(60.0), "the dragon lands")
	var pause := m.pause_menu
	var steered := m.controller.enabled
	_key("ui_cancel")
	await wait_frames(3)
	check(pause.is_open(), "Esc opens the pause menu")
	var button := pause.find_child("WikiButton", true, false) as Button
	check(button != null, "the pause menu has a Wiki button")
	if button == null:
		return
	button.pressed.emit()
	await wait_frames(3)
	var wiki := pause.wiki
	check(wiki.is_open(), "Wiki opens the wiki")
	check(not (pause.get_node("Back/Panel") as Control).visible, "in place of the menu's buttons")
	check(wiki.current_page() == WikiPages.HOME, "at the home page: %s" % wiki.current_page())
	check(wiki.shown_text().contains("DragonLife wiki"), "the home page is drawn")
	check(not wiki.shown_text().contains("**") and not wiki.shown_text().contains("]("), "without Markdown marks")
	var listed := wiki.listed_pages()
	note("pages_listed", listed.size())
	check(listed.size() == wiki.pages.files().size(), "the contents list every page (%d)" % listed.size())
	check(listed.has("controls.md") and listed.has("food-and-hunting.md"), "controls and food are listed")
	await screenshot("home")

	# A page from the contents.
	(wiki.find_child("Page_survival", true, false) as Button).pressed.emit()
	await wait_frames(2)
	check(wiki.current_page() == "survival.md", "a contents button opens its page")
	check(wiki.shown_text().contains("Health") and wiki.shown_text().contains("Stamina"), "the page's table is drawn")
	await screenshot("page")

	# A link to a heading on another page, then Back.
	check(wiki.follow("food-and-hunting.md#the-hunt-sense") or wiki.follow("food-and-hunting.md"), "a link opens another page")
	await wait_frames(2)
	check(wiki.current_page() == "food-and-hunting.md", "the linked page shows")
	check(wiki.can_go_back(), "Back is offered")
	(wiki.find_child("BackButton", true, false) as Button).pressed.emit()
	await wait_frames(2)
	check(wiki.current_page() == "survival.md", "Back returns to the page before")
	check(not wiki.follow("https://example.com"), "a link out of the wiki goes nowhere")
	check(wiki.follow("#health"), "a link on the page jumps to its heading")

	# Search.
	wiki.search("fire breath")
	await wait_frames(2)
	var found := wiki.listed_pages()
	note("search_fire_breath", found)
	check(not found.is_empty(), "a search lists pages (%d)" % found.size())
	await screenshot("search")
	if not found.is_empty():
		(wiki.find_child("Page_" + found[0].get_basename(), true, false) as Button).pressed.emit()
		await wait_frames(2)
		check(wiki.current_page() == found[0], "a result opens its page")
	wiki.search("")
	await wait_frames(1)
	check(wiki.listed_pages().size() == wiki.pages.files().size(), "an empty search shows the contents again")
	(wiki.find_child("HomeButton", true, false) as Button).pressed.emit()
	check(wiki.current_page() == WikiPages.HOME, "Home goes home")

	# The game's keys do nothing; Esc closes it back to the menu.
	_key("upgrades")
	await wait_frames(3)
	check(not m.upgrade_screen.is_open(), "the upgrade key does nothing under the wiki")
	_key("ui_cancel")
	await wait_frames(3)
	check(not wiki.is_open() and pause.is_open(), "Esc closes the wiki, back to the pause menu")
	check((pause.get_node("Back/Panel") as Control).visible, "with its buttons")
	_key("ui_cancel")
	await wait_frames(3)
	check(not pause.is_open(), "Esc again closes the pause menu")
	check(m.controller.enabled == steered, "the dragon is steered as before")


func _key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
