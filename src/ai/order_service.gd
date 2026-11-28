class_name OrderService
extends RefCounted
## Orders to a player's family (server; `Session.orders`). EmoteService
## hands it every order from the radial menu: it sets the order of the
## targeted mate or young (or, for an `all_` order, of every mate and
## walking young of the sender's nest within reach), writes it into their
## nest records (saved) and their brains, and tells the sender. It keeps
## the hurt log (who hurt which dragon, what each dragon struck, for
## HostileRules.GRUDGE seconds) and names the hostile a dragon told to
## attack goes for (`hostile_for`).
## See docs/design/kin.md, decision 9 and "Task c3 — plan".

## Physics ticks between prunes of the hurt log.
const PRUNE_EVERY := 120

var session: Session
## Orders set (tests, the console) and the last line told.
var given := 0
var last_line := ""
## Victim net id -> {hostile key: server seconds}; attacker net id ->
## {key of what it struck: server seconds}.
var _hurt := {}
var _struck := {}


func _init(p_session: Session = null) -> void:
	session = p_session


func server_tick(tick: int) -> void:
	if tick % PRUNE_EVERY != 0:
		return
	var now := session.server_seconds()
	for log: Dictionary in [_hurt, _struck]:
		for id: int in log.keys():
			var keys: Dictionary = log[id]
			for k: int in keys.keys():
				if not HostileRules.remembered(float(keys[k]), now):
					keys.erase(k)
			if keys.is_empty():
				log.erase(id)


## Server: dragon `victim` (net id) was hurt by `key` (HostileRules key).
func note_hurt(victim: int, key: int) -> void:
	if key == 0 or victim == 0:
		return
	if not _hurt.has(victim):
		_hurt[victim] = {}
	_hurt[victim][key] = session.server_seconds()


## Server: body `attacker` (net id) struck `key`.
func note_struck(attacker: int, key: int) -> void:
	if key == 0 or attacker == 0:
		return
	if not _struck.has(attacker):
		_struck[attacker] = {}
	_struck[attacker][key] = session.server_seconds()


## Server: a dragon `attacker` (or null: an animal or the world) hurt `target`.
func note_blow(target: PlayerBody, attacker: PlayerBody) -> void:
	if attacker == null or target == null:
		return
	if target is Dragon:
		note_hurt(target.net_id, HostileRules.body_key(attacker.net_id))
	note_struck(attacker.net_id, HostileRules.body_key(target.net_id))


## Server: `peer`'s player gives order `emote` with the dragon `target` (a
## family dragon, checked by EmoteService). Returns the line told.
func give(player: NetPlayer, emote: StringName, target: int) -> String:
	var order := OrderRules.of_emote(emote)
	var line := ""
	if order == &"":
		return line
	var n := session.nesting.nest_of(player.player_name)
	if EmoteRules.is_all(emote):
		var count := 0
		if n != null and player.dragon != null:
			var from := player.dragon.global_position
			var g := session.mates.mate_of(n.owner)
			if g != null and g.nest_id == n.id and g.dragon.global_position.distance_to(from) <= EmoteRules.ORDER_RANGE:
				set_mate(n, order, player.player_name)
				count += 1
			for y in session.brood.of_nest(n.id):
				if OrderRules.obeys(y.dragon.is_egg(), y.leaving) and y.dragon.global_position.distance_to(from) <= EmoteRules.ORDER_RANGE:
					set_young(n, y, order, player.player_name)
					count += 1
		if n != null and player.dragon != null:
			for p: NetPlayer in session.players.values():
				if p.player_name == n.other_of(player.player_name) and p.dragon != null \
						and p.dragon.global_position.distance_to(player.dragon.global_position) <= EmoteRules.ORDER_RANGE:
					session.nesting.tell(p.peer_id, PackedStringArray(["%s: %s" % [player.player_name, EmoteRules.icon(emote)]]))
					count += 1
		line = "Your family %s (%d)." % [OrderRules.label(order), count] if count > 0 else "None of your family is near enough to hear you."
	else:
		line = _give_one(player, n, order, target)
	if line != "":
		last_line = line
		session.nesting.tell(player.peer_id, PackedStringArray([line]))
	return line


func _give_one(player: NetPlayer, n: BuiltNest, order: StringName, target: int) -> String:
	if n != null:
		var g := session.mates.mate_of(n.owner)
		if g != null and g.nest_id == n.id and g.dragon.net_id == target:
			set_mate(n, order, player.player_name)
			return "Your mate %s." % OrderRules.label(order)
		var y := session.brood.of_dragon(target)
		if y != null and y.nest_id == n.id:
			if y.dragon.is_egg():
				return "An egg cannot follow you."
			if y.leaving:
				return "It is grown and leaves the nest."
			set_young(n, y, order, player.player_name)
			return "Your young one %s." % OrderRules.label(order)
	for w: WildDragon in session.wild.wild.values():
		if w.dragon != null and w.dragon.net_id == target:
			return "It follows you until it settles at your nest."
	return ""


## Server: the mate of nest `n` takes `order` from the player `by` (in
## the game or not).
func set_mate(n: BuiltNest, order: StringName, by: String = "") -> void:
	if not n.has_mate():
		return
	var g := session.mates.mate_of(n.owner)
	var at := g.pilot.position if g != null else Vector3.INF
	OrderRules.write(n.mate, order, at, by)
	if g != null:
		g.brain.set_order(order, at, by)
	given += 1
	session.nesting.mark_changed()


## Server: the young `y` (in the game) of nest `n` takes `order` from the player `by`.
func set_young(n: BuiltNest, y: NestYoung, order: StringName, by: String = "") -> void:
	var rec := n.young_by_id(y.young_id)
	if rec.is_empty():
		return
	var at := y.pilot.position
	OrderRules.write(rec, order, at, by)
	y.brain.set_order(order, at, by)
	given += 1
	session.nesting.mark_changed()


## Where the dragon of a saved record (`rec`: a mate dict or a young
## record of nest `n`) belongs now (OrderRules.anchor), and whether that is
## by its player (following it): [Vector3, bool].
func anchor_of(n: BuiltNest, rec: Dictionary) -> Array:
	var order := OrderRules.read(rec)
	var by := OrderRules.read_by(rec)
	var od := owner_dragon(by if by != "" else n.owner) if OrderRules.follows(order) else null
	var at := OrderRules.anchor(order, n.position, OrderRules.read_stay(rec), od.global_position if od != null else Vector3.INF, od != null)
	return [at, od != null and at != n.position]


## The dragon of the player named `owner` in the game, alive and hatched, or null.
func owner_dragon(owner: String) -> Dragon:
	for p: NetPlayer in session.players.values():
		if p.player_name == owner:
			var d := p.dragon
			return d if d != null and not d.vitals.dead and not d.is_egg() else null
	return null


## Server: the hostile (HostileRules key; 0 = none) a family dragon of
## `owner` told to attack goes for; `current` the one it fights now.
func hostile_for(owner: String, current: int) -> int:
	var od := owner_dragon(owner)
	if od == null:
		return 0
	var player: NetPlayer = session.players.get(od.owner_peer)
	var family := session.emotes.family_of(player) if player != null else PackedInt32Array()
	var ours := {od.net_id: true}
	for id in family:
		ours[id] = true
	var now := session.server_seconds()
	var struck: Dictionary = _struck.get(od.net_id, {})
	var hurt := {}
	for id: int in ours:
		var log: Dictionary = _hurt.get(id, {})
		for k: int in log:
			if HostileRules.remembered(float(log[k]), now):
				hurt[k] = true
	var owner_at := od.global_position
	var cands: Array[Dictionary] = []
	var sim := session.fauna.sim if session.fauna != null else null
	if sim != null:
		for c: Creature in sim.creatures.values():
			if not c.is_alive() or c.is_fish() or c.def.is_siege() or c.state == Creature.State.HELD:
				continue
			if OrderRules.flat(c.position, owner_at) > HostileRules.LEASH:
				continue
			var key := HostileRules.creature_key(c.id)
			var hit := struck.has(key) and HostileRules.remembered(float(struck[key]), now)
			var raider := c.raid != 0 and c.raid != GarrisonService.RECRUIT and not c.raid_home
			var at_dragon := c.def.behaviour == FaunaDef.HUMAN and c.target < 0 \
					and c.state in [Creature.State.ATTACK, Creature.State.SHOOT, Creature.State.CHASE]
			cands.append(HostileRules.candidate(key, c.position, hit, hurt.has(key), raider, at_dragon))
	var wild_foe := {}
	for w: WildDragon in session.wild.wild.values():
		if w.dragon != null and w.brain.state == WildBrain.State.ATTACK and ours.has(w.brain.foe):
			wild_foe[w.dragon.net_id] = true
	# Dragons only: a mate's or young's fight is against dragons (NpcFight).
	for b: Dragon in session.dragons.values():
		if ours.has(b.net_id) or b.vitals.dead or b.is_egg() or OrderRules.flat(b.global_position, owner_at) > HostileRules.LEASH:
			continue
		if not session.combat.can_hurt(od, b):
			continue
		var key := HostileRules.body_key(b.net_id)
		var hit := struck.has(key) and HostileRules.remembered(float(struck[key]), now)
		cands.append(HostileRules.candidate(key, b.global_position, hit, hurt.has(key), false, false, wild_foe.has(b.net_id)))
	return HostileRules.pick(cands, owner_at, current)


## The orders of `owner`'s family, one line each (the console).
func describe(owner: String) -> String:
	var n := session.nesting.nest_of(owner)
	if n == null:
		return "You have no nest, so no family to order"
	var lines := PackedStringArray()
	if n.has_mate():
		var g := session.mates.mate_of(n.owner)
		lines.append("mate: %s%s" % [OrderRules.read(n.mate), "" if g != null else " (out of the game)"])
	for rec in n.young:
		var y: NestYoung = session.brood.young.get("%d:%d" % [n.id, int(rec["id"])])
		lines.append("young %d: %s%s" % [int(rec["id"]), OrderRules.read(rec), "" if y != null else " (out of the game)"])
	return "\n".join(lines) if not lines.is_empty() else "Your nest has no mate or young"
