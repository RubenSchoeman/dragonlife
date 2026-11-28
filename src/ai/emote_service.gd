class_name EmoteService
extends RefCounted
## Emotes (the radial menu on R; `Session.emotes`). The server knows each
## player's family (its nest's mate, a wild dragon that accepted it, the
## young of its nest, the partner player's dragon), sends it to the player
## when it changes (the client picks the menu from it) and checks every
## emote again: the mating call courts the called dragon only
## (CourtshipService.call_to); an order to the partner player is a HUD line;
## an order to a mate or young is OrderService's. Everyone
## near the sender sees the emote's icon over its head (EmoteIcons).
## See docs/design/kin.md, decision 8 and "Task c2 — plan".

## Physics ticks between family checks (twice a second).
const FAMILY_EVERY := 30

var session: Session
## Client (and host): net ids of this machine's player's family dragons.
var family := PackedInt32Array()
## Server: emotes accepted and refused, orders given (tests, the console).
var received := 0
var refused := 0
var orders := 0
var last_refusal := ""
var last_emote: StringName = &""
## Server: the order last given and to whom ({emote, owner, target}).
var last_order := {}
## Every machine: icons shown here and the last ({id, emote}; tests).
var shown_count := 0
var last_shown := {}
## Server: peer -> family last sent; peer -> server seconds of its last mating call.
var _sent := {}
var _last_call := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick.
func server_tick(tick: int) -> void:
	if tick % FAMILY_EVERY != 0:
		return
	for player: NetPlayer in session.players.values():
		var ids := family_of(player)
		if _sent.get(player.peer_id, PackedInt32Array()) == ids:
			continue
		_sent[player.peer_id] = ids
		session.send_family(player.peer_id, ids)


## Server: forgets a player that left.
func forget(peer: int) -> void:
	_sent.erase(peer)
	_last_call.erase(peer)


## Server: the net ids (sorted) of the dragons of `player`'s family in the game.
func family_of(player: NetPlayer) -> PackedInt32Array:
	var ids := PackedInt32Array()
	var d := player.dragon
	if d == null:
		return ids
	var n := session.nesting.nest_of(player.player_name)
	if n != null:
		for g: Guardian in session.mates.mates.values():
			if g.nest_id == n.id and g.dragon != null:
				ids.append(g.dragon.net_id)
		for y: NestYoung in session.brood.young.values():
			if y.nest_id == n.id and y.dragon != null and not ids.has(y.dragon.net_id):
				ids.append(y.dragon.net_id)
		var other := n.other_of(player.player_name)
		if other != "":
			for p: NetPlayer in session.players.values():
				if p.player_name == other and p.dragon != null:
					ids.append(p.dragon.net_id)
	for w: WildDragon in session.wild.wild.values():
		if w.brain.mate == d.net_id and w.dragon != null:
			ids.append(w.dragon.net_id)
	ids.sort()
	return ids


## Whether dragon `net_id` is of this machine's player's family (client and host).
func is_family(net_id: int) -> bool:
	return family.has(net_id)


## The relation of this machine's player to the body `b` (EmoteRules).
func relation_to(b: PlayerBody) -> StringName:
	return EmoteRules.relation(b is Dragon, b != null and is_family(b.net_id))


## Server: `peer` sends `emote` to the dragon `target` (a net id). Checks it
## and acts; tells the sender why when it is refused. Returns whether it was taken.
func receive(peer: int, emote: StringName, target: int) -> bool:
	var player: NetPlayer = session.players.get(peer)
	if player == null:
		return false
	var why := _refusal(player, emote, target)
	if why != "":
		refused += 1
		last_refusal = why
		session.nesting.tell(peer, PackedStringArray([why]))
		return false
	received += 1
	last_emote = emote
	var d := player.dragon
	var to: Dragon = session.bodies.get(target)
	show_icon(d, emote)
	if emote == EmoteRules.MATING_CALL:
		_last_call[peer] = session.server_seconds()
		session.courtship.call_to(player, to)
		return true
	orders += 1
	last_order = {"emote": emote, "owner": player.player_name, "target": target}
	var partner := _player_of(to)
	if partner != null and not EmoteRules.is_all(emote):
		session.nesting.tell(partner.peer_id, PackedStringArray(["%s: %s" % [player.player_name, EmoteRules.icon(emote)]]))
		session.nesting.tell(peer, PackedStringArray(["You ask %s: %s" % [partner.player_name, EmoteRules.label(emote).to_lower()]]))
		return true
	# Mates and young, and for all the partner player too (OrderService).
	session.orders.give(player, emote, target)
	return true


## Why `player` may not send `emote` to `target` now ("" = it may).
func _refusal(player: NetPlayer, emote: StringName, target: int) -> String:
	var d := player.dragon
	if not EmoteRules.exists(emote):
		return "Unknown emote."
	if d == null or d.is_dead() or d.is_egg():
		return "You cannot call now."
	var to = session.bodies.get(target)
	if not (to is Dragon) or not is_instance_valid(to) or (to as Dragon).is_dead() or to == d:
		return "Nothing there to hear you."
	var family_now := family_of(player).has(target)
	var rel := EmoteRules.relation(true, family_now)
	if not EmoteRules.allowed(rel, emote):
		return "Only your family takes orders." if rel == EmoteRules.UNKNOWN else "Your family needs no mating call."
	if not EmoteRules.in_range(emote, d.global_position.distance_to((to as Dragon).global_position)):
		return "It is too far to hear you."
	if emote == EmoteRules.MATING_CALL:
		if not d.stage.can_nest:
			return "You are too young to call a mate."
		var last: float = _last_call.get(player.peer_id, -INF)
		if session.server_seconds() - last < EmoteRules.CALL_REST - 0.2:
			return "You are still calling."
	return ""


## The player that plays `d`, or null.
func _player_of(d: Dragon) -> NetPlayer:
	if d == null:
		return null
	for p: NetPlayer in session.players.values():
		if p.dragon == d:
			return p
	return null


## Server: everyone within EmoteRules.SEEN_RANGE of `d` sees `emote` over its head.
func show_icon(d: Dragon, emote: StringName) -> void:
	for p: NetPlayer in session.players.values():
		var b := p.body
		if b == null or b.global_position.distance_to(d.global_position) > EmoteRules.SEEN_RANGE:
			continue
		session.send_emote_shown(p.peer_id, d.net_id, emote)


## Every machine: dragon `id` shows `emote` (EmoteIcons draws it with a screen).
func shown(id: int, emote: StringName) -> void:
	shown_count += 1
	last_shown = {"id": id, "emote": emote}
	var t := session.targeting
	if t != null and t.icons != null:
		t.icons.show_emote(id, emote)
