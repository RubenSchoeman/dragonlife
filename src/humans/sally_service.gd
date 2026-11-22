class_name SallyService
extends RefCounted
## The castles' sallies to their farms (server; FaunaService runs it). A
## farm's alarm (a farmer or pen animal running from a dragon) makes its
## castle send a party (SallyRules.size; one per farm at a time) out of the
## gate and down the road to the farm (GarrisonService.send_raid with a
## negative party id; members march the road by HumanBrain._raid). They
## fight what they see round the farm; once no dragon has been near it for
## SallyRules.CALM s (or half of them are dead, or their time is up) they
## march back up the road into the courtyard and live there again. With no
## player near the farm or any of them, they are home at once. Plain class.
## See docs/design/farms.md, "Phase 28", task 1.

var garrisons: GarrisonService
var farm_work: FarmWorkService
## The road net (null in tests: a sally goes straight).
var roads: RoadNet
## Tests: a farm's road (FarmSite -> RoadEdge or null) instead of the net's.
var road_of := Callable()
## Party id (negative) -> {"id", "farm", "castle" (ids), "to" (where they
## stand at the farm), "size", "members" (creature ids still out), "back",
## "start", "calm_at" (s; when a dragon was last near the farm), "at_farm"
## (s; when the first got there, INF before), "home", "why"}.
var sallies := {}
## Sallies sent and ended (tests, console).
var sent := 0
var ended := 0
var _next := -1


func _init(p_garrisons: GarrisonService, p_farm_work: FarmWorkService, p_roads: RoadNet = null) -> void:
	garrisons = p_garrisons
	farm_work = p_farm_work
	roads = p_roads


## The sally out to farm `farm_id` ({} = none).
func sally_of(farm_id: StringName) -> Dictionary:
	for p: Dictionary in sallies.values():
		if p["farm"] == farm_id:
			return p
	return {}


## Farm `farm_id` raised its alarm at `now` (s): its castle sends a sally unless one is out there already,
## or it has nobody to spare. Returns the party id (0: none went).
func alarm(farm_id: StringName, now: float) -> int:
	var farm := farm_work.find(farm_id)
	if farm == null or not sally_of(farm_id).is_empty():
		return 0
	var castle := garrisons.find(farm.castle_id)
	if castle == null or castle.def == null:
		return 0
	var size := SallyRules.size(garrisons.garrison_of(castle), castle.def)
	if size <= 0:
		return 0
	var edge := _road(farm)
	var to := farm.centre
	if edge != null:
		to = _foot(edge, farm.id)
	var id := _next
	_next -= 1
	var men := garrisons.send_raid(castle, id, 0, to, size)
	if men.is_empty():
		return 0
	var members: Array[int] = []
	var out_line := RoadFollow.line_from(edge, castle.id) if edge != null else PackedVector3Array()
	for c in men:
		members.append(c.id)
		RoadFollow.start_line(c, out_line, edge.width() * 0.5 if edge != null else 1.5, true, edge.id if edge != null else &"")
	sallies[id] = {"id": id, "farm": farm.id, "castle": castle.id, "to": to, "size": men.size(), "members": members,
			"back": 0, "start": now, "calm_at": now, "at_farm": INF, "home": false, "why": ""}
	sent += 1
	print("[farm] alarm at %s: %d of castle %s sally out" % [farm.id, men.size(), castle.id])
	return id


## Once a second: keeps each sally's calm clock by the dragons near its
## farm (`dragons`: their positions), turns it for home by
## SallyRules.turn_home, and takes those back in the courtyard (or every
## one, with no player at `viewers` near) off it. Returns true when one
## ended.
func update(now: float, dragons: Array[Vector3], viewers: Array[Vector3]) -> bool:
	var any_ended := false
	var sim := garrisons.sim
	for id: int in sallies.keys():
		var p: Dictionary = sallies[id]
		var farm := farm_work.find(p["farm"])
		var castle := garrisons.find(p["castle"])
		var out: Array[Creature] = []
		for cid: int in p["members"]:
			var c := sim.get_creature(cid)
			if c != null and c.raid == id:
				out.append(c)
		var dead := int(p["size"]) - out.size() - int(p["back"])
		if farm != null:
			for d in dragons:
				if SallyRules.near_farm(d, farm.centre):
					p["calm_at"] = now
					break
		if p["at_farm"] == INF:
			for c in out:
				if CastleSites.flat(c.position, p["to"]) <= SallyRules.AT_FARM * 2.0:
					p["at_farm"] = now
					break
		if not p["home"]:
			# Calm counts once they are there (a dragon gone before they get
			# there still brings them all the way).
			var calm := 0.0 if p["at_farm"] == INF else now - maxf(float(p["calm_at"]), float(p["at_farm"]))
			var why := "the farm is gone" if farm == null or castle == null else SallyRules.turn_home(int(p["size"]), dead,
					calm, now - float(p["start"]))
			if why != "":
				turn_home(p, why)
		var fold_all := castle == null or not _anyone_near(farm, out, viewers)
		var still: Array[int] = []
		for c in out:
			if fold_all:
				garrisons.fold_raider(c)
				p["back"] = int(p["back"]) + 1
			elif c.raid_home and castle.covers(c.position.x, c.position.z):
				garrisons.home_from_raid(castle, c)
				p["back"] = int(p["back"]) + 1
			else:
				still.append(c.id)
		p["members"] = still
		if still.is_empty():
			sallies.erase(id)
			ended += 1
			any_ended = true
			print("[farm] sally %d from %s is over: %d home, %d dead (%s)" % [id, p["castle"], int(p["back"]), dead,
					p["why"] if p["why"] != "" else "nobody near"])
	if any_ended:
		garrisons.update_losses()
	return any_ended


## Turns sally `p` for home (`why`); its members take the road back.
func turn_home(p: Dictionary, why: String) -> void:
	if p["home"]:
		return
	p["home"] = true
	p["why"] = why
	print("[farm] sally %d turns for home: %s" % [int(p["id"]), why])
	var sim := garrisons.sim
	var farm := farm_work.find(p["farm"])
	var castle := garrisons.find(p["castle"])
	for cid: int in p["members"]:
		var c := sim.get_creature(cid)
		if c != null and c.raid == int(p["id"]):
			_home_road(c, farm, castle)


## Sets `c` marching home: off any target, up the road from the farm.
func _home_road(c: Creature, farm: FarmSite, castle: CastleSite) -> void:
	if c.raid_home:
		return
	c.raid_home = true
	c.target = 0
	RoadFollow.stop(c)
	var edge := _road(farm)
	if edge != null and farm != null and castle != null:
		RoadFollow.start_line(c, RoadFollow.line_from(edge, farm.id), edge.width() * 0.5, true, edge.id)


## The farm's road to its castle, routed (null: none, or no way).
func _road(farm: FarmSite) -> RoadEdge:
	if road_of.is_valid():
		return road_of.call(farm)
	if roads == null or farm == null:
		return null
	var edge := roads.road_of_farm(farm)
	if edge == null:
		return null
	roads.route_of(edge)
	return edge if edge.has_way() else null


## The foot of the farm's ramp at the road's farm end.
static func _foot(edge: RoadEdge, farm_id: StringName) -> Vector3:
	return edge.a_foot if edge.a == farm_id else edge.b_foot


## Whether a player (at `viewers`) is within GarrisonService.LEAVE of the
## farm or of a member.
func _anyone_near(farm: FarmSite, out: Array[Creature], viewers: Array[Vector3]) -> bool:
	for v in viewers:
		if farm != null and CastleSites.flat(farm.centre, v) <= GarrisonService.LEAVE:
			return true
		for c in out:
			if CastleSites.flat(c.position, v) <= GarrisonService.LEAVE:
				return true
	return false


## "Sally -1 from 0_-1 to 0_-1/0: 4 out marching, 0 dead, 0 home" or
## "No sally out to <farm>".
func describe(farm_id: StringName) -> String:
	var p := sally_of(farm_id)
	if p.is_empty():
		return "No sally out to %s (%d sent so far)" % [farm_id, sent]
	var sim := garrisons.sim
	var out: int = (p["members"] as Array).size()
	var dead := int(p["size"]) - out - int(p["back"])
	var at := 0
	for cid: int in p["members"]:
		var c := sim.get_creature(cid)
		if c != null and CastleSites.flat(c.position, p["to"]) <= SallyRules.AT_FARM * 2.0:
			at += 1
	var where := "going home (%s)" % p["why"] if p["home"] else "out, %d at the farm" % at
	return "Sally %d of %d from %s to %s: %d %s, %d dead, %d home" % [int(p["id"]), int(p["size"]), p["castle"], farm_id,
			out, where, dead, int(p["back"])]
