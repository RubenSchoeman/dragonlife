class_name Vitals
extends RefCounted
## A body's (a dragon's or a human's) health, food, water, stamina and ability energy, and the rules
## that move them. Plain class: the server calls `step()` every physics tick
## (the owner's client only holds a copy for its HUD). Numbers come from the
## body's BodyDef (DragonDef, HumanPlayerDef), ratios from WorldSettings.
## See docs/design/vitals.md.

const STATS: Array[String] = ["health", "food", "water", "stamina", "energy"]
const PACKED_SIZE := 7
const FLAG_DEAD := 1
const FLAG_EXHAUSTED := 2
const FLAG_ASLEEP := 4

var def: BodyDef
var health: Stat
var food: Stat
var water: Stat
var stamina: Stat
var energy: Stat
## Health reached zero. Nothing drains or recovers until `reset()`.
var dead := false
## Asleep (a dragon on a wall or roof: DragonSleep). Never saved: a loaded
## body is awake. Any hurt wakes it.
var asleep := false
## Stamina ran out; cannot flap or run until it is back to
## `def.exhaustion_recover` of its maximum.
var exhausted := false
## Seconds until a dead dragon comes back (set by the Session).
var respawn_in := 0.0
## What the dragon did in the last step (VitalsActivity), for display.
var activity: int = VitalsActivity.REST
## Seconds since stamina was last spent (regen waits for a moment).
var since_spent := 1000.0


func _init(p_def: BodyDef = null) -> void:
	def = p_def if p_def != null else DragonDef.new()
	health = Stat.new(def.max_health)
	food = Stat.new(def.max_food)
	water = Stat.new(def.max_water)
	stamina = Stat.new(def.max_stamina)
	energy = Stat.new(def.max_energy)


## Takes new maximums from `new_def` (a dragon grew); each bar keeps its
## share of its maximum.
func resize(new_def: BodyDef) -> void:
	def = new_def
	for s in STATS:
		var st := stat(s)
		var share := st.fraction()
		st.max_value = maxf(float(def.get("max_" + s)), 0.001)
		st.value = share * st.max_value


func stat(stat_name: String) -> Stat:
	match stat_name:
		"health": return health
		"food": return food
		"water": return water
		"stamina": return stamina
		"energy": return energy
	return null


## Everything full, alive, rested.
func reset() -> void:
	for s in STATS:
		stat(s).fill()
	dead = false
	exhausted = false
	respawn_in = 0.0
	since_spent = 1000.0


## One tick. `activity`: VitalsActivity; `ratios`: WorldSettings.effective().
func step(p_activity: int, ratios: WorldSettings, delta: float) -> void:
	if dead:
		return
	activity = p_activity
	var drain := VitalsActivity.drain(activity)
	food.add(-def.food_drain * drain * ratios.hunger * delta)
	water.add(-def.water_drain * drain * ratios.thirst * delta)

	var hurt := 0.0
	if food.is_empty():
		hurt += def.starve_damage
	if water.is_empty():
		hurt += def.thirst_damage
	if hurt > 0.0:
		damage(hurt * delta, ratios)
		if dead:
			return
	elif food.fraction() >= def.regen_threshold and water.fraction() >= def.regen_threshold and not health.is_full():
		var gained := health.add(def.health_regen * delta * (DragonSleep.RECOVERY if activity == VitalsActivity.SLEEP else 1.0))
		food.add(-gained * def.regen_food_cost)

	var cost := VitalsActivity.stamina_cost(def, activity)
	if cost > 0.0 and ratios.stamina_cost > 0.0:
		spend_stamina(cost * delta, ratios)
	else:
		_recover_stamina(delta)
	energy.add(def.energy_regen * delta)


## Uses stamina (already scaled by nothing; the ratio is applied here).
## Empty stamina makes the dragon exhausted.
func spend_stamina(amount: float, ratios: WorldSettings) -> void:
	var cost := amount * ratios.stamina_cost
	if cost <= 0.0 or dead:
		return
	stamina.add(-cost)
	since_spent = 0.0
	if stamina.is_empty():
		exhausted = true


## Whether a one-off action costing `amount` can be paid now.
func can_spend_stamina(amount: float, ratios: WorldSettings) -> bool:
	return not dead and not exhausted and stamina.value >= amount * ratios.stamina_cost


func _recover_stamina(delta: float) -> void:
	since_spent += delta
	if since_spent < def.stamina_regen_delay:
		return
	var rate := def.glide_stamina_regen if activity == VitalsActivity.GLIDE else def.stamina_regen
	if activity == VitalsActivity.SLEEP:
		rate *= DragonSleep.RECOVERY
	if food.is_empty() or water.is_empty():
		rate *= 0.5
	stamina.add(rate * delta)
	if exhausted and stamina.fraction() >= def.exhaustion_recover:
		exhausted = false


## Hurts the dragon (times `damage_taken`). Returns the health lost.
func damage(amount: float, ratios: WorldSettings) -> float:
	var hurt := amount * ratios.damage_taken
	if hurt <= 0.0 or dead:
		return 0.0
	var lost := -health.add(-hurt)
	asleep = false  # being hurt wakes it
	if health.is_empty():
		die()
	return lost


func die() -> void:
	dead = true
	asleep = false
	exhausted = false
	health.value = 0.0


## Health lost by hitting the ground at `impact_speed` m/s (before
## ratios): none up to `fall_damage_speed`, all of it at `fall_lethal_speed`.
static func fall_damage(p_def: BodyDef, impact_speed: float) -> float:
	var span := maxf(p_def.fall_lethal_speed - p_def.fall_damage_speed, 0.001)
	return clampf((impact_speed - p_def.fall_damage_speed) / span, 0.0, 1.0) * p_def.max_health


## How hard a body moving at `velocity` hits the ground (m/s): its speed
## down, plus half of any forward speed above its safe one (a dragon's
## glide: a plain glide or a braked landing is safe; flying into the ground
## in a dive is not).
static func impact_speed(p_def: BodyDef, velocity: Vector3) -> float:
	var forward := Vector2(velocity.x, velocity.z).length()
	return maxf(-velocity.y, 0.0) + maxf(forward - p_def.safe_forward_speed(), 0.0) * 0.5


func describe() -> String:
	var parts := PackedStringArray()
	for s in STATS:
		parts.append("%s %.1f/%.0f" % [s, stat(s).value, stat(s).max_value])
	var state := "dead (back in %.0f s)" % respawn_in if dead else ("exhausted" if exhausted else VitalsActivity.NAMES[activity])
	return "%s; %s" % [", ".join(parts), state]


## For saves.
func to_dict() -> Dictionary:
	var d := {}
	for s in STATS:
		d[s] = snappedf(stat(s).value, 0.01)
	d["exhausted"] = exhausted
	return d


func from_dict(d: Dictionary) -> void:
	for s in STATS:
		if d.has(s):
			stat(s).set_value(float(d[s]))
	exhausted = bool(d.get("exhausted", false))
	dead = health.is_empty()
	if dead:
		# A save made while dead: come back alive (the respawn would have).
		reset()


## Compact copy for the owner's HUD: each stat as 0..255 of its maximum,
## flags, respawn countdown in tenths of a second (capped).
func pack() -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(PACKED_SIZE)
	for i in STATS.size():
		buf.encode_u8(i, roundi(stat(STATS[i]).fraction() * 255.0))
	buf.encode_u8(5, (FLAG_DEAD if dead else 0) | (FLAG_EXHAUSTED if exhausted else 0) | (FLAG_ASLEEP if asleep else 0))
	buf.encode_u8(6, clampi(roundi(respawn_in * 10.0), 0, 255))
	return buf


## Applies a packed copy (client). False if the bytes are too short.
func apply_packed(buf: PackedByteArray) -> bool:
	if buf.size() < PACKED_SIZE:
		return false
	for i in STATS.size():
		var s := stat(STATS[i])
		s.value = s.max_value * buf.decode_u8(i) / 255.0
	var flags := buf.decode_u8(5)
	dead = (flags & FLAG_DEAD) != 0
	exhausted = (flags & FLAG_EXHAUSTED) != 0
	asleep = (flags & FLAG_ASLEEP) != 0
	respawn_in = buf.decode_u8(6) / 10.0
	return true
