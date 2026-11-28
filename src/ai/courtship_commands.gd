class_name CourtshipCommands
extends RefCounted
## Debug console commands for courting wild dragons (server only).
## See docs/design/nesting.md, "Courtship with a wild dragon".


static func register(session: Session) -> void:
	DebugConsole.register("court", func(a: PackedStringArray) -> String:
		if not session.is_server() or session.world == null:
			return "Only the server knows about courtship"
		var d := session.local_dragon
		if d == null:
			return "court needs a local dragon"
		if a.is_empty():
			return _list(session, d)
		var w := _nearest(session, d)
		if w == null:
			return "No wild adult within %.0f m" % (CourtshipService.COURT_RANGE * 2.0)
		match a[0]:
			"call":
				# A mating call to it, as from the radial menu (whatever the reach).
				d.display_anim = Dragon.DISPLAY_ANIM
				session.courtship.call_to(session.players.get(session.multiplayer.get_unique_id()), w.dragon)
				return "You call to the wild %s dragon %.0f m away" % [w.dragon.species.display_name.to_lower(), w.dragon.global_position.distance_to(d.global_position)]
			"interest", "accept":
				var value := 1.0 if a[0] == "accept" else (clampf(a[1].to_float(), 0.0, 1.0) if a.size() >= 2 else -1.0)
				if value < 0.0:
					return "usage: court interest <0..1>"
				w.brain.set_interest(d.net_id, value)
				return w.describe()
		return "usage: court [call | interest <0..1> | accept]"
		,
		"court [call | interest <0..1> | accept]: how the wild adults near you take you; a mating call to the nearest one; set the nearest one's interest in you; make it accept you now (server)")


static func _list(session: Session, d: Dragon) -> String:
	var lines := PackedStringArray()
	var nest := session.nesting.nest_of(d.player_name)
	lines.append("Your nest: %s; calls heard %d, gifts taken %d, accepted %d" % [
			"none (interest stops at %d %%)" % roundi(CourtshipRules.NO_NEST_CAP * 100.0) if nest == null else "worth %d %% (gains x%.2f)" % [
				roundi(nest.worth() * 100.0), CourtshipRules.nest_factor(true, nest.worth())],
			session.courtship.displays, session.courtship.gifts, session.courtship.accepted])
	for w: WildDragon in session.wild.wild.values():
		if w.brain.suitor == d.net_id or w.brain.mate == d.net_id or (w.dragon.stage.can_nest
				and w.dragon.global_position.distance_to(d.global_position) <= CourtshipService.COURT_RANGE * 2.0):
			lines.append(w.describe())
	return "\n".join(lines)


## The wild adult (any species) nearest to it (within twice the
## display's reach), or null.
static func _nearest(session: Session, d: Dragon) -> WildDragon:
	var best: WildDragon = null
	var best_dist := CourtshipService.COURT_RANGE * 2.0
	for w: WildDragon in session.wild.wild.values():
		if not CourtshipRules.can_court(d.species, d.stage, w.dragon.species, w.dragon.stage):
			continue
		var dist := w.dragon.global_position.distance_to(d.global_position)
		if dist <= best_dist:
			best_dist = dist
			best = w
	return best
