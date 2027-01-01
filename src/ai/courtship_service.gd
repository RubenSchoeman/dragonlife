class_name CourtshipService
extends RefCounted
## Courting wild dragons (server; `Session.courtship`). A player's mating
## call (EmoteService, the call wheel on T) charges the stamina and courts
## the one dragon called (WildBrain.court); the display it starts only
## animates (Phase 31, task c2). A gift
## (a part or food) let go in front of a courted dragon by its suitor is
## taken (it leaves the world) and raises its interest. Interest and its
## changes are told to the suitor on the HUD (NestService.tell). Two
## grown players that call each other near a nest one of them owns become
## a pair (PairRules; the nest is theirs together). Nothing
## here is saved. See docs/design/nesting.md, "Courtship with a wild
## dragon" and "Courtship between players".

## A mating call reaches this far (m; EmoteRules.CALL_RANGE).
const COURT_RANGE := EmoteRules.CALL_RANGE
## A gift must come to rest within this distance (m) of the courted
## dragon's mouth.
const GIFT_RANGE := 5.0

var session: Session
## Displays seen and gifts taken (tests, the `court` command).
var displays := 0
var gifts := 0
var accepted := 0
## Pairs of players made (tests).
var pairs := 0
var last_pair_refusal := ""
## peer -> its last mating call {at: server seconds, to: the called player's peer (0 = not a player)}.
var _last_call := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Server: `player`'s mating call to the dragon `to` (EmoteService checked
## the relation and the reach). It pays the stamina. A wild adult is
## courted (or the player is told why not); a player's dragon is asked to
## call back, or the two pair when it called this player first. Other
## dragons near take no notice.
func call_to(player: NetPlayer, to: Dragon) -> void:
	var d := player.dragon
	d.vitals.spend_stamina(d.def.display_stamina, session.settings.effective())
	displays += 1
	var now := session.server_seconds()
	var other := _player_of(to)
	if other != null:
		_call_player(player, other, now)
		return
	_last_call[player.peer_id] = {"at": now, "to": 0}
	var w := _wild_of(to)
	if w == null:
		session.nesting.tell(player.peer_id, PackedStringArray(["It takes no notice of your call."]))
		return
	if session.mates.has_mate(player):
		# One mate at a time.
		session.nesting.tell(player.peer_id, PackedStringArray(["You have a mate already."]))
		return
	if not CourtshipRules.can_court(d.species, d.stage, to.species, to.stage):
		session.nesting.tell(player.peer_id, PackedStringArray(["It is too young to court."]))
		return
	if w.brain.mate != 0 and w.brain.mate != d.net_id:
		session.nesting.tell(player.peer_id, PackedStringArray(["It has a mate already."]))
		return
	var nest := session.nesting.nest_of(player.player_name)
	var factor := CourtshipRules.nest_factor(nest != null, nest.worth() if nest != null else 0.0)
	var limit := CourtshipRules.cap(nest != null)
	var seen := w.brain.displays_seen if w.brain.suitor == d.net_id else 0
	if w.brain.court(d.net_id, CourtshipRules.display_gain(seen) * factor, limit):
		var far := d.global_position.distance_to(to.global_position) > WildBrain.WARN_DISTANCE * 2.0
		_report(player, w, nest != null, "It hears you and comes to you" if far else "It watches you display")
	else:
		# WildBrain.hears: it flees, fights or minds another dragon.
		session.nesting.tell(player.peer_id, PackedStringArray(["It takes no notice of your call: it is fighting, fleeing or busy with another dragon."]))


## `player` calls the player `other` at `now`: when `other` called this
## player shortly before, they pair (or are told why not); else `other` is
## asked to call back.
func _call_player(player: NetPlayer, other: NetPlayer, now: float) -> void:
	_last_call[player.peer_id] = {"at": now, "to": other.peer_id}
	var d := player.dragon
	var od := other.dragon
	if not CourtshipRules.can_court(d.species, d.stage, od.species, od.stage):
		session.nesting.tell(player.peer_id, PackedStringArray(["%s is too young to pair." % other.player_name]))
		return
	var theirs: Dictionary = _last_call.get(other.peer_id, {})
	if int(theirs.get("to", 0)) == player.peer_id and PairRules.answers(now, float(theirs.get("at", -1.0))):
		_last_call.erase(other.peer_id)
		try_pair(player, other)
		return
	var why := PairRules.refusal(_side(player), _side(other), d.global_position.distance_to(od.global_position))
	if why != "":
		last_pair_refusal = why
		session.nesting.tell(player.peer_id, PackedStringArray(["You cannot pair with %s: %s." % [other.player_name, why]]))
		return
	session.nesting.tell(other.peer_id, PackedStringArray(["%s calls to you. Call back (target it with R, then T) to pair with it." % player.player_name]))
	session.nesting.tell(player.peer_id, PackedStringArray(["You call to %s. If it calls back, you are a pair." % other.player_name]))


func _player_of(d: Dragon) -> NetPlayer:
	for p: NetPlayer in session.players.values():
		if p.dragon == d:
			return p
	return null


func _wild_of(d: Dragon) -> WildDragon:
	for w: WildDragon in session.wild.wild.values():
		if w.dragon == d:
			return w
	return null


## Server: `a` and `b` become a pair if they may (`force`: whatever the
## distances, for the console). Tells both; returns the lines told to `a`.
func try_pair(a: NetPlayer, b: NetPlayer, force: bool = false) -> PackedStringArray:
	var sa := _side(a)
	var sb := _side(b)
	if force:
		sa.nest_distance = 0.0 if sa.nest != null else INF
		sb.nest_distance = 0.0 if sb.nest != null and sa.nest == null else INF
	var apart := 0.0 if force else a.dragon.global_position.distance_to(b.dragon.global_position)
	var why := PairRules.refusal(sa, sb, apart)
	if why != "":
		last_pair_refusal = why
		var lines := PackedStringArray(["You cannot pair with %s: %s." % [b.player_name, why]])
		session.nesting.tell(a.peer_id, lines)
		session.nesting.tell(b.peer_id, PackedStringArray(["You cannot pair with %s: %s." % [a.player_name, why]]))
		return lines
	var home := PairRules.home_of(sa, sb)
	var a_moved := sa.nest != null and sa.nest != home
	var b_moved := sb.nest != null and sb.nest != home
	session.nesting.pair(home, a.player_name, b.player_name)
	pairs += 1
	var lines := PairRules.paired_lines(b.player_name, a_moved)
	session.nesting.tell(a.peer_id, lines)
	session.nesting.tell(b.peer_id, PairRules.paired_lines(a.player_name, b_moved))
	return lines


func _side(player: NetPlayer) -> PairSide:
	var s := PairSide.new()
	var d := player.dragon
	s.name = player.player_name
	s.species = d.species
	s.stage = d.stage
	s.dead = d.is_dead()
	s.nest = session.nesting.nest_of(player.player_name)
	if s.nest != null:
		s.nest_distance = Territories.flat(d.global_position, s.nest.position)
	for w: WildDragon in session.wild.wild.values():
		s.has_mate = s.has_mate or w.brain.mate == d.net_id
	return s


## Server: a part or food `item` let go by `player` (not taken into a
## nest). Taken as a gift by a wild dragon it courts, if it lies in front
## of it and is worth something to it. Returns true when it was taken.
func offer(item: FoodItem, player: NetPlayer) -> bool:
	if item == null or player == null:
		return false
	var d := player.dragon
	for w: WildDragon in session.wild.wild.values():
		if w.brain.suitor != d.net_id or w.brain.state != WildBrain.State.COURTED:
			continue
		var mouth := w.dragon.mouth()
		if Vector2(item.position.x - mouth.x, item.position.z - mouth.z).length() > GIFT_RANGE:
			continue
		var what := _name_of(item).to_lower()
		var worth := CourtshipRules.gift_worth(item, w.dragon.species)
		if worth <= 0.0:
			session.nesting.tell(player.peer_id, PackedStringArray(["The wild %s dragon takes no notice of the %s." % [_species(w), what]]))
			return false
		var nest := session.nesting.nest_of(player.player_name)
		var factor := CourtshipRules.nest_factor(nest != null, nest.worth() if nest != null else 0.0)
		if not w.brain.gift(d.net_id, worth * factor, CourtshipRules.cap(nest != null)):
			return false
		session.remove_food(item.id)
		gifts += 1
		_report(player, w, nest != null, "It takes the %s" % what)
		return true
	return false


## Tells the suitor how the courtship stands.
func _report(player: NetPlayer, w: WildDragon, has_nest: bool, what: String) -> void:
	var brain := w.brain
	var lines := PackedStringArray()
	if brain.mate == player.dragon.net_id:
		accepted += 1
		lines.append("The wild %s dragon accepts you! It follows you home." % _species(w))
		print("[court] the wild %s dragon %d accepts %s" % [_species(w), w.dragon.net_id, player.player_name])
	else:
		lines.append("%s: interest %d %%." % [what, roundi(brain.interest * 100.0)])
		if not has_nest and brain.interest >= CourtshipRules.NO_NEST_CAP - 0.001:
			lines.append("It will go no further: you have no nest.")
		elif brain.displays_seen == 1 and brain.gifts == 0:
			lines.append("Call again (target it with R, then T), or drop a gift in front of it.")
	session.nesting.tell(player.peer_id, lines)


static func _species(w: WildDragon) -> String:
	return w.dragon.species.display_name.to_lower()


static func _name_of(item: FoodItem) -> String:
	if item.is_food():
		return item.def.display_name if item.def.display_name != "" else String(item.def.id).capitalize()
	return NestRules.material_name(item.material())
