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
## events. When a raid comes with a player near the nest, `march` sends a
## party out of the castle's gate (GarrisonService.send_raid); it attacks
## the nest's eggs and young, its mate, its players (`ranks`), turns for
## home by RaidRules.turn_home and folds back into the garrison. With
## nobody near, `settle_away` works the raid out at once (RaidRules.settle).
## See docs/design/raids.md, "Timer and warning", "March and attack" and
## "Off-screen raids".

## Physics ticks between passes (once a second).
const EVERY := 60
## The horn is played this far from the hearer in the castle's way (m): far
## enough to sound distant, near enough to be heard (its reach is 400 m).
const HORN_DISTANCE := 150.0
const HORN := &"war_horn"

## A raid came (`march` sends the party).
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
## Raid parties out now: party id -> {"id", "nest" (id), "castle" (site id),
## "size", "members" (creature ids still out), "back" (home again), "struck"
## (eggs and young struck down), "start", "at_nest" (clock seconds; INF
## before the first gets there), "home" (turned for home), "why"}.
var parties := {}
var _next_party := 1
## Net id -> {nest id: RaidRules rank} of the dragons raiders go for (the
## nests with a party out); made each pass.
var ranks := {}
## Parties sent, and ended (tests, console).
var marches := 0
var ended := 0
## Raids settled with nobody near (tests, console), and the last result:
## {"nest", "castle", "roles", "raiders_win", "lost" (roles), "mate_before",
## "mate_after", "taken" (stage id or ""), "text"}.
var settled := 0
var last_settled := {}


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
			# Over at once unless a party marches (`march` puts the sign back).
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


## Moves nest `id`'s next raid to `at` (console). A horn already sounded
## stands when the raid comes sooner (no second horn). False without a timer.
func set_next(id: int, at: float) -> bool:
	var t: Dictionary = timers.get(id, {})
	if t.is_empty():
		return false
	t["warned"] = t["warned"] and at <= float(t["next"])
	t["next"] = at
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
				if _player_near(n.position, GarrisonService.ENTER):
					march(n, e["site"])
				else:
					settle_away(n, e["site"], int(e["count"]))
				changed = true
	if _step_parties(world.clock.seconds):
		changed = true
	if _pass_news():
		changed = true
	if changed:
		session.nesting.mark_changed()


# --- March and attack (docs/design/raids.md) -----------------------------------

## Sends a party from `site` against nest `n` (server). Only while a player
## is within GarrisonService.ENTER of the nest (task 4 settles the others),
## one party per nest at a time. Returns the party id (0: none went).
func march(n: BuiltNest, site: CastleSite) -> int:
	for p: Dictionary in parties.values():
		if p["nest"] == n.id:
			return 0
	if not _player_near(n.position, GarrisonService.ENTER):
		return 0
	var garrisons := session.fauna.garrisons
	var size := RaidRules.group_size(level_of(n), session.settings.raids, garrisons.garrison_of(site), site.def)
	var id := _next_party
	_next_party += 1
	var men := garrisons.send_raid(site, id, n.id, n.position, size)
	if men.is_empty():
		return 0
	var members: Array[int] = []
	for c in men:
		members.append(c.id)
	parties[id] = {"id": id, "nest": n.id, "castle": site.id, "size": men.size(), "members": members, "back": 0,
			"struck": 0, "start": session.world.clock.seconds, "at_nest": INF, "home": false, "why": ""}
	marches += 1
	n.raid_warned = true
	print("[raid] party %d of %d leaves castle %s for nest %d" % [id, men.size(), site.id, n.id])
	_update_ranks()
	return id


## A raid on nest `n` with no player within GarrisonService.ENTER of it
## (server): nothing is spawned. The party the castle would send (its men
## not in the game) fights the mate by RaidRules.settle: raiders lost are
## struck off the garrison, the mate is hurt, a won raid takes the youngest
## egg or young. The nest's players are told now when one is in the game,
## else when one comes back (`BuiltNest.raid_news`). `count`: raids before
## this one. Returns `last_settled` ({} when no party could go).
func settle_away(n: BuiltNest, site: CastleSite, count: int) -> Dictionary:
	var garrisons := session.fauna.garrisons
	var size := RaidRules.group_size(level_of(n), session.settings.raids, garrisons.garrison_of(site), site.def)
	var roles := RaidRules.party_roles(garrisons.garrison_of(site).roles(), garrisons.unspawned(site), size)
	if roles.is_empty():
		print("[raid] castle %s has nobody free to raid nest %d" % [site.id, n.id])
		return {}
	var guard: Guardian = null
	var mate_def: DragonDef = null
	var health := 0.0
	var full := 0.0
	if n.has_mate():
		for owner in n.owners():
			var g := session.mates.mate_of(owner)
			if g != null and g.nest_id == n.id:
				guard = g
		mate_def = DragonDef.load_by_id(StringName(str(n.mate.get("species", n.species))))
		if guard != null:
			health = guard.dragon.vitals.health.value
			full = guard.dragon.vitals.health.max_value
		elif mate_def != null:
			full = mate_def.max_health * GrowthRules.adult(GrowthRules.stages()).health
			# Healed since it was last hurt (a mate at home is fed).
			health = MateService.health_now(n, mate_def, full, session.world.clock.seconds)
	var r := RaidRules.settle(roles.size(), RaidRules.party_power(roles), RaidRules.mate_power(mate_def, health), full,
			hash([session.world.world_seed, String(site.id), n.id, count]), _in_tree(n.position))
	var lost: Array[StringName] = []
	for i: int in r["lost"]:
		lost.append(roles[i])
	garrisons.strike_off(site, lost)
	var after := health
	var loss: float = r["mate_loss"]
	if loss > 0.0 and health > 0.0:
		after = maxf(health - loss, minf(health, full * RaidRules.MATE_FLOOR))
		after = maxf(after, 1.0)
		if guard != null:
			guard.dragon.vitals.health.set_value(after)
		MateService.keep_health(n, after, session.world.clock.seconds)
	var taken := &""
	if r["raiders_win"]:
		var i := RaidRules.victim(n.young)
		if i >= 0:
			taken = session.brood.take(n, n.young[i])
	var mate_word := ""
	if health > 0.0:
		var hurt := after < health - 0.5
		mate_word = ("hurt" if hurt else "") if r["raiders_win"] else ("won hurt" if hurt else "won")
	var lost_word := "" if taken == &"" else ("egg" if taken == &"egg" else ("hatchling" if taken == &"hatchling" else "young one"))
	var castle := site.def.display_name.to_lower() if site.def.display_name != "" else String(site.def.id)
	var text := RaidRules.away_text(castle, r["raiders_win"], lost_word, mate_word, lost.size(), roles.size())
	settled += 1
	last_settled = {"nest": n.id, "castle": site.id, "roles": roles, "raiders_win": r["raiders_win"], "lost": lost,
			"mate_before": health, "mate_after": after, "taken": taken, "text": text}
	print("[raid] nobody near nest %d: %d raiders of %s against %s: %s; %d raiders lost, mate %.0f -> %.0f, took %s" % [n.id,
			roles.size(), site.id, "its mate" if health > 0.0 else "no mate", "raiders win" if r["raiders_win"] else "the mate wins",
			lost.size(), health, after, taken if taken != &"" else "nothing"])
	n.raid_news.append(text)
	_pass_news()
	session.nesting.mark_changed()
	return last_settled


## Tells the players of each nest with raid news that are in the game, and
## forgets the news told. True when any was told.
func _pass_news() -> bool:
	var any := false
	for n: BuiltNest in session.nesting.nests.values():
		if n.raid_news.is_empty():
			continue
		var told := false
		for player: NetPlayer in session.players.values():
			if n.belongs_to(player.player_name):
				session.nesting.tell(player.peer_id, n.raid_news, true)
				told = true
		if told:
			n.raid_news = PackedStringArray()
			any = true
	return any


## Whether a player's dragon is within `radius` (m, flat) of `pos`.
func _player_near(pos: Vector3, radius: float) -> bool:
	for player: NetPlayer in session.players.values():
		if CastleSites.flat(player.body.global_position, pos) <= radius:
			return true
	return false


## The party out against nest `id` ({} = none).
func party_of(nest_id: int) -> Dictionary:
	for p: Dictionary in parties.values():
		if p["nest"] == nest_id:
			return p
	return {}


## A raider of party `party` struck down dragon `net_id` (FaunaService):
## counted when it was an egg or young of the raided nest.
func struck(party: int, net_id: int) -> void:
	var p: Dictionary = parties.get(party, {})
	if not p.is_empty() and int((ranks.get(net_id, {}) as Dictionary).get(p["nest"], -1)) == RaidRules.RANK_YOUNG:
		p["struck"] = int(p["struck"]) + 1


## The dragons raiders go for: eggs and young, the mate, the players of
## each nest with a party out that has not turned for home.
func _update_ranks() -> void:
	ranks.clear()
	for p: Dictionary in parties.values():
		if p["home"]:
			continue
		var n: BuiltNest = session.nesting.nests.get(p["nest"])
		if n == null:
			continue
		for y in session.brood.of_nest(n.id):
			_rank(y.dragon, n.id, RaidRules.RANK_YOUNG)
		for owner in n.owners():
			var g := session.mates.mate_of(owner)
			if g != null and g.nest_id == n.id:
				_rank(g.dragon, n.id, RaidRules.RANK_MATE)
		for player: NetPlayer in session.players.values():
			if n.belongs_to(player.player_name):
				_rank(player.dragon, n.id, RaidRules.RANK_PLAYER)


func _rank(d: Dragon, nest_id: int, rank: int) -> void:
	if d == null or d.vitals.dead:
		return
	if not ranks.has(d.net_id):
		ranks[d.net_id] = {}
	ranks[d.net_id][nest_id] = rank


## Whether any target of nest `n` is within RaidRules.AREA of it.
func _targets_left(n: BuiltNest) -> bool:
	for net_id: int in ranks:
		if not (ranks[net_id] as Dictionary).has(n.id):
			continue
		var d: Dragon = session.dragons.get(net_id)
		if d != null and not d.vitals.dead and CastleSites.flat(d.global_position, n.position) <= RaidRules.AREA:
			return true
	return false


## Once a second: each party's members still out; it turns for home when
## RaidRules.turn_home says so (the nest's players are told); raiders back
## in their castle's walls fold back into its garrison; with nobody within
## GarrisonService.LEAVE of the nest or of any of them they all are home at
## once. A party with nobody left out is over: the raid sign goes. Returns
## true when a party ended.
func _step_parties(now: float) -> bool:
	if parties.is_empty():
		ranks.clear()
		return false
	_update_ranks()
	var garrisons := session.fauna.garrisons
	var sim := garrisons.sim
	var any_ended := false
	for id: int in parties.keys():
		var p: Dictionary = parties[id]
		var n: BuiltNest = session.nesting.nests.get(p["nest"])
		var site := garrisons.find(p["castle"])
		var out: Array[Creature] = []
		for cid: int in p["members"]:
			var c := sim.get_creature(cid)
			if c != null and c.raid == id:
				out.append(c)
		var dead := int(p["size"]) - out.size() - int(p["back"])
		if n != null and p["at_nest"] == INF:
			for c in out:
				if CastleSites.flat(c.position, n.position) <= RaidRules.AT_NEST * 2.0:
					p["at_nest"] = now
					print("[raid] party %d is at nest %d" % [id, n.id])
					break
		if not p["home"]:
			var why := "the nest is gone" if n == null or site == null else "raids are off" if session.settings.raids <= 0.0 else RaidRules.turn_home(int(p["size"]), dead, int(p["struck"]),
					now - float(p["at_nest"]) if p["at_nest"] != INF else INF, now - float(p["start"]),
					_targets_left(n), site.def, session.world.clock.day_length)
			if why != "":
				p["home"] = true
				p["why"] = why
				for c in out:
					c.raid_home = true
					c.target = 0
				print("[raid] party %d turns for home: %s (%d dead, %d struck down)" % [id, why, dead, int(p["struck"])])
				if n != null:
					_tell_nest(n, "The raiders turn for home." if dead == 0 else "The raiders turn for home, %d of %d dead." % [dead, int(p["size"])])
		var fold_all := site == null or not _anyone_near(n, out)
		var still: Array[int] = []
		for c in out:
			if fold_all or (c.raid_home and site.covers(c.position.x, c.position.z)):
				if fold_all:
					garrisons.fold_raider(c)
				else:
					garrisons.home_from_raid(site, c)
				p["back"] = int(p["back"]) + 1
			else:
				still.append(c.id)
		p["members"] = still
		if still.is_empty():
			parties.erase(id)
			ended += 1
			any_ended = true
			print("[raid] party %d is over: %d home, %d dead, %d struck down" % [id, int(p["back"]), dead, int(p["struck"])])
			if n != null and party_of(n.id).is_empty():
				n.raid_warned = false
	if any_ended:
		_update_ranks()
		garrisons.update_losses()
	return any_ended


## Whether a player is within GarrisonService.LEAVE of nest `n` or of a
## raider of `out`.
func _anyone_near(n: BuiltNest, out: Array[Creature]) -> bool:
	if n != null and _player_near(n.position, GarrisonService.LEAVE):
		return true
	for c in out:
		if _player_near(c.position, GarrisonService.LEAVE):
			return true
	return false


## Tells every player of nest `n` in the game.
func _tell_nest(n: BuiltNest, line: String) -> void:
	for player: NetPlayer in session.players.values():
		if n.belongs_to(player.player_name):
			session.nesting.tell(player.peer_id, PackedStringArray([line]), true)


## The war horn: every player of nest `n` in the game hears it from the
## castle's way and is told.
func warn(n: BuiltNest, site: CastleSite) -> void:
	print("[raid] war horn: castle %s warns nest %d" % [site.id, n.id])
	for player: NetPlayer in session.players.values():
		if not n.belongs_to(player.player_name):
			continue
		var from := player.body.global_position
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
			if player.player_name == name and player.dragon != null:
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
		return "Nest %d: no castle raids it%s%s" % [n.id, " (raids are off in this world)" if session.settings.raids <= 0.0 else "", describe_party(n)]
	var garrisons := session.fauna.garrisons
	var site := garrisons.find(t["castle"])
	if site == null:
		return "Nest %d: raided by %s (not found)" % [n.id, t["castle"]]
	var clock := session.world.clock
	var left := float(t["next"]) - clock.seconds
	var size := RaidRules.group_size(level_of(n), session.settings.raids, garrisons.garrison_of(site), site.def)
	var text := "Nest %d: raided by %s %s, %.0f m %s; raid %d in %.2f days (%.0f s)%s; %d raiders (level %d)" % [n.id, site.def.id, site.id,
			CastleSites.flat(site.centre, n.position), RaidRules.compass(n.position, site.centre), int(t["count"]) + 1,
			left / clock.day_length, left / maxf(clock.rate(), 0.001), ", horn sounded" if t["warned"] else "", size, level_of(n)]
	return text + describe_party(n)


## "; a party of 6 is out: 4 marching, 1 dead, 1 home; ..." ("" = none).
func describe_party(n: BuiltNest) -> String:
	var p := party_of(n.id)
	if p.is_empty():
		return ""
	var out: int = (p["members"] as Array).size()
	var dead := int(p["size"]) - out - int(p["back"])
	var where := "going home (%s)" % p["why"] if p["home"] else ("at the nest" if p["at_nest"] != INF else "marching")
	return "\nA party of %d from %s is out: %d %s, %d dead, %d home; %d eggs or young struck down" % [int(p["size"]), p["castle"],
			out, where, dead, int(p["back"]), int(p["struck"])]


## Whether a nest at `pos` is up an ancient tree's crown.
func _in_tree(pos: Vector3) -> bool:
	var tree := session.world.ancient_trees().covering(pos.x, pos.z)
	return tree != null and tree.in_crown(pos + Vector3.UP * 0.5)

