class_name MotherService
extends GuardianService
## The mothers of a session (server only): one NPC adult per species' nest
## while a player's dragon of that species is in a stage the mother feeds.
## She is a guardian of that nest (GuardianService runs her: senses,
## MotherBrain, pilot, food, foes); here: when she comes, leaves and dies.
## See docs/design/life_cycle.md, "Mother", and docs/design/npc_dragons.md,
## "Dangers at the nest".

## Physics ticks between checks of who needs a mother (twice a second).
const CHECK_EVERY := 30
## In-game days a nest stays without a mother after she was killed.
const ORPHAN_DAYS := 1.0
const NAME := "Mother"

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
	super(p_session)


## Server, every physics tick (after the players' dragons moved, before
## snapshots are sent).
func server_tick(tick: int) -> void:
	if session.world == null:
		return
	if tick % CHECK_EVERY == 0 and enabled:
		_check_nests()
	var dt := 1.0 / Engine.physics_ticks_per_second
	for m: Guardian in mothers.values():
		_run_mother(m, tick, dt)
		if m.brain.state == MotherBrain.State.GONE:
			_remove(m)


## The mother of a species, or null.
func mother_of(species_id: StringName) -> Guardian:
	return mothers.get(species_id)


## Removes every mother at once (what she carries is dropped).
func clear() -> void:
	for m: Guardian in mothers.values():
		_remove(m)


## {"young", "eaters", "hungry", "portions"} of the players' dragons of a
## species that a mother feeds. A dead one still counts: it is an egg again
## soon.
func needs_of(species_id: StringName) -> Dictionary:
	var out := {"young": 0, "eaters": 0, "hungry": 0, "portions": 0.0}
	var food := FoodDef.load_by_id(DragonDef.load_by_id(species_id).mother_food)
	for player: NetPlayer in session.players.values():
		var d := player.dragon
		if d == null or d.species.id != species_id or not d.stage.mother_feeds or _has_own_nest(player):
			continue
		out["young"] += 1
		if not d.is_egg():
			out["eaters"] += 1
			var share := d.stage.mother_portions * (food.food if food != null else 0.0)
			if not d.vitals.dead and MotherBrain.is_hungry(d.vitals.food.max_value - d.vitals.food.value, share):
				out["hungry"] += 1
		out["portions"] += d.stage.mother_portions
	return out


## A player living on as the young of its own built nest (bloodline): its
## mate feeds it there, not the species' mother.
func _has_own_nest(player: NetPlayer) -> bool:
	var n := session.nesting.nest_of(player.player_name)
	return n != null and n.species == player.dragon.species.id


## Brings a mother to every nest whose young need one.
func _check_nests() -> void:
	for player: NetPlayer in session.players.values():
		if player.dragon == null:
			continue
		var species := player.dragon.species
		if mothers.has(species.id) or not player.dragon.stage.mother_feeds or _has_own_nest(player):
			continue
		if session.world.clock.seconds < float(orphaned_until.get(species.id, 0.0)):
			continue  # she was killed; the young are on their own for now
		var nest := session.world.nests.ground_of(species)
		if nest != Vector3.INF:
			_arrive(species, nest)


## A mother for `species` flies in from out of sight.
func _arrive(species: DragonDef, nest: Vector3) -> Guardian:
	var m := Guardian.new()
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


func _remove(m: Guardian) -> void:
	_put_down(m, m.dragon.carry_point())
	mothers.erase(m.species.id)
	session.remove_npc_dragon(m.dragon.net_id)
	print("[life] the %s mother has left" % m.species.id)


func _died_of(species_id: StringName) -> void:
	var m: Guardian = mothers.get(species_id)
	if m != null:
		_died(m)


## She was killed (her body is left by the Session, which removes her
## dragon): what she carried falls, and her nest is orphaned for a while.
func _died(m: Guardian) -> void:
	_put_down(m, m.dragon.carry_point())
	mothers.erase(m.species.id)
	deaths += 1
	var clock := session.world.clock
	orphaned_until[m.species.id] = clock.seconds + ORPHAN_DAYS * clock.day_length
	print("[life] the %s mother was killed; no mother comes to her nest for %.1f days" % [m.species.id, ORPHAN_DAYS])


func _run_mother(m: Guardian, tick: int, dt: float) -> void:
	var needs := needs_of(m.species.id)
	_run(m, tick, dt, needs, needs["young"] > 0)
