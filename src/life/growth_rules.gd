class_name GrowthRules
extends RefCounted
## Growing up: which stage a dragon of a given age is in, and the grown
## copies of its species' numbers and ability for a stage. Plain rules (no
## scene tree). See docs/design/life_cycle.md.

## Lengths scaled by the stage's `size`.
const LENGTHS: Array[StringName] = [&"body_length", &"body_radius", &"neck_length", &"tail_length", &"leg_length",
		&"wing_length", &"ridge_height", &"float_depth", &"dig_radius", &"dig_reach", &"bite_reach", &"claw_reach", &"tail_reach", &"gust_reach", &"cling_reach"]
## Also scaled by `head_scale`.
const HEAD: Array[StringName] = [&"head_length", &"horn_length"]
const SPEEDS: Array[StringName] = [&"walk_speed", &"run_speed", &"climb_speed", &"flap_speed", &"flap_sprint_speed", &"flap_cruise_speed", &"flap_climb",
		&"glide_speed", &"dive_speed", &"stoop_speed", &"brake_speed", &"swim_speed", &"swim_sprint_speed", &"swim_vertical_speed"]
const HEALTH: Array[StringName] = [&"max_health", &"health_regen", &"starve_damage", &"thirst_damage"]
const CAPACITY: Array[StringName] = [&"max_food", &"max_water", &"max_energy", &"energy_regen", &"eat_rate", &"drink_rate"]
const DRAINS: Array[StringName] = [&"food_drain", &"water_drain"]
const STAMINA: Array[StringName] = [&"max_stamina", &"stamina_regen", &"glide_stamina_regen"]
const FLIGHT: Array[StringName] = [&"flap_stamina", &"flap_sprint_stamina"]
const STRENGTH: Array[StringName] = [&"bite_damage", &"claw_damage", &"tail_damage", &"grip_damage", &"carry_capacity"]


## Rocks per second of an egg whose movement keys are held (the EggModel
## swings at this rate).
const ROCK_RATE := 2.2


static var _cached: Array[GrowthStageDef] = []


## Every stage in content, youngest first (read once).
static func stages() -> Array[GrowthStageDef]:
	if not _cached.is_empty():
		return _cached
	var out: Array[GrowthStageDef] = []
	for s: Variant in ContentRegistry.all("growth"):
		out.append(s)
	out.sort_custom(func(a: GrowthStageDef, b: GrowthStageDef) -> bool: return a.from_day < b.from_day)
	_cached = out
	return out


## The stage of a dragon `age_days` old: the last whose `from_day` is not
## after it (an adult default when there are no stages).
static func stage_for(age_days: float, list: Array[GrowthStageDef] = stages()) -> GrowthStageDef:
	var found: GrowthStageDef = null
	for s in list:
		if s.from_day <= age_days:
			found = s
	if found == null:
		found = list[0] if not list.is_empty() else adult()
	return found


## The stage after `stage`, or null for the last one.
static func next_stage(stage: GrowthStageDef, list: Array[GrowthStageDef] = stages()) -> GrowthStageDef:
	for s in list:
		if s.from_day > stage.from_day:
			return s
	return null


## The stage with this id (content), or null.
static func by_id(id: StringName) -> GrowthStageDef:
	return ContentRegistry.get_def("growth", id) as GrowthStageDef


## The oldest stage (the adult), or a default adult.
static func adult(list: Array[GrowthStageDef] = []) -> GrowthStageDef:
	if not list.is_empty():
		return list[-1]
	var fallback := GrowthStageDef.new()
	fallback.id = &"adult"
	return fallback


## Days of age: `delta` real seconds at the
## clock's time scale and the world's growth speed, in days of `day_length`.
static func age_step(delta: float, time_scale: float, growth_speed: float, day_length: float) -> float:
	return delta * time_scale * growth_speed / maxf(day_length, 0.001)


## Days of age an egg gains for `delta` real seconds of rocking, on top of
## its plain ageing: each rock is `stage.rock_seconds` of hatching time.
static func rock_step(stage: GrowthStageDef, delta: float, time_scale: float, growth_speed: float, day_length: float) -> float:
	if stage == null or not stage.is_egg:
		return 0.0
	return age_step(delta * ROCK_RATE * stage.rock_seconds, time_scale, growth_speed, day_length)


## Real seconds until a dragon `age_days` old reaches `day`, at the clock's
## time scale and the world's growth speed (INF when growth is stopped).
static func seconds_until(age_days: float, day: float, time_scale: float, growth_speed: float, day_length: float) -> float:
	var rate := age_step(1.0, time_scale, growth_speed, day_length)
	if rate <= 0.0:
		return INF
	return maxf(day - age_days, 0.0) / rate


## The first egg stage in content, or null.
static func egg(list: Array[GrowthStageDef] = stages()) -> GrowthStageDef:
	for s in list:
		if s.is_egg:
			return s
	return null


## The age (days) an egg of `stage` hatches at: the next stage's start
## (INF when there is none).
static func hatch_day(stage: GrowthStageDef, list: Array[GrowthStageDef] = stages()) -> float:
	var next := next_stage(stage, list)
	return next.from_day if next != null else INF


## A copy of the species' numbers for `stage` (same id). An all-ones stage
## gives an equal copy.
static func grown_def(species: DragonDef, stage: GrowthStageDef) -> DragonDef:
	var d := species.duplicate() as DragonDef
	_scale(d, LENGTHS, stage.size)
	d.model_scale *= stage.size
	_scale(d, HEAD, stage.size * stage.head_scale)
	_scale(d, SPEEDS, stage.speed)
	d.glide_sink *= stage.sink
	_scale(d, HEALTH, stage.health)
	_scale(d, CAPACITY, stage.capacity)
	_scale(d, DRAINS, stage.capacity * stage.hunger)
	_scale(d, STAMINA, stage.stamina)
	_scale(d, FLIGHT, stage.flight_cost)
	_scale(d, STRENGTH, stage.strength)
	d.dig_rate *= stage.dig
	return d


## A copy of the species' ability for `stage`, or null when the stage cannot
## use it. Damage and effect × `ability`; reach and size × `size`; costs ×
## `capacity` (a smaller bar empties in the same time).
static func grown_ability(ability: AbilityDef, stage: GrowthStageDef) -> AbilityDef:
	if ability == null or stage.ability <= 0.0:
		return null
	var a := ability.duplicate() as AbilityDef
	a.damage *= stage.ability
	a.damage_per_second *= stage.ability
	a.effect_strength *= stage.ability
	a.reach *= stage.size
	a.splash_radius *= stage.size
	a.crater_radius *= stage.size
	a.particle_size *= stage.size
	a.energy_per_second *= stage.capacity
	a.energy_per_use *= stage.capacity
	return a


static func _scale(d: DragonDef, fields: Array[StringName], ratio: float) -> void:
	for f in fields:
		d.set(f, float(d.get(f)) * ratio)
