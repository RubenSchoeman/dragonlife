class_name NpcFight
extends RefCounted
## What the services of NPC dragons share to let one fight another dragon
## (server): what it knows of the other this tick (`look`) and the use of
## its ability on it (`act`). Strikes go through CombatService.npc_claw and
## npc_bite. See docs/design/npc_dragons.md, "Aggression by size".

## A dragon this high (m) over the ground or the water is up in the air.
const AIRBORNE_HEIGHT := 6.0
## It shoots its projectile ability at a dragon within this distance (m).
const SHOT_RANGE := 30.0
## Seconds it leaves between two shots (a player's ability allows more).
const SHOT_PAUSE := 2.5
## It starts to breathe with at least this share of its ability bar (and
## goes on until the bar is empty).
const BREATH_START := 0.2


## Whether `other` hurt this NPC dragon lately.
static func provoked(npc: NpcDragon, other: Dragon) -> bool:
	return npc.last_attacker == other.net_id and npc.since_hurt < AggressionRules.GRUDGE_SECONDS


## What `npc` knows of `foe` this tick (an empty view for null or a dead one).
static func look(session: Session, npc: NpcDragon, foe: Dragon, tick: int) -> FoeView:
	var v := FoeView.new()
	if foe == null or foe.vitals.dead:
		return v
	var d := npc.dragon
	var combat := session.combat
	var at := foe.global_position
	v.id = foe.net_id
	v.pos = at
	v.ratio = AggressionRules.size_ratio(d.def, foe.def)
	v.provoked = provoked(npc, foe)
	var floor_y := npc.pilot.floor_at(at.x, at.z) if npc.pilot != null else at.y
	v.airborne = at.y - floor_y > AIRBORNE_HEIGHT
	v.in_claw = combat.claw_would_hit_dragon(d, foe)
	v.in_bite = combat.bite_would_reach_dragon(d, foe)
	var ab := d.ability
	if ab == null:
		return v
	# Its head turns to the other dragon as far as it can.
	var origin := AbilityRules.mouth(d.def, d.global_position, d.motion.yaw)
	var centre := CombatRules.dragon_centre(foe.def, at)
	var to := centre - origin
	v.aim_yaw = atan2(-to.x, -to.z)
	var energy := d.vitals.energy.value
	if ab.is_breath():
		v.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())
		v.in_ability = AbilityRules.in_cone(ab, origin, AbilityRules.aim(d.motion.yaw, v.aim_yaw, v.aim_pitch), centre, CombatRules.dragon_radius(foe.def))
		v.ability_ready = energy >= (AbilityRules.BREATH_MIN if d.breathing else maxf(d.vitals.energy.max_value * BREATH_START, AbilityRules.BREATH_MIN))
	else:
		v.aim_pitch = AbilityRules.lob_pitch(ab, to)
		# Not at a dragon in the air: a lobbed shot is for one on the ground,
		# and one that flees by air is safe from it.
		# Nor at one its claw or teeth reach: it strikes with those.
		v.in_ability = not v.airborne and not v.in_claw and not v.in_bite and to.length() <= SHOT_RANGE and absf(angle_difference(d.motion.yaw, v.aim_yaw)) <= AbilityRules.AIM_YAW_MAX
		v.ability_ready = tick >= npc.ability_ready_tick and AbilityRules.can_shoot(ab, energy, 1.0)
	return v


## This tick's use of the ability on the dragon of `v` (`use` false: none):
## a breath is the breathing flag on its dragon (AbilityService does the
## rest), a projectile is shot where the head now points.
static func act(session: Session, npc: NpcDragon, v: FoeView, use: bool, tick: int) -> void:
	var d := npc.dragon
	var ab := d.ability
	use = use and ab != null and v.id != 0
	d.breathing = use and ab.is_breath()
	if not use:
		return
	d.input.look_yaw = v.aim_yaw
	d.input.look_pitch = v.aim_pitch
	if not ab.is_breath() and session.abilities.npc_shoot(npc) == "shot":
		npc.ability_ready_tick = maxi(npc.ability_ready_tick, tick + roundi(SHOT_PAUSE * Engine.physics_ticks_per_second))
