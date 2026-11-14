class_name NpcDragon
extends RefCounted
## The server's record of one dragon nobody plays (a mother, a wild dragon,
## a still target): its Dragon node, what abilities have left on it, who
## hurt it last, and who is told when it dies. Its health is its Dragon's
## Vitals; nothing drains it but damage, and it comes back while it is left
## alone. Kept in Session.npcs by net id. See docs/design/npc_dragons.md.

## A still one made with the `npc` command.
const KIND_STILL := &"still"
const KIND_MOTHER := &"mother"
const KIND_WILD := &"wild"
## A player's mate, guardian of its built nest (MateService).
const KIND_MATE := &"mate"
## An egg or young dragon of a player's built nest (BroodService).
const KIND_YOUNG := &"young"
## Seconds without being hurt before its health comes back.
const REGEN_WAIT := 10.0

## World ratios do not apply to NPC dragons (they are about players).
static var plain_ratios := WorldSettings.new()

var dragon: Dragon
var vitals: Vitals
var kind: StringName = &""
## Moves it (may be null: then nothing here does).
var pilot: NpcPilot
## Burning, slowed, pushed.
var effects := StatusEffects.new()
## Players of this species cannot hurt it (&"" = anyone can).
var family: StringName = &""
## A mate or a young dragon of a player's nest: the name of that player,
## who cannot hurt it and whom it cannot hurt; the mate and the young of
## one nest cannot hurt each other either ("" = none).
var mate_of := ""
## Net id of the dragon that hurt it last (0 = none, or an animal did), and
## seconds since it was last hurt.
var last_attacker := 0
var since_hurt := 1000.0
## Times it was hurt (tests, the `npc` command).
var hits := 0
## Server ticks when its bite and its claw can strike again, and what it
## has done with them (CombatService.npc_bite, npc_claw).
var bite_ready_tick := 0
var claw_ready_tick := 0
var bites := 0
var claws := 0
var kills := 0
## Server tick when its projectile ability can shoot again, shots fired,
## and seconds it has breathed its breath (AbilityService).
var ability_ready_tick := 0
var shots := 0
var breath_seconds := 0.0
## Called with no arguments when it has died, before its node is removed.
var on_death := Callable()


func _init(p_dragon: Dragon = null, p_vitals: Vitals = null) -> void:
	dragon = p_dragon
	vitals = p_vitals if p_vitals != null else (p_dragon.vitals if p_dragon != null else Vitals.new())


## A guardian of a nest (a mother or a mate).
func is_guardian() -> bool:
	return kind == KIND_MOTHER or kind == KIND_MATE


## Takes `amount` health (already times the attacker's ratios). Returns the
## health lost.
func hurt(amount: float, attacker_id: int = 0) -> float:
	var lost := vitals.damage(amount, plain_ratios)
	if lost > 0.0:
		last_attacker = attacker_id
		since_hurt = 0.0
		hits += 1
	return lost


## One tick: the effects' timers, burning, and health coming back. Returns
## true when it is dead.
func step(dt: float) -> bool:
	if vitals.dead:
		return true
	since_hurt += dt
	if dragon != null:
		dragon.bite_anim = maxf(dragon.bite_anim - dt, 0.0)
		dragon.claw_anim = maxf(dragon.claw_anim - dt, 0.0)
		dragon.display_anim = maxf(dragon.display_anim - dt, 0.0)
	var burnt := effects.step(dt)
	if burnt > 0.0:
		hurt(burnt, -effects.burn_source)
	elif since_hurt >= REGEN_WAIT:
		vitals.health.add(vitals.def.health_regen * dt)
	# Its ability bar comes back by itself, as a player's does.
	vitals.energy.add(vitals.def.energy_regen * dt)
	if pilot != null:
		pilot.speed_factor = effects.speed_factor()
		pilot.knock = effects.knock_velocity()
	return vitals.dead


## Copies the pilot's result to the Dragon node (what snapshots are made
## of). `look_yaw`, `look_pitch`: where the head looks (NAN = straight ahead).
func show(look_yaw: float = NAN, look_pitch: float = 0.0) -> void:
	if pilot == null or dragon == null:
		return
	var d := dragon
	d.global_position = pilot.position
	d.rotation.y = pilot.yaw
	d.motion.yaw = pilot.yaw
	d.motion.velocity = pilot.velocity
	d.motion.mode = pilot.mode
	d.motion.flapping = pilot.flapping
	d.motion.turn_rate = pilot.turn_rate
	d.input.look_yaw = pilot.yaw if is_nan(look_yaw) else look_yaw
	d.input.look_pitch = look_pitch


func describe() -> String:
	var p := dragon.global_position
	var text := "%d: %s %s %s%s at (%.0f, %.0f, %.0f), health %.0f/%.0f" % [dragon.net_id, dragon.species.id, dragon.stage.id,
			dragon.player_name, "" if kind == &"" else " (%s)" % kind, p.x, p.y, p.z, vitals.health.value, vitals.health.max_value]
	if hits > 0:
		text += ", hurt %d times (last by dragon %d)" % [hits, last_attacker]
	var fx := effects.describe()
	return text if fx.is_empty() else "%s, %s" % [text, fx]
