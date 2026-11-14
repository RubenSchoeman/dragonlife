class_name MotherService
extends RefCounted
## The mothers of a session (server only): one NPC adult per species' nest
## while a player's dragon of that species is in a stage the mother feeds.
## Each tick it fills her senses, runs her MotherBrain and NpcPilot, copies
## the result to her Dragon node (others see her through the normal
## snapshots) and does what the brain asks: claw at an animal
## (CombatService.npc_claw), carry food home, put it in the nest. It also
## names the dragon she must fight (AggressionRules.guards_against: one
## that is not family near the nest while she has young, or one that hurt
## her) and applies her strikes and ability on it (NpcFight).
## See docs/design/life_cycle.md, "Mother", and docs/design/npc_dragons.md,
## "Dangers at the nest".

## Physics ticks between checks of who needs a mother (twice a second).
const CHECK_EVERY := 30
## Physics ticks between looks for animals and food at the nest.
const SENSE_EVERY := 6
## Animals within this distance of the nest (m) are driven off.
const GUARD_RANGE := 25.0
## Food within this distance of the nest (m) counts as waiting there.
const FOOD_RANGE := 8.0
## World seconds before food she brought rots away (half a day).
const FOOD_ROT_SECONDS := 600.0
## Portions she brings when nobody's share adds up to more.
const MIN_PORTIONS := 0.5
## In-game days a nest stays without a mother after she was killed.
const ORPHAN_DAYS := 1.0
const NAME := "Mother"

var session: Session
## False: no mothers (scenarios that do not want one; console `mother off`).
var enabled := true:
	set(value):
		enabled = value
		orphaned_until.clear()
		if not enabled:
			clear()
## Species id -> Mother.
var mothers := {}
## Mothers that have come so far (tests).
var arrivals := 0
## Species id -> world clock seconds until which no new mother comes (the
## last one was killed). Switching mothers off or on forgets it.
var orphaned_until := {}
## Mothers killed so far (tests).
var deaths := 0


func _init(p_session: Session = null) -> void:
	session = p_session


## Server, every physics tick (after the players' dragons moved, before
## snapshots are sent).
func server_tick(tick: int) -> void:
	if session.world == null:
		return
	if tick % CHECK_EVERY == 0 and enabled:
		_check_nests()
	var dt := 1.0 / Engine.physics_ticks_per_second
	for m: Mother in mothers.values():
		_run(m, tick, dt)
		if m.brain.state == MotherBrain.State.GONE:
			_remove(m)


## The mother of a species, or null.
func mother_of(species_id: StringName) -> Mother:
	return mothers.get(species_id)


## Removes every mother at once (what she carries is dropped).
func clear() -> void:
	for m: Mother in mothers.values():
		_remove(m)


## {"young", "eaters", "portions"} of the players' dragons of a species
## that a mother feeds. A dead one still counts: it is an egg again soon.
func needs_of(species_id: StringName) -> Dictionary:
	var out := {"young": 0, "eaters": 0, "portions": 0.0}
	for player: NetPlayer in session.players.values():
		var d := player.dragon
		if d.species.id != species_id or not d.stage.mother_feeds:
			continue
		out["young"] += 1
		if not d.is_egg():
			out["eaters"] += 1
		out["portions"] += d.stage.mother_portions
	return out


## Brings a mother to every nest whose young need one.
func _check_nests() -> void:
	for player: NetPlayer in session.players.values():
		var species := player.dragon.species
		if mothers.has(species.id) or not player.dragon.stage.mother_feeds:
			continue
		if session.world.clock.seconds < float(orphaned_until.get(species.id, 0.0)):
			continue  # she was killed; the young are on their own for now
		var nest := session.world.nests.ground_of(species)
		if nest != Vector3.INF:
			_arrive(species, nest)


## A mother for `species` flies in from out of sight.
func _arrive(species: DragonDef, nest: Vector3) -> Mother:
	var m := Mother.new()
	m.species = species
	m.brain = MotherBrain.new(nest, hash([session.world.world_seed, species.id, arrivals]))
	m.pilot = NpcPilot.new(species, WorldCreatureTerrain.new(session.world))
	var from := m.brain.away
	var yaw := atan2(-(nest.x - from.x), -(nest.z - from.z))
	m.pilot.place(from, yaw, true)
	m.dragon = session.add_npc_dragon(species, NAME, m.pilot.position, yaw, null, NpcDragon.KIND_MOTHER)
	m.npc = session.npc_of(m.dragon)
	m.npc.pilot = m.pilot
	# Her own young cannot hurt her.
	m.npc.family = species.id
	# Bound to the species, not to `m`: m holds the NPC, so an NPC holding m
	# would be a reference cycle and never be freed.
	m.npc.on_death = _died_of.bind(species.id)
	_show(m)
	# Hungry young at home: she comes with food.
	m.brain.carrying = needs_of(species.id)["eaters"] > 0
	mothers[species.id] = m
	arrivals += 1
	print("[life] a %s mother comes to her nest (dragon %d)" % [species.id, m.dragon.net_id])
	return m


func _remove(m: Mother) -> void:
	_put_down(m, m.dragon.carry_point())
	mothers.erase(m.species.id)
	session.remove_npc_dragon(m.dragon.net_id)
	print("[life] the %s mother has left" % m.species.id)


func _died_of(species_id: StringName) -> void:
	var m: Mother = mothers.get(species_id)
	if m != null:
		_died(m)


## She was killed (her body is left by the Session, which removes her
## dragon): what she carried falls, and her nest is orphaned for a while.
func _died(m: Mother) -> void:
	_put_down(m, m.dragon.carry_point())
	mothers.erase(m.species.id)
	deaths += 1
	var clock := session.world.clock
	orphaned_until[m.species.id] = clock.seconds + ORPHAN_DAYS * clock.day_length
	print("[life] the %s mother was killed; no mother comes to her nest for %.1f days" % [m.species.id, ORPHAN_DAYS])


func _run(m: Mother, tick: int, dt: float) -> void:
	var d := m.dragon
	var brain := m.brain
	var pilot := m.pilot
	if tick % SENSE_EVERY == 0:
		m.threat_id = _find_threat(m)
		m.food_waiting = _food_waiting(m)
	var needs := needs_of(m.species.id)
	if tick % SENSE_EVERY == 0:
		m.foe_id = _find_foe(m, needs["young"] > 0)
	var s := MotherSenses.new()
	s.position = pilot.position
	s.yaw = pilot.yaw
	s.on_ground = pilot.on_ground()
	s.young = needs["young"]
	s.eaters = needs["eaters"]
	s.food_waiting = m.food_waiting
	var threat := session.fauna.sim.get_creature(m.threat_id) if m.threat_id != 0 else null
	if threat != null:
		s.threat_id = threat.id
		s.threat_pos = threat.position
		s.threat_in_reach = session.combat.claw_would_hit(d, threat)
	s.claw_ready = tick >= m.npc.claw_ready_tick
	s.bite_ready = tick >= m.npc.bite_ready_tick
	var foe: Dragon = session.dragons.get(m.foe_id) if m.foe_id != 0 else null
	var view := NpcFight.look(session, m.npc, foe, tick)
	m.foe_id = view.id
	s.foe_id = view.id
	s.foe_pos = view.pos
	s.foe_airborne = view.airborne
	s.foe_in_claw = view.in_claw
	s.foe_in_bite = view.in_bite
	s.foe_in_ability = view.in_ability
	s.ability_ready = view.ability_ready
	var clock := session.world.clock
	brain.step(s, dt, dt * clock.rate() * 24.0 / maxf(clock.day_length, 0.001))
	pilot.step(brain.target, brain.fly, brain.run, dt, brain.face_yaw)
	d.eating = brain.head_down
	if brain.claw_target != 0:
		# The NPC strike every dragon nobody plays uses (the players' rules).
		session.combat.npc_claw(m.npc)
		if session.fauna.sim.get_creature(brain.claw_target) == null:
			m.threat_id = 0
	if brain.claw:
		session.combat.npc_claw(m.npc)
	elif brain.bite:
		session.combat.npc_bite(m.npc)
	NpcFight.act(session, m.npc, view, brain.ability, tick)
	if brain.foe != 0 and not is_nan(view.aim_yaw):
		m.npc.show(view.aim_yaw, view.aim_pitch)
	else:
		_show(m)
	_carry(m, needs)


## Copies the pilot's result to the Dragon node (what snapshots are made of).
func _show(m: Mother) -> void:
	m.npc.show(m.brain.look_yaw)


## Food in her mouth: made when the brain says she has some, kept at her
## mouth, put down in the nest when it says so (or when she gives up).
func _carry(m: Mother, needs: Dictionary) -> void:
	var items := session.world.items.items
	if m.item_id != 0 and not items.has(m.item_id):
		m.item_id = 0  # rotted away
	if m.brain.deliver:
		if m.item_id != 0:
			m.deliveries += 1
			print("[life] the %s mother brought food (%.1f portions)" % [m.species.id, (items[m.item_id] as FoodItem).portions])
		_put_down(m, m.dragon.mouth())
		return
	if not m.brain.carrying:
		_put_down(m, m.dragon.carry_point())
		return
	if m.item_id == 0:
		var food := FoodDef.load_by_id(m.species.mother_food)
		if food == null:
			return
		var item := FoodItem.new(0, food, m.dragon.carry_point())
		item.portions = maxf(needs["portions"], MIN_PORTIONS)
		item.carried_by = m.dragon.net_id
		item.rot_at = session.world.clock.seconds + FOOD_ROT_SECONDS
		m.item_id = session.add_item(item).id
	(items[m.item_id] as FoodItem).position = m.dragon.carry_point()


## Lets go of what she carries: it lies on the ground under `at`.
func _put_down(m: Mother, at: Vector3) -> void:
	var item: FoodItem = session.world.items.items.get(m.item_id)
	m.item_id = 0
	if item == null:
		return
	item.carried_by = 0
	item.position = session.combat.ground_below(at)
	item.version += 1


## The animal near the nest she should drive off: a predator before any
## other, then the nearest to the nest (0 = none). Fish and animals in a
## dragon's mouth are left alone.
func _find_threat(m: Mother) -> int:
	var nest := m.brain.nest
	var best := 0
	var best_score := INF
	for c: Creature in session.fauna.sim.creatures.values():
		if c.is_fish() or c.state == Creature.State.HELD:
			continue
		var dist := Vector2(c.position.x - nest.x, c.position.z - nest.z).length()
		if dist > GUARD_RANGE:
			continue
		var score := dist + (0.0 if c.def.behaviour == FaunaDef.PREDATOR else GUARD_RANGE)
		if score < best_score:
			best_score = score
			best = c.id
	return best


## The dragon she must fight (0 = none): one that hurt her lately before
## any other, then the nearest to the nest. Eggs, the dead, her family
## (players of her species) and other mothers are no foes.
func _find_foe(m: Mother, young: bool) -> int:
	var nest := m.brain.nest
	var at := m.pilot.position
	var best := 0
	var best_score := INF
	for other: Dragon in session.dragons.values():
		if other == m.dragon or other.vitals.dead or other.is_egg() or not session.combat.can_hurt(m.dragon, other):
			continue
		var npc := session.npc_of(other)
		if npc != null and npc.kind == NpcDragon.KIND_MOTHER:
			continue
		var p := other.global_position
		var provoked := NpcFight.provoked(m.npc, other)
		var from_nest := p.distance_to(nest)
		if not AggressionRules.guards_against(from_nest, p.distance_to(at), young, provoked, other.net_id == m.foe_id):
			continue
		var score := from_nest - (1000.0 if provoked else 0.0)
		if score < best_score:
			best_score = score
			best = other.net_id
	return best


## Whether food of the kind she brings still lies at the nest.
func _food_waiting(m: Mother) -> bool:
	var nest := m.brain.nest
	for item: FoodItem in session.world.items.items.values():
		if item.carried_by == 0 and not item.is_corpse() and not item.is_part() and item.def.id == m.species.mother_food \
				and Vector2(item.position.x - nest.x, item.position.z - nest.z).length() <= FOOD_RANGE:
			return true
	return false
