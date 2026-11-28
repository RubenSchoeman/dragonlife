class_name GuardianService
extends RefCounted
## What every guardian of a nest does on the server, shared by the
## mothers (MotherService: the species' nest) and the mates (MateService:
## a player's built nest). Each tick `_run` fills a guardian's senses, runs
## its MotherBrain and NpcPilot, copies the result to its Dragon node
## (others see it through the normal snapshots) and does what the brain
## asks: claw at an animal (CombatService.npc_claw), carry food home, put
## it in the nest. It also names the dragon the guardian must fight
## (AggressionRules.guards_against: one that is not family near the nest
## while it guards, or one that hurt it) and applies its strikes and
## ability on it (NpcFight).
## See docs/design/life_cycle.md, "Mother", docs/design/nesting.md, "The
## mate", and docs/design/npc_dragons.md, "Dangers at the nest".

## Physics ticks between looks for animals, food and foes at the nest.
const SENSE_EVERY := 6
## Animals within this distance of the nest (m) are driven off.
const GUARD_RANGE := 25.0
## Food within this distance of the nest (m) counts as waiting there.
const FOOD_RANGE := 8.0
## World seconds before food it brought rots away (half a day).
const FOOD_ROT_SECONDS := 600.0
## Portions it brings when nobody's share adds up to more.
const MIN_PORTIONS := 0.5

var session: Session


func _init(p_session: Session = null) -> void:
	session = p_session


## One tick of a guardian. `needs`: {"young", "eaters", "portions"} of the
## dragons it feeds; `guards`: it fights strange dragons near the nest
## (else only those that hurt it).
func _run(m: Guardian, tick: int, dt: float, needs: Dictionary, guards: bool) -> void:
	var d := m.dragon
	var brain := m.brain
	var pilot := m.pilot
	var s := MotherSenses.new()
	s.position = pilot.position
	s.yaw = pilot.yaw
	s.on_ground = pilot.on_ground()
	var owner_name := brain.order_by if brain.order_by != "" else m.owner
	var owner: Dragon = session.orders.owner_dragon(owner_name) if m.is_mate() and brain.order != OrderRules.HOME else null
	if owner != null:
		s.owner_id = owner.net_id
		s.owner_pos = owner.global_position
		s.owner_airborne = owner.motion.mode == DragonMode.AIR
	var acting := brain.acting_order(s)
	if tick % SENSE_EVERY == 0:
		m.food_waiting = _food_waiting(m)
		if acting == OrderRules.ATTACK:
			m.hostile = session.orders.hostile_for(owner_name, m.hostile)
			m.threat_id = m.hostile if m.hostile > 0 else 0
			m.foe_id = -m.hostile if m.hostile < 0 else _find_foe(m, false)
		else:
			m.hostile = 0
			m.threat_id = _find_threat(m) if acting == OrderRules.HOME else 0
			m.foe_id = _find_foe(m, guards and acting == OrderRules.HOME)
	s.young = needs["young"]
	s.eaters = needs["eaters"]
	s.hungry = needs.get("hungry", needs["eaters"])
	s.food_waiting = m.food_waiting
	var threat := session.fauna.sim.get_creature(m.threat_id) if m.threat_id != 0 and session.fauna.sim != null else null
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
func _show(m: Guardian) -> void:
	m.npc.show(m.brain.look_yaw)


## Food in its mouth: made when the brain says it has some, kept at its
## mouth, put down in the nest when it says so (or when it gives up).
func _carry(m: Guardian, needs: Dictionary) -> void:
	var items := session.world.items.items
	if m.item_id != 0 and not items.has(m.item_id):
		m.item_id = 0  # rotted away
	if m.brain.deliver:
		if m.item_id != 0:
			m.deliveries += 1
			# Her call: food is in the nest.
			session.cue(&"mother_call", m.dragon.mouth(), 1.0, m.dragon.size())
			print("[life] the %s %s brought food (%.1f portions)" % [m.species.id, "mate" if m.is_mate() else "mother", (items[m.item_id] as FoodItem).portions])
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


## Lets go of what it carries: it lies on the ground under `at`.
func _put_down(m: Guardian, at: Vector3) -> void:
	var item: FoodItem = session.world.items.items.get(m.item_id)
	m.item_id = 0
	if item == null:
		return
	item.carried_by = 0
	item.position = session.combat.ground_below(at)
	item.version += 1


## The animal near the nest it should drive off: a predator before any
## other, then the nearest to the nest (0 = none). Fish and animals in a
## dragon's mouth are left alone.
func _find_threat(m: Guardian) -> int:
	var sim := session.fauna.sim
	if sim == null:
		return 0
	var nest := m.brain.nest
	var best := 0
	var best_score := INF
	for c: Creature in sim.creatures.values():
		if c.is_fish() or c.def.is_siege() or c.state == Creature.State.HELD:
			continue
		var dist := Vector2(c.position.x - nest.x, c.position.z - nest.z).length()
		if dist > GUARD_RANGE:
			continue
		var score := dist + (0.0 if c.def.behaviour == FaunaDef.PREDATOR else GUARD_RANGE)
		if score < best_score:
			best_score = score
			best = c.id
	return best


## The dragon it must fight (0 = none): one that hurt it lately before any
## other, then the nearest to the nest. Eggs, the dead, its family (those
## it cannot hurt: for a mother the players of her species, for a mate its
## player) and other guardians are no foes.
func _find_foe(m: Guardian, guards: bool) -> int:
	var nest := m.brain.nest
	var at := m.pilot.position
	var best := 0
	var best_score := INF
	for other: Dragon in session.dragons.values():
		if other == m.dragon or other.vitals.dead or other.is_egg() or not session.combat.can_hurt(m.dragon, other):
			continue
		var npc := session.npc_of(other)
		if npc != null and npc.is_guardian():
			continue
		var p := other.global_position
		var provoked := NpcFight.provoked(m.npc, other)
		var from_nest := p.distance_to(nest)
		if not AggressionRules.guards_against(from_nest, p.distance_to(at), guards, provoked, other.net_id == m.foe_id):
			continue
		var score := from_nest - (1000.0 if provoked else 0.0)
		if score < best_score:
			best_score = score
			best = other.net_id
	return best


## Whether food of the kind it brings still lies at the nest.
func _food_waiting(m: Guardian) -> bool:
	var nest := m.brain.nest
	for item: FoodItem in session.world.items.items.values():
		if item.carried_by == 0 and not item.is_corpse() and item.is_food() and item.def.id == m.species.mother_food \
				and Vector2(item.position.x - nest.x, item.position.z - nest.z).length() <= FOOD_RANGE:
			return true
	return false
