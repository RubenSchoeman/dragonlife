class_name RaidService
extends RefCounted
## The raid timers (server only; `Session.raids`). Once a second every
## built nest gets its raider (RaidRules.raider: the nearest held castle in
## range); a nest with one keeps a timer {castle, next raid time, raid
## count}. The timer starts when a castle first finds the nest, starts anew
## when another castle takes over, and goes when none raids it any more.
## `raid_warning` in-game hours before a raid the nest's players hear a war
## horn from the castle's way and get a HUD line, and the nest's home marker
## shows a raid sign until the raid is over. Timers are saved in
## castles.json under the raiding castle. `step` is the plain rule part
## (tests drive it); `server_tick` feeds it from the session and acts on its
## events. See docs/design/raids.md, "Timer and warning".

## Physics ticks between passes (once a second).
const EVERY := 60
## The horn is played this far from the hearer in the castle's way (m): far
## enough to sound distant, near enough to be heard (its reach is 400 m).
const HORN_DISTANCE := 150.0
const HORN := &"war_horn"

## A raid came: the march (task 3) takes it from here.
signal raid_started(nest: BuiltNest, site: CastleSite, count: int)

var session: Session
## Nest id -> {"castle": StringName, "next": float (WorldClock.seconds),
## "count": int (raids so far), "warned": bool}.
var timers := {}
## Timers from castles.json not matched to a nest yet (nest id -> {castle
## id: {next, count}}); the first pass takes those still right and drops
## the rest.
var _saved := {}
## Nest id -> [nest position, Array[CastleSite] within RaidRules.SEARCH].
var _near := {}
## Raids so far, warnings so far (tests, console).
var raids := 0
var warnings := 0


func _init(p_session: Session = null) -> void:
	session = p_session


# --- Rules ---------------------------------------------------------------------

## One pass at clock time `now` over `nests` (BuiltNest). `sites_near(pos,
## radius) -> Array[CastleSite]` finds castles, `garrison_of(site) ->
## CastleGarrison` their garrisons. Returns events in order, each
## {"type": "found" | "dropped" | "warn" | "raid", "nest": BuiltNest,
## "site": CastleSite (null for "dropped"), "count": raids before this one}.
## Sets each nest's `raid_warned` (the home marker's sign).
func step(now: float, nests: Array, sites_near: Callable, garrison_of: Callable, ratio: float,
		world_seed: int, day_length: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var alive := {}
	for n: BuiltNest in nests:
		alive[n.id] = true
		var near := _sites_of(n, sites_near)
		var gs := {}
		for s in near:
			gs[s.id] = garrison_of.call(s)
		var site := RaidRules.raider(n.position, near, gs, ratio)
		var t: Dictionary = timers.get(n.id, {})
		if site == null:
			if not t.is_empty():
				_drop(n, out)
			continue
		if t.is_empty() or t["castle"] != site.id:
			if not t.is_empty():
				_drop(n, out)
			var saved: Dictionary = (_saved.get(n.id, {}) as Dictionary).get(site.id, {})
			if not saved.is_empty():
				t = {"castle": site.id, "next": float(saved["next"]), "count": int(saved["count"]), "warned": false}
			else:
				t = {"castle": site.id, "count": 0, "warned": false,
						"next": RaidRules.next_time(now, world_seed, site.id, n.id, 0, site.def, day_length)}
			timers[n.id] = t
			out.append({"type": "found", "nest": n, "site": site, "count": int(t["count"])})
		var next: float = t["next"]
		if not t["warned"] and now >= next - RaidRules.warning_seconds(site.def, day_length):
			t["warned"] = true
			n.raid_warned = true
			out.append({"type": "warn", "nest": n, "site": site, "count": int(t["count"])})
		if now >= next:
			out.append({"type": "raid", "nest": n, "site": site, "count": int(t["count"])})
			t["count"] = int(t["count"]) + 1
			# From now, not from when it was due: a long pause (a server that was
			# off, fast forward) brings one raid, not a burst.
			t["next"] = RaidRules.next_time(now, world_seed, site.id, n.id, int(t["count"]), site.def, day_length)
			t["warned"] = false
			# The march (task 3) ends the raid; until then it is over at once.
			n.raid_warned = false
	for id: int in timers.keys():
		if not alive.has(id):
			timers.erase(id)
			_near.erase(id)
	_saved.clear()
	return out


func _drop(n: BuiltNest, out: Array[Dictionary]) -> void:
	timers.erase(n.id)
	n.raid_warned = false
	out.append({"type": "dropped", "nest": n, "site": null, "count": 0})


## The castles within RaidRules.SEARCH of a nest (kept while it stays put).
func _sites_of(n: BuiltNest, sites_near: Callable) -> Array[CastleSite]:
	var cached: Array = _near.get(n.id, [])
	if cached.is_empty() or not (cached[0] as Vector3).is_equal_approx(n.position):
		var found: Array[CastleSite] = []
		found.assign(sites_near.call(n.position, RaidRules.SEARCH))
		cached = [n.position, found]
		_near[n.id] = cached
	return cached[1]


## The timer of nest `id` ({} for none).
func timer_of(id: int) -> Dictionary:
	return timers.get(id, {})


## Moves nest `id`'s next raid to `at` (console). False without a timer.
func set_next(id: int, at: float) -> bool:
	var t: Dictionary = timers.get(id, {})
	if t.is_empty():
		return false
	t["next"] = at
	t["warned"] = false
	return true


# --- Saves ---------------------------------------------------------------------

## Adds "raids": {nest id: {"next", "count"}} to the castles.json record of
## each raiding castle (`castles`: GarrisonService.to_save()).
func add_to_save(castles: Dictionary) -> void:
	var all: Array = []  # [nest id, castle id, {next, count}]
	for id: int in _saved:
		if not timers.has(id):
			for castle: StringName in _saved[id]:
				all.append([id, castle, _saved[id][castle]])
	for id: int in timers:
		all.append([id, timers[id]["castle"], timers[id]])
	for e: Array in all:
		var id: int = e[0]
		var t: Dictionary = e[2]
		var key := String(e[1])
		var record: Dictionary = castles.get(key, {})
		var list: Dictionary = record.get("raids", {})
		list[str(id)] = {"next": snappedf(float(t["next"]), 0.01), "count": int(t["count"])}
		record["raids"] = list
		castles[key] = record


## Takes castles.json's content: the timers (matched to nests on the next
## pass; a nest gone, or raided by another castle now, drops its timer).
func from_save(castles: Dictionary) -> void:
	timers.clear()
	_saved.clear()
	_near.clear()
	for key: Variant in castles:
		var record: Variant = castles[key]
		if not record is Dictionary or not (record as Dictionary).get("raids", null) is Dictionary:
			continue
		var list: Dictionary = record["raids"]
		for nest: Variant in list:
			var e: Variant = list[nest]
			if not str(nest).is_valid_int() or not e is Dictionary:
				continue
			var id := str(nest).to_int()
			if not _saved.has(id):
				_saved[id] = {}
			_saved[id][StringName(str(key))] = {"next": float((e as Dictionary).get("next", 0.0)),
					"count": maxi(int((e as Dictionary).get("count", 0)), 0)}


# --- Server --------------------------------------------------------------------

## Server, every physics tick.
func server_tick(tick: int) -> void:
	if tick % EVERY != 0 or session == null or session.world == null or session.fauna.garrisons == null:
		return
	var t := Time.get_ticks_usec()
	update()
	PerfStats.since(&"raids", t)


## One pass now (also the console's).
func update() -> void:
	var world := session.world
	var garrisons := session.fauna.garrisons
	var castles := world.castle_sites()
	var near := func(pos: Vector3, radius: float) -> Array[CastleSite]:
		var found := castles.near(pos, radius)
		for s in garrisons.extra:
			if CastleSites.flat(s.centre, pos) <= radius:
				found.append(s)
		return found
	var events := step(world.clock.seconds, session.nesting.nests.values(), near, garrisons.garrison_of,
			session.settings.raids, world.world_seed, world.clock.day_length)
	var changed := false
	for e in events:
		var n: BuiltNest = e["nest"]
		match e["type"]:
			"found":
				print("[raid] castle %s will raid nest %d (next in %.1f days)" % [(e["site"] as CastleSite).id, n.id,
						(float(timers[n.id]["next"]) - world.clock.seconds) / world.clock.day_length])
			"dropped":
				print("[raid] nest %d is no longer raided" % n.id)
				changed = true
			"warn":
				warnings += 1
				warn(n, e["site"])
				changed = true
			"raid":
				raids += 1
				print("[raid] castle %s raids nest %d (raid %d)" % [(e["site"] as CastleSite).id, n.id, int(e["count"]) + 1])
				raid_started.emit(n, e["site"], int(e["count"]))
				changed = true
	if changed:
		session.nesting.mark_changed()


## The war horn: every player of nest `n` in the game hears it from the
## castle's way and is told.
func warn(n: BuiltNest, site: CastleSite) -> void:
	print("[raid] war horn: castle %s warns nest %d" % [site.id, n.id])
	for player: NetPlayer in session.players.values():
		if not n.belongs_to(player.player_name):
			continue
		var from := player.dragon.global_position
		var way := Vector3(site.centre.x - from.x, 0.0, site.centre.z - from.z)
		var dir := way.normalized() if way.length_squared() > 0.01 else Vector3.FORWARD
		session.cue_heard_by(player.peer_id, HORN, from + dir * HORN_DISTANCE + Vector3.UP * 20.0)
		session.nesting.tell(player.peer_id, PackedStringArray([warning_text(site, from)]), true)


## "A war horn sounds from the fort to the north-east. Raiders are coming
## to your nest." (`from`: where the hearer is).
static func warning_text(site: CastleSite, from: Vector3) -> String:
	var name := site.def.display_name.to_lower() if site.def.display_name != "" else String(site.def.id)
	var way := RaidRules.compass(from, site.centre)
	return "A war horn sounds from the %s%s. Raiders are coming to your nest." % [name, "" if way == "" else " to the " + way]


## The level a raid on `n` is sized by: the highest of its players' (those
## away: from their saved XP).
func level_of(n: BuiltNest) -> int:
	var levels: Array[int] = []
	for name in n.owners():
		var found := false
		for player: NetPlayer in session.players.values():
			if player.player_name == name:
				levels.append(player.dragon.experience.level())
				found = true
		if not found:
			var record: Dictionary = session.saved_player(name)
			levels.append(LevelRules.level_for(float(record.get("xp", 0.0))))
	return RaidRules.level_of(levels)


## What the console shows about nest `n`'s raids.
func describe(n: BuiltNest) -> String:
	var t: Dictionary = timers.get(n.id, {})
	if t.is_empty():
		return "Nest %d: no castle raids it%s" % [n.id, " (raids are off in this world)" if session.settings.raids <= 0.0 else ""]
	var garrisons := session.fauna.garrisons
	var site := garrisons.find(t["castle"])
	if site == null:
		return "Nest %d: raided by %s (not found)" % [n.id, t["castle"]]
	var clock := session.world.clock
	var left := float(t["next"]) - clock.seconds
	var size := RaidRules.group_size(level_of(n), session.settings.raids, garrisons.garrison_of(site), site.def)
	return "Nest %d: raided by %s %s, %.0f m %s; raid %d in %.2f days (%.0f s)%s; %d raiders (level %d)" % [n.id, site.def.id, site.id,
			CastleSites.flat(site.centre, n.position), RaidRules.compass(n.position, site.centre), int(t["count"]) + 1,
			left / clock.day_length, left / maxf(clock.rate(), 0.001), ", horn sounded" if t["warned"] else "", size, level_of(n)]
