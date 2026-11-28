class_name BroodService
extends RefCounted
## Eggs and young of the players' built nests (server only; `Session.brood`).
## A player with a mate lays an egg by holding the nest key at its nest
## (BroodRules: clutches of up to 2, days between clutches, a share of its
## food). Each egg or young dragon is a record in its nest
## (`BuiltNest.young`, saved in nests.json) and, while a player is near the
## nest, an NPC dragon (`NpcDragon.KIND_YOUNG`) of its age's stage run by a
## YoungBrain. An egg needs warmth: a parent (its player or the mate)
## within 4 m keeps it warm, alone it cools by its species and the nest's
## worth, and a cold egg dies; fire eggs are warmed by a fire breath. It
## hatches at the usual age; young get hungry, eat what of their food
## (`DragonDef.young_foods`) lies in the nest (the mate brings it:
## `needs_of`), starve without, follow a parent as juveniles and leave
## grown as adolescents. Its player cannot hurt them, nor can the mate.
## See docs/design/nesting.md, "Eggs, incubation and young".

## Physics ticks between checks of who is near (twice a second), and
## between looks for food and the parent.
const CHECK_EVERY := 30
const SENSE_EVERY := 6
## Young are in the game while a player is within the first distance of
## their nest and taken out when none is within the second (as the mate).
const SPAWN_RADIUS := Territories.SPAWN_RADIUS
const DESPAWN_RADIUS := Territories.DESPAWN_RADIUS
## Food within this distance of the nest's middle (m) lies in the nest;
## young also eat food within the second of themselves.
const FOOD_RANGE := GuardianService.FOOD_RANGE
const NEAR_FOOD := 6.0
## A juvenile follows its parent within this distance (m).
const FOLLOW_RANGE := 60.0
## Seconds a grown young dragon flies off before it is taken out.
const LEAVE_SECONDS := 40.0
## Hunger of a hatchling just out of its egg.
const HATCH_HUNGER := 0.3

var session: Session
## NestYoung.key() -> NestYoung, those in the game now.
var young := {}
## Counts (tests, console).
var laid := 0
var hatched := 0
var deaths := 0
var grown := 0
var refused := 0
var last_refusal := ""
## Followers put down by their player (tests).
var catch_ups := 0


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick (after the abilities, before snapshots).
func server_tick(tick: int) -> void:
	if session.world == null:
		return
	if tick % CHECK_EVERY == 0:
		_check()
	var dt := 1.0 / Engine.physics_ticks_per_second
	for y: NestYoung in young.values():
		_run(y, tick, dt)


## The one in the game with this dragon (net id), or null.
func of_dragon(net_id: int) -> NestYoung:
	for y: NestYoung in young.values():
		if y.dragon.net_id == net_id:
			return y
	return null


## Those in the game of the nest `nest_id`, oldest first.
func of_nest(nest_id: int) -> Array[NestYoung]:
	var out: Array[NestYoung] = []
	var n: BuiltNest = session.nesting.nests.get(nest_id)
	if n == null:
		return out
	for rec in n.young:
		var y: NestYoung = young.get("%d:%d" % [nest_id, int(rec["id"])])
		if y != null:
			out.append(y)
	return out


## {"young", "eaters", "hungry", "portions"} of the young a mate feeds at
## nest `n` (eggs count as young, not as eaters; hungry: room for their next
## share, MotherBrain.is_hungry).
func needs_of(n: BuiltNest) -> Dictionary:
	var out := {"young": 0, "eaters": 0, "hungry": 0, "portions": 0.0}
	var species := DragonDef.load_by_id(n.species)
	# The food its mate fetches (MotherBrain: its own species' mother food).
	var fetcher := DragonDef.load_by_id(StringName(str(n.mate.get("species", n.species)))) if n.has_mate() else species
	var food := FoodDef.load_by_id(fetcher.mother_food)
	var food_value := food.food if food != null else 0.0
	for rec in n.young:
		var stage := GrowthRules.stage_for(float(rec.get("age", 0.0)))
		if not stage.mother_feeds:
			continue
		out["young"] += 1
		if not stage.is_egg:
			out["eaters"] += 1
			var y: NestYoung = young.get("%d:%d" % [n.id, int(rec["id"])])
			var hunger := y.brain.hunger if y != null else float(rec.get("hunger", 0.0))
			var max_food := GrowthRules.grown_def(DragonDef.load_by_id(StringName(str(rec.get("species", n.species)))), stage).max_food
			if MotherBrain.is_hungry(hunger * max_food, stage.mother_portions * food_value):
				out["hungry"] += 1
		out["portions"] += stage.mother_portions
	# Its players living on as its young (bloodline) are fed too.
	for owner in n.owners():
		var p := _owner_dragon(owner)
		if p != null and p.stage.mother_feeds:
			out["young"] += 1
			if not p.is_egg():
				out["eaters"] += 1
				if not p.vitals.dead and MotherBrain.is_hungry(p.vitals.food.max_value - p.vitals.food.value, p.stage.mother_portions * food_value):
					out["hungry"] += 1
			out["portions"] += p.stage.mother_portions
	return out


## The oldest living egg or young dragon of `owner`'s nest (any species or
## hybrid), who its player lives on as (BloodlineRules): {"nest":
## BuiltNest, "rec": its record}, or {} when there is none.
func heir_of(owner: String) -> Dictionary:
	var n := session.nesting.nest_of(owner)
	if n == null:
		return {}
	var i := BloodlineRules.heir_index(n.young)
	if i < 0:
		return {}
	var y: NestYoung = young.get("%d:%d" % [n.id, int(n.young[i]["id"])])
	if y != null and (y.leaving or y.dragon.vitals.dead):
		return {}
	return {"nest": n, "rec": n.young[i]}


## Server: takes the heir of `owner` out of its nest for its player to
## become: its record goes and its dragon (if in the game) is removed.
## Returns {"age", "health" (-1 = full), "hunger", "position", "yaw",
## "species" (its body), "elements"}, or {} when there is none.
func take_heir(owner: String) -> Dictionary:
	var h := heir_of(owner)
	if h.is_empty():
		return {}
	var n: BuiltNest = h["nest"]
	var rec: Dictionary = h["rec"]
	var key := "%d:%d" % [n.id, int(rec["id"])]
	var y: NestYoung = young.get(key)
	var sp := StringName(str(rec.get("species", n.species)))
	var out := {"age": float(rec.get("age", 0.0)), "health": float(rec.get("health", -1.0)), "hunger": float(rec.get("hunger", 0.0)),
			"species": sp, "elements": LineageRules.read(rec.get("elements"), DragonDef.load_by_id(sp).element_id())}
	if y != null:
		var v := y.dragon.vitals
		out["health"] = -1.0 if v.health.is_full() else v.health.value
		out["hunger"] = 0.0 if y.dragon.is_egg() else y.brain.hunger
		out["position"] = y.pilot.position
		out["yaw"] = y.pilot.yaw
		_remove(y)
	else:
		var at := BroodRules.egg_spot(n.position, int(rec["id"]))
		at.y = session.nesting.floor_at(at.x, at.z, n.position.y)
		out["position"] = at
		out["yaw"] = float(rec["id"]) * 1.7
	n.young.erase(rec)
	session.nesting.mark_changed()
	print("[life] %s lives on as its young %d (day %.2f)" % [owner, int(rec["id"]), out["age"]])
	return out


## Whether the mate should sit on the eggs of nest `n`: there are eggs and
## none of its players is with them.
func needs_brooding(n: BuiltNest) -> bool:
	if n.egg_count() == 0:
		return false
	for owner in n.owners():
		var d := _parent_dragon(owner)
		if d != null and not d.vitals.dead and d.global_position.distance_to(n.position) <= BroodRules.WARM_RANGE:
			return false
	return true


## Server: the player `peer` lays an egg in its nest `n` if it may.
## Returns what to tell it.
func try_lay(player: NetPlayer, n: BuiltNest) -> PackedStringArray:
	var d := player.dragon
	var clock := session.world.clock
	var day := clock.seconds / clock.day_length
	var why := BroodRules.lay_refusal(d.stage, d.is_dead(), d.motion.mode == DragonMode.GROUND, d.vitals.food.fraction(), n.has_mate() or n.has_partner(), n, day)
	if why == "" and (player.carried_item != 0 or player.held_creature != 0):
		why = "Put down what you carry first"
	if why != "":
		refused += 1
		last_refusal = why
		return PackedStringArray([why + "."])
	d.vitals.food.add(-BroodRules.LAY_FOOD * d.vitals.food.max_value)
	lay(n, d)
	var text := PackedStringArray(["You lay an egg (%d of %d in this clutch)." % [n.clutch_laid, BroodRules.CLUTCH_MAX]])
	text.append("Keep it warm: stay by it, or your mate sits on it." if n.has_mate() else "Keep it warm: one of you must stay by it.")
	return text


## Server: a new egg in nest `n` (no questions asked: console, tests),
## laid by `layer` (null = its owner). It takes its body species and
## elements from both parents (LineageRules): the layer and the nest's mate
## or the other of the pair.
func lay(n: BuiltNest, layer: Dragon = null) -> NestYoung:
	var clock := session.world.clock
	var day := clock.seconds / clock.day_length
	var seed := hash([session.world.world_seed, n.id, n.next_young])
	if layer == null:
		layer = _owner_dragon(n.owner)
	var a := _parent_of(layer, n.species)
	var b := _other_parent(n, layer, a)
	var kid := LineageRules.child(seed, a["species"], a["elements"], b["species"], b["elements"])
	var rec := {"id": n.next_young, "species": String(kid["species"]), "kin": String(kid["kin"]),
			"elements": LineageRules.write(kid["elements"]), "age": 0.0, "health": -1.0, "hunger": 0.0, "warmth": 1.0,
			"seed": seed, "laid_day": snappedf(day, 0.01)}
	n.next_young += 1
	n.young.append(rec)
	BroodRules.count_egg(n, day)
	laid += 1
	print("[life] %s laid an egg in nest %d (%d of the clutch)" % [n.owner, n.id, n.clutch_laid])
	session.nesting.mark_changed()
	return _spawn(n, rec)


## {"species", "elements"} of a parent: dragon `d`, or a pure dragon of
## `species` when it is not in the game.
static func _parent_of(d: Dragon, species: StringName) -> Dictionary:
	if d != null:
		return {"species": d.species.id, "elements": d.elements}
	return {"species": species, "elements": [DragonDef.load_by_id(species).element_id()]}


## The other parent of an egg laid in `n` by `layer` (parent `a`): the
## nest's mate, else the other of the pair (as `a` when out of the game).
func _other_parent(n: BuiltNest, layer: Dragon, a: Dictionary) -> Dictionary:
	if n.has_mate():
		var sp := StringName(str(n.mate.get("species", n.species)))
		return {"species": sp, "elements": LineageRules.read(n.mate.get("elements"), DragonDef.load_by_id(sp).element_id())}
	if n.has_partner():
		var other := n.other_of(layer.player_name if layer != null else n.owner)
		var od := _owner_dragon(other) if other != "" else null
		if od != null:
			return _parent_of(od, n.species)
	return a


## Server: raiders nobody saw took the egg or young of record `rec` of
## nest `n` (RaidService): its record goes, and its dragon if it is in the
## game. Returns its stage id (&"" when the record is not there).
func take(n: BuiltNest, rec: Dictionary) -> StringName:
	var at := n.young.find(rec)
	if at < 0:
		return &""
	var stage := GrowthRules.stage_for(float(rec.get("age", 0.0))).id
	var y: NestYoung = young.get("%d:%d" % [n.id, int(rec["id"])])
	if y != null:
		_remove(y)
	n.young.remove_at(at)
	deaths += 1
	session.nesting.mark_changed()
	print("[life] raiders took %s's %s from nest %d" % [n.owner, stage, n.id])
	return stage


## Writes the state of those in the game into their records (before a save).
func store() -> void:
	for y: NestYoung in young.values():
		var n: BuiltNest = session.nesting.nests.get(y.nest_id)
		if n != null and not y.leaving:
			_store(y, n.young_by_id(y.young_id))


## Takes all of them out of the game (their records stay).
func clear() -> void:
	store()
	for y: NestYoung in young.values():
		_remove(y)


## A breath of `breather` hits the dragon `target`: true when it is an egg
## of a player's nest that this breath warms (eggs of a species whose eggs
## like it, DragonDef.egg_breath_warms, and a burning breath) instead of
## hurting it.
func breath_warms(target: Dragon, breather: Dragon) -> bool:
	if not target.is_egg() or not target.species.egg_breath_warms or breather.ability == null or breather.ability.effect != &"burn":
		return false
	var y := of_dragon(target.net_id)
	if y == null:
		return false
	y.breathed = true
	return true


## Ages an egg or young dragon, by console or test: its record and its
## dragon to `days` old.
func set_age(y: NestYoung, days: float) -> void:
	var n: BuiltNest = session.nesting.nests.get(y.nest_id)
	if n == null or y.leaving:
		return
	var rec := n.young_by_id(y.young_id)
	rec["age"] = maxf(days, 0.0)
	y.dragon.age_days = rec["age"]
	_grow(y, n, rec)


func _run(y: NestYoung, tick: int, dt: float) -> void:
	var d := y.dragon
	var clock := session.world.clock
	var hours := dt * clock.rate() * 24.0 / maxf(clock.day_length, 0.001)
	if y.leaving:
		_step_brain(y, tick, dt, hours)
		y.leave_seconds += dt
		if y.brain.state == YoungBrain.State.GONE or y.leave_seconds >= LEAVE_SECONDS:
			_remove(y)
		return
	var n: BuiltNest = session.nesting.nests.get(y.nest_id)
	if n == null:
		return
	var rec := n.young_by_id(y.young_id)
	if rec.is_empty() or d.vitals.dead:
		return
	rec["age"] = float(rec["age"]) + GrowthRules.age_step(dt, clock.rate(), session.settings.growth_speed, clock.day_length)
	d.age_days = rec["age"]
	if GrowthRules.stage_for(d.age_days).id != d.stage.id:
		_grow(y, n, rec)
		if y.leaving or not young.has(y.key()):
			return
	if d.is_egg():
		_incubate(y, n, rec, hours)
		return
	_step_brain(y, tick, dt, hours)
	rec["hunger"] = y.brain.hunger
	var starve := BroodRules.starve_damage(d.vitals.health.max_value, y.brain.hunger, hours)
	y.cause = "starved" if starve > 0.0 else ""
	if starve > 0.0:
		y.npc.hurt(starve, 0)


## An egg this tick: warm under a parent (or a breath), else cooling; a
## cold one dies.
func _incubate(y: NestYoung, n: BuiltNest, rec: Dictionary, hours: float) -> void:
	var warmed := y.breathed or _parent_near(n, y.dragon.global_position)
	y.breathed = false
	var w := BroodRules.warmth_step(float(rec.get("warmth", 1.0)), hours, warmed, y.dragon.species, n.worth())
	rec["warmth"] = w
	if w <= 0.0:
		y.cause = "cold"
		y.npc.hurt(y.dragon.vitals.health.max_value * 10.0, 0)
	elif w < BroodRules.COLD_WARNING and not y.warned_cold:
		y.warned_cold = true
		_tell(n.owner, "Your egg is getting cold! Stay by it.")
		for peer in session.nesting.family_peers(n.owner):
			session.cue_for(peer, &"egg_cold")
	elif w > BroodRules.COLD_WARNING + 0.2:
		y.warned_cold = false


## Senses, brain, pilot and eating of a hatched one.
func _step_brain(y: NestYoung, tick: int, dt: float, hours: float) -> void:
	var d := y.dragon
	var s := YoungSenses.new()
	s.position = y.pilot.position
	s.yaw = y.pilot.yaw
	s.on_ground = y.pilot.on_ground()
	s.is_egg = d.is_egg()
	s.can_fly = d.stage.can_fly
	s.follows = d.stage.follows_parent
	s.leaves = y.leaving
	var owner_name := y.brain.order_by if y.brain.order_by != "" else y.owner
	var od := session.orders.owner_dragon(owner_name) if y.brain.order != OrderRules.HOME and not y.leaving else null
	if od != null:
		s.owner_id = od.net_id
		s.owner_pos = od.global_position
		s.owner_airborne = od.motion.mode == DragonMode.AIR
	var attacking := y.brain.acting_order(s) == OrderRules.ATTACK
	if tick % SENSE_EVERY == 0 and not y.leaving:
		y.food_id = _find_food(y)
		y.parent_id = _find_parent(y)
		y.hostile = session.orders.hostile_for(owner_name, y.hostile) if attacking else 0
	var view := _fight_senses(y, s, tick)
	var item: FoodItem = session.world.items.items.get(y.food_id) if y.food_id != 0 else null
	if item != null and item.carried_by == 0:
		s.food_id = item.id
		s.food_pos = item.position
		s.food_in_reach = item.position.distance_to(d.mouth()) - item.reach_extra() <= FeedRules.FOOD_REACH
	else:
		y.food_id = 0
	var parent: Dragon = session.dragons.get(y.parent_id) if y.parent_id != 0 else null
	if parent != null and not parent.vitals.dead:
		s.parent_id = parent.net_id
		s.parent_pos = parent.global_position
		s.parent_airborne = parent.motion.mode == DragonMode.AIR
	y.brain.step(s, dt, hours, d.stage)
	y.pilot.step(y.brain.target, y.brain.fly, y.brain.run, dt, y.brain.face_yaw)
	d.eating = y.brain.head_down
	if y.brain.eat and item != null:
		_eat(y, item, dt)
	if y.brain.claw_target != 0 or y.brain.claw:
		session.combat.npc_claw(y.npc)
	elif y.brain.bite:
		session.combat.npc_bite(y.npc)
	NpcFight.act(session, y.npc, view, y.brain.ability, tick)
	if y.brain.state == YoungBrain.State.FIGHT and view.id != 0 and not is_nan(view.aim_yaw):
		y.npc.show(view.aim_yaw, view.aim_pitch)
	else:
		y.npc.show(y.brain.look_yaw)


## Told to attack: what it knows of the hostile it goes for (a dragon: the
## returned view; an animal or human: the threat senses). Drops one that is gone.
func _fight_senses(y: NestYoung, s: YoungSenses, tick: int) -> FoeView:
	var d := y.dragon
	s.claw_ready = tick >= y.npc.claw_ready_tick
	s.bite_ready = tick >= y.npc.bite_ready_tick
	var foe: Dragon = session.dragons.get(-y.hostile) if y.hostile < 0 else null
	var view := NpcFight.look(session, y.npc, foe, tick)
	if y.hostile < 0 and view.id == 0:
		y.hostile = 0
	s.foe_id = view.id
	s.foe_pos = view.pos
	s.foe_airborne = view.airborne
	s.foe_in_claw = view.in_claw
	s.foe_in_bite = view.in_bite
	s.foe_in_ability = view.in_ability
	s.ability_ready = view.ability_ready
	if y.hostile > 0:
		var c := session.fauna.sim.get_creature(y.hostile) if session.fauna.sim != null else null
		if c == null or not c.is_alive():
			y.hostile = 0
		else:
			s.threat_id = c.id
			s.threat_pos = c.position
			s.threat_in_reach = session.combat.claw_would_hit(d, c)
	return view


## One tick of eating (as a wild dragon eats): the food shrinks at its
## eating speed and its hunger goes down by what it ate.
func _eat(y: NestYoung, item: FoodItem, dt: float) -> void:
	var d := y.dragon
	var share := minf(FeedRules.portions_per_tick(item.def, 0.0, d.def.eat_rate, dt) / maxf(item.portions, 0.001), item.left)
	item.left -= share
	item.version += 1
	var food := item.def.food * share * item.portions
	y.brain.fed(food / maxf(d.def.max_food, 1.0))
	y.eaten += food
	if item.left <= 0.0001:
		session.remove_food(item.id)
		y.food_id = 0


## The nearest food it eats lying in its nest or near it (0 = none).
func _find_food(y: NestYoung) -> int:
	var n: BuiltNest = session.nesting.nests.get(y.nest_id)
	if n == null:
		return 0
	var at := y.pilot.position
	var best := 0
	var best_d := INF
	for item: FoodItem in session.world.items.items.values():
		if item.carried_by != 0 or not item.is_food() or not (BroodRules.eats(y.dragon.species, item.def.id) or BroodRules.eats(y.kin, item.def.id)):
			continue
		var dist := at.distance_to(item.position)
		if dist > NEAR_FOOD and Territories.flat(item.position, n.position) > FOOD_RANGE:
			continue
		if dist < best_d:
			best_d = dist
			best = item.id
	return best


## The nearest of its players' dragons when it is a juvenile and a player
## is near enough to follow (0 = none).
func _find_parent(y: NestYoung) -> int:
	if not y.dragon.stage.follows_parent:
		return 0
	var n: BuiltNest = session.nesting.nests.get(y.nest_id)
	var best := 0
	var best_d := FOLLOW_RANGE
	for owner in (n.owners() if n != null else PackedStringArray([y.owner])):
		var p := _parent_dragon(owner)
		if p == null or p.vitals.dead:
			continue
		var dist := p.global_position.distance_to(y.pilot.position)
		if dist <= best_d:
			best_d = dist
			best = p.net_id
	return best


## Whether a parent (one of the nest's players or its mate, alive) is within
## BroodRules.WARM_RANGE of `at`.
func _parent_near(n: BuiltNest, at: Vector3) -> bool:
	for owner in n.owners():
		var p := _parent_dragon(owner)
		if p != null and not p.vitals.dead and p.global_position.distance_to(at) <= BroodRules.WARM_RANGE:
			return true
	var g := session.mates.mate_of(n.owner)
	return g != null and not g.dragon.vitals.dead and g.dragon.global_position.distance_to(at) <= BroodRules.WARM_RANGE


## Its player's dragon when it is old enough to be a parent (a player
## living on as one of the young is not: its brothers and sisters do not
## follow it, and it does not warm the eggs).
func _parent_dragon(owner: String) -> Dragon:
	var d := _owner_dragon(owner)
	return d if d != null and d.stage.can_nest else null


func _owner_dragon(owner: String) -> Dragon:
	for player: NetPlayer in session.players.values():
		if player.player_name == owner:
			return player.dragon
	return null


## Its age reached another stage: it grows (an egg hatches); grown up, it
## leaves the nest for good.
func _grow(y: NestYoung, n: BuiltNest, rec: Dictionary) -> void:
	var d := y.dragon
	var stage := GrowthRules.stage_for(float(rec["age"]))
	var was_egg := d.is_egg()
	session.set_npc_stage(d, stage)
	y.pilot.def = d.def
	if was_egg and not stage.is_egg:
		hatched += 1
		y.brain.hunger = maxf(y.brain.hunger, HATCH_HUNGER)
		rec["hunger"] = y.brain.hunger
		rec["warmth"] = 1.0
		print("[life] an egg hatched in %s's nest (dragon %d)" % [n.owner, d.net_id])
		var foods := _foods(d.species) if y.kin == d.species else "%s or %s" % [_foods(d.species), _foods(y.kin)]
		_tell(n.owner, "An egg hatched! Your hatchling eats %s: your mate brings it, or hunt it." % foods)
		session.give_family_xp(n, LevelRules.def().xp_hatch, "an egg hatched")
	elif stage.leaves_nest:
		grown += 1
		n.raised += 1
		n.young.erase(rec)
		y.leaving = true
		d.player_name = "%s's grown young" % n.owner
		print("[life] %s's young (dragon %d) is grown and leaves" % [n.owner, d.net_id])
		_tell(n.owner, "Your young %s is grown and leaves the nest (%d raised)." % [d.species.display_name.to_lower(), n.raised])
		session.give_family_xp(n, LevelRules.def().xp_raised, "raised a young")
	else:
		_tell(n.owner, "Your young one is a %s now." % stage.display_name.to_lower())
	session.nesting.mark_changed()


static func _foods(species: DragonDef) -> String:
	var names := PackedStringArray()
	var ids: Array[StringName] = species.young_foods if not species.young_foods.is_empty() else [species.mother_food]
	for id in ids:
		var def := FoodDef.load_by_id(id)
		names.append(def.display_name.to_lower() if def != null and def.display_name != "" else String(id).replace("_", " "))
	return " or ".join(names)


## Brings in the young of nests a player is near, takes out those nobody is
## near and those whose nest or record is gone.
func _check() -> void:
	var viewers: Array[Vector3] = []
	for player: NetPlayer in session.players.values():
		viewers.append(player.body.global_position)
	for key: String in young.keys():
		var y: NestYoung = young[key]
		if y.leaving:
			continue
		var n: BuiltNest = session.nesting.nests.get(y.nest_id)
		if n == null or n.young_by_id(y.young_id).is_empty():
			_remove(y)
		elif not MateService._near(session.orders.anchor_of(n, n.young_by_id(y.young_id))[0], viewers, DESPAWN_RADIUS):
			_store(y, n.young_by_id(y.young_id))
			_remove(y)
		else:
			_catch_up(y, n.young_by_id(y.young_id), n)
	for n: BuiltNest in session.nesting.nests.values():
		if n.young.is_empty():
			continue
		for rec in n.young:
			if young.has("%d:%d" % [n.id, int(rec["id"])]):
				continue
			# Where it belongs: the nest, where it was told to stay, or by the player it follows.
			var anchor: Array = session.orders.anchor_of(n, rec)
			if not MateService._near(anchor[0], viewers, SPAWN_RADIUS):
				continue
			var at := Vector3.INF
			if anchor[1]:
				var od := session.orders.owner_dragon(MateService._follows_whom(rec, n))
				at = OrderRules.catch_up_spot(anchor[0], od.motion.yaw if od != null else 0.0, int(rec["id"]))
			elif anchor[0] != n.position:
				at = anchor[0]
			_spawn(n, rec, at)


## A follower left far behind its player is put down near it (OrderRules.CATCH_UP).
func _catch_up(y: NestYoung, rec: Dictionary, n: BuiltNest) -> void:
	if not OrderRules.follows(y.brain.order) or y.brain.state == YoungBrain.State.FIGHT or y.dragon.is_egg():
		return
	var od := session.orders.owner_dragon(MateService._follows_whom(rec, n))
	if od == null or not OrderRules.must_catch_up(y.pilot.position, od.global_position):
		return
	y.pilot.place(OrderRules.catch_up_spot(od.global_position, od.motion.yaw, y.young_id), od.motion.yaw, false)
	y.npc.show()
	catch_ups += 1


func _store(y: NestYoung, rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var v := y.dragon.vitals
	rec["health"] = -1.0 if v.health.is_full() else snappedf(v.health.value, 0.01)
	if not y.dragon.is_egg():
		rec["hunger"] = snappedf(y.brain.hunger, 0.001)
	rec["age"] = snappedf(float(rec["age"]), 0.0001)
	rec["warmth"] = snappedf(float(rec.get("warmth", 1.0)), 0.001)


## The NPC dragon of record `rec` of nest `n`: an egg in the nest bed, a
## young dragon at the nest.
## `at`: where it is put (Vector3.INF = its spot in the nest).
func _spawn(n: BuiltNest, rec: Dictionary, p_at: Vector3 = Vector3.INF) -> NestYoung:
	var def := DragonDef.load_by_id(StringName(str(rec.get("species", n.species))))
	if def == null:
		return null
	var age := float(rec.get("age", 0.0))
	var stage := GrowthRules.stage_for(age)
	var y := NestYoung.new()
	y.nest_id = n.id
	y.young_id = int(rec["id"])
	y.owner = n.owner
	var at := BroodRules.egg_spot(n.position, y.young_id)
	at.y = session.nesting.floor_at(at.x, at.z, n.position.y)
	if p_at != Vector3.INF and not stage.is_egg:
		at = p_at
	var yaw := float(y.young_id) * 1.7
	y.brain = YoungBrain.new(n.position, int(rec.get("seed", 0)))
	y.brain.hunger = float(rec.get("hunger", 0.0))
	y.brain.state = YoungBrain.State.EGG if stage.is_egg else YoungBrain.State.NEST
	y.brain.set_order(OrderRules.read(rec), OrderRules.read_stay(rec), OrderRules.read_by(rec))
	y.dragon = session.add_npc_dragon(def, "%s's %s" % [n.owner, "egg" if stage.is_egg else "young"], at, yaw, stage, NpcDragon.KIND_YOUNG)
	y.dragon.age_days = age
	session.set_dragon_kind(y.dragon, def, LineageRules.read(rec.get("elements"), def.element_id()))
	y.kin = DragonDef.load_by_id(StringName(str(rec.get("kin", def.id))))
	y.pilot = NpcPilot.new(y.dragon.def, WorldCreatureTerrain.new(session.world))
	y.pilot.place(at, yaw, false)
	y.npc = session.npc_of(y.dragon)
	y.npc.pilot = y.pilot
	y.npc.mate_of = n.owner
	# Bound to the key, not to `y` (a reference cycle would never be freed).
	y.npc.on_death = _died_of.bind(y.key())
	var health := float(rec.get("health", -1.0))
	if health >= 0.0:
		y.dragon.vitals.health.set_value(maxf(health, 1.0))
	y.npc.show()
	young[y.key()] = y
	return y


func _remove(y: NestYoung) -> void:
	young.erase(y.key())
	session.remove_npc_dragon(y.dragon.net_id)


func _died_of(key: String) -> void:
	var y: NestYoung = young.get(key)
	if y == null:
		return
	# Its body (or broken shell) is left by the Session, which removes its
	# dragon.
	young.erase(key)
	if y.leaving:
		return
	deaths += 1
	var egg := y.dragon.is_egg()
	var n: BuiltNest = session.nesting.nests.get(y.nest_id)
	if n != null:
		n.young.erase(n.young_by_id(y.young_id))
		session.nesting.mark_changed()
	var line := ""
	match y.cause:
		"cold":
			line = "Your egg went cold and died."
		"starved":
			line = "Your hatchling starved." if y.dragon.stage.id == &"hatchling" else "Your young one starved."
		_:
			line = "Your egg was broken." if egg else "Your young one was killed."
	print("[life] %s's %s died (%s)" % [y.owner, y.dragon.stage.id, y.cause if y.cause != "" else "killed"])
	_tell(y.owner, line)


## Server: the nest `nest_id` belongs to `new` now (a pair split): its
## eggs and young in the game are `new`'s.
func rename_owner(nest_id: int, new: String) -> void:
	for y: NestYoung in young.values():
		if y.nest_id == nest_id:
			y.owner = new
			y.npc.mate_of = new


## Puts a line on the HUD of the player named `owner` (and the other of its
## pair), if it is here.
func _tell(owner: String, line: String) -> void:
	session.nesting.tell_family(owner, PackedStringArray([line]))
