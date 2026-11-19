extends GutTest
## RaidService's timers: found, warned, raided, handed over, dropped, saved.
## See docs/design/raids.md, "Timer and warning".

const DAY := 1200.0
const SEED := 77

var sites: Array[CastleSite] = []
var garrisons := {}


func before_each() -> void:
	sites = []
	garrisons = {}


func _site(id: StringName, x: float, style: StringName = &"fort") -> CastleSite:
	var s := CastleSite.new()
	s.def = CastleDef.by_id(style)
	s.id = id
	s.footprint = s.def.footprint
	s.centre = Vector3(x, 20.0, 0.0)
	sites.append(s)
	return s


func _nest(id: int, x: float) -> BuiltNest:
	var n := BuiltNest.new()
	n.id = id
	n.owner = "p%d" % id
	n.species = &"fire"
	n.position = Vector3(x, 10.0, 0.0)
	return n


func _near(pos: Vector3, radius: float) -> Array[CastleSite]:
	var out: Array[CastleSite] = []
	for s in sites:
		if CastleSites.flat(s.centre, pos) <= radius:
			out.append(s)
	return out


func _garrison(s: CastleSite) -> CastleGarrison:
	if not garrisons.has(s.id):
		garrisons[s.id] = CastleGarrison.of(s)
	return garrisons[s.id]


func _step(r: RaidService, now: float, nests: Array, ratio: float = 1.0) -> Array[Dictionary]:
	return r.step(now, nests, _near, _garrison, ratio, SEED, DAY)


func _types(events: Array[Dictionary]) -> Array:
	return events.map(func(e: Dictionary) -> String: return e["type"])


func test_found_warned_raided_and_again() -> void:
	var fort := _site(&"f", 0.0)
	var n := _nest(1, 800.0)
	var r := RaidService.new()
	var ev := _step(r, 100.0, [n])
	assert_eq(_types(ev), ["found"])
	var t := r.timer_of(1)
	assert_eq(t["castle"], &"f")
	assert_eq(int(t["count"]), 0)
	var next: float = t["next"]
	assert_eq(next, RaidRules.next_time(100.0, SEED, &"f", 1, 0, fort.def, DAY))
	assert_between(next - 100.0, 2.0 * DAY, 4.0 * DAY, "2-4 days of peace first")
	var warn := RaidRules.warning_seconds(fort.def, DAY)
	assert_eq(_types(_step(r, next - warn - 1.0, [n])), [], "quiet until an hour before")
	assert_false(n.raid_warned)
	assert_eq(_types(_step(r, next - warn, [n])), ["warn"])
	assert_true(n.raid_warned, "the home marker's sign")
	assert_eq(_types(_step(r, next - 1.0, [n])), [], "warned once")
	ev = _step(r, next, [n])
	assert_eq(_types(ev), ["raid"])
	assert_eq(int(ev[0]["count"]), 0)
	assert_eq(ev[0]["site"], fort)
	assert_false(n.raid_warned, "over (task 2: at once)")
	assert_eq(int(r.timer_of(1)["count"]), 1)
	assert_eq(float(r.timer_of(1)["next"]), RaidRules.next_time(next, SEED, &"f", 1, 1, fort.def, DAY))


func test_long_pause_brings_one_raid() -> void:
	_site(&"f", 0.0)
	var n := _nest(1, 500.0)
	var r := RaidService.new()
	_step(r, 0.0, [n])
	var ev := _step(r, 30.0 * DAY, [n])
	assert_eq(_types(ev), ["warn", "raid"])
	assert_gt(float(r.timer_of(1)["next"]), 32.0 * DAY - 1.0, "the next counts from now")


func test_cleared_castle_hands_the_nest_on() -> void:
	var a := _site(&"a", 0.0)
	_site(&"b", 1400.0, &"castle")
	var n := _nest(2, 1000.0)  # b 400 m, a 1000 m
	var r := RaidService.new()
	_step(r, 0.0, [n])
	assert_eq(r.timer_of(2)["castle"], &"b")
	r.set_next(2, 10.0)
	_step(r, 10.0, [n])
	assert_eq(int(r.timer_of(2)["count"]), 1)
	_garrison(sites[1]).empty()
	var ev := _step(r, 20.0, [n])
	assert_eq(_types(ev), ["dropped", "found"])
	assert_eq(r.timer_of(2)["castle"], &"a")
	assert_eq(int(r.timer_of(2)["count"]), 0, "a new raider starts counting again")
	assert_eq(float(r.timer_of(2)["next"]), RaidRules.next_time(20.0, SEED, &"a", 2, 0, a.def, DAY))
	_garrison(a).empty()
	assert_eq(_types(_step(r, 30.0, [n])), ["dropped"], "both cleared: no more raids")
	assert_true(r.timer_of(2).is_empty())


func test_raids_off_and_gone_nests_drop() -> void:
	_site(&"f", 0.0)
	var n := _nest(1, 500.0)
	var far := _nest(2, 1700.0)
	var r := RaidService.new()
	assert_eq(_types(_step(r, 0.0, [n, far])), ["found"], "the far nest is out of range")
	r.set_next(1, 1.0)
	_step(r, 0.0, [n])
	assert_true(n.raid_warned)
	assert_eq(_types(_step(r, 0.5, [n], 0.0)), ["dropped"], "raids turned off")
	assert_false(n.raid_warned, "no sign without a raid")
	_step(r, 1.0, [n])
	assert_false(r.timer_of(1).is_empty())
	_step(r, 2.0, [])
	assert_true(r.timer_of(1).is_empty(), "nest gone")


func test_saved_under_the_castle_and_loaded() -> void:
	_site(&"f", 0.0)
	_site(&"g", 3000.0)
	var n := _nest(1, 500.0)
	var m := _nest(2, 2600.0)
	var r := RaidService.new()
	_step(r, 0.0, [n, m])
	r.set_next(1, 5000.0)
	_step(r, 1.0, [n, m])
	var castles := {"f": {"garrison": {"footman": 2}}}
	r.add_to_save(castles)
	assert_eq(int(castles["f"]["garrison"]["footman"]), 2, "the garrison record kept")
	assert_eq(float(castles["f"]["raids"]["1"]["next"]), 5000.0)
	assert_eq(int(castles["f"]["raids"]["1"]["count"]), 0)
	assert_true(castles.has("g"), "a castle with only raids gets a record")
	# Through JSON, as on disk.
	var back: Dictionary = JSON.parse_string(JSON.stringify(castles))
	var gone := _nest(3, 400.0)
	back["f"]["raids"]["3"] = {"next": 9.0, "count": 4}  # a nest that no longer exists
	back["g"]["raids"]["1"] = {"next": 9.0, "count": 4}  # not g's any more
	var loaded := RaidService.new()
	loaded.from_save(back)
	var saved_again := {}
	loaded.add_to_save(saved_again)
	assert_eq(float(saved_again["f"]["raids"]["1"]["next"]), 5000.0, "kept if saved before the first pass")
	assert_true(saved_again["g"]["raids"].has("1"), "both claims kept until a pass picks one")
	var ev := _step(loaded, 2.0, [n, m])
	assert_eq(_types(ev), ["found", "found"])
	assert_eq(float(loaded.timer_of(1)["next"]), 5000.0, "the saved time, not a new one")
	assert_eq(loaded.timer_of(1)["castle"], &"f")
	assert_almost_eq(float(loaded.timer_of(2)["next"]), float(r.timer_of(2)["next"]), 0.01)
	assert_true(loaded.timer_of(3).is_empty())
	var after := {}
	loaded.add_to_save(after)
	assert_false((after["f"]["raids"] as Dictionary).has("3"), "dropped on load")
	assert_eq((after["g"]["raids"] as Dictionary).size(), 1, "only nest 2")


func test_warning_text() -> void:
	var s := _site(&"f", 0.0)
	assert_eq(RaidService.warning_text(s, Vector3(-500, 0, 500)),
			"A war horn sounds from the fort to the north-east. Raiders are coming to your nest.")
