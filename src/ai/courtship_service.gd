class_name CourtshipService
extends RefCounted
## Courting wild dragons (server; `Session.courtship`). It sees each
## player's display begin (the display flag of its dragon: the host's own
## dragon or the reports of a client), charges the stamina, and tells the
## wild adults of the player's species near it (WildBrain.court). A gift
## (a part or food) let go in front of a courted dragon by its suitor is
## taken (it leaves the world) and raises its interest. Interest and its
## changes are told to the suitor on the HUD (NestService.tell). Nothing
## here is saved. See docs/design/nesting.md, "Courtship with a wild
## dragon".

## A display reaches wild dragons within this distance (m).
const COURT_RANGE := 40.0
## A gift must come to rest within this distance (m) of the courted
## dragon's mouth.
const GIFT_RANGE := 5.0

var session: Session
## Displays seen and gifts taken (tests, the `court` command).
var displays := 0
var gifts := 0
var accepted := 0
## peer -> whether its dragon was displaying last tick.
var _displaying := {}


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick (before the wild dragons run).
func server_tick() -> void:
	for player: NetPlayer in session.players.values():
		var d := player.dragon
		var on := d.display_anim > 0.0 and not d.is_dead() and not d.is_egg()
		var was: bool = _displaying.get(player.peer_id, false)
		_displaying[player.peer_id] = on
		if on and not was:
			displayed(player)


## A player's dragon began a display: it pays the stamina, and every wild
## adult of its species within COURT_RANGE that warns it or watches it
## takes notice.
func displayed(player: NetPlayer) -> void:
	var d := player.dragon
	d.vitals.spend_stamina(d.def.display_stamina, session.settings.effective())
	displays += 1
	if session.mates.has_mate(player):
		# One mate at a time: the wild dragons take no notice.
		var near := false
		for w: WildDragon in session.wild.wild.values():
			near = near or (w.brain.mate == 0 and w.dragon.species.id == d.species.id and w.dragon.global_position.distance_to(d.global_position) <= COURT_RANGE)
		if near:
			session.nesting.tell(player.peer_id, PackedStringArray(["You have a mate already."]))
		return
	var nest := session.nesting.nest_of(player.player_name)
	var factor := CourtshipRules.nest_factor(nest != null, nest.worth() if nest != null else 0.0)
	var limit := CourtshipRules.cap(nest != null)
	for w: WildDragon in session.wild.wild.values():
		var wd := w.dragon
		if wd.is_dead() or not CourtshipRules.can_court(d.species, d.stage, wd.species, wd.stage):
			continue
		if wd.global_position.distance_to(d.global_position) > COURT_RANGE:
			continue
		var seen := w.brain.displays_seen if w.brain.suitor == d.net_id else 0
		if w.brain.court(d.net_id, CourtshipRules.display_gain(seen) * factor, limit):
			_report(player, w, nest != null, "It watches you display")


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
			lines.append("Display again (R), or drop a gift in front of it.")
	session.nesting.tell(player.peer_id, lines)


static func _species(w: WildDragon) -> String:
	return w.dragon.species.display_name.to_lower()


static func _name_of(item: FoodItem) -> String:
	if item.is_food():
		return item.def.display_name if item.def.display_name != "" else String(item.def.id).capitalize()
	return NestRules.material_name(item.material())
