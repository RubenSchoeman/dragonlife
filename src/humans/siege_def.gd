class_name SiegeDef
extends FaunaDef
## One kind of siege engine as data (`content/siege/<id>.tres`): a catapult.
## It is a Creature like a human (spawned by its castle's garrison, synced,
## drawn, hurt, saved as a count) that never moves: SiegeBrain turns it to a
## dragon in range and FaunaSim throws its missile while a crew stands by.
## See docs/design/siege.md, "Catapults".

@export_group("Siege")
## The garrison role that counts it (CastleGarrison).
@export var role: StringName = &"catapult"
## The ability it throws (a `siege` projectile).
@export var missile: StringName = &"catapult_stone"
## Footmen posted beside it; it throws only with one of them near.
@export_range(0, 6) var crew := 2
## A crewman counts as at his post within this distance (m).
@export var crew_reach := 5.0
## It throws at a dragon this far away at least, and at most (m, from the
## arm; never past 90 % of the missile's flat reach either).
@export var min_range := 35.0
@export var max_range := 130.0
## Aim error (rad, σ): this much at any distance, plus this much per metre.
@export_range(0.0, 0.5) var aim_spread := 0.02
@export_range(0.0, 0.01) var aim_spread_per_m := 0.0003
## ...plus this much per m/s the target crosses its view.
@export_range(0.0, 0.05) var aim_spread_per_speed := 0.006
## Share of the target's motion over the flight it allows for (a crew
## leads a moving dragon by less than it should).
@export_range(0.0, 1.0) var lead_share := 0.8
## Damage taken × (1 − armour) from bites and claws; abilities (fire,
## stones) do full damage.
@export_range(0.0, 0.9) var armour := 0.5
## Where the stone leaves: this high (m at scale 1) over its feet.
@export var release_height := 3.0
## XP for breaking it (LevelRules.creature_kill_xp; its mass would give far
## too much).
@export var kill_xp := 60.0

@export_group("Look")
@export var color_wood := Color(0.45, 0.31, 0.18)
@export var color_iron := Color(0.3, 0.3, 0.32)
@export var color_rope := Color(0.72, 0.62, 0.42)

var _missile: AbilityDef


func _init() -> void:
	behaviour = FaunaDef.SIEGE
	body = FaunaDef.CATAPULT
	meat = 0.0
	meat_food = &""
	walk_speed = 0.0
	run_speed = 0.0


static func by_id(p_id: StringName) -> SiegeDef:
	return ContentRegistry.get_def("siege", p_id) as SiegeDef


## The ability it throws (null = unknown).
func missile_def() -> AbilityDef:
	if _missile == null or _missile.id != missile:
		_missile = AbilityDef.load_by_id(missile)
	return _missile


## Damage it takes from a hit of `amount` (`breath`: an ability's hit).
func damage_taken(amount: float, breath: bool = false) -> float:
	return amount if breath else amount * (1.0 - armour)


## What is wrong with the numbers (empty when all is well).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "siege %s" % id
	if behaviour != FaunaDef.SIEGE or body != FaunaDef.CATAPULT:
		out.append("%s: behaviour must be siege and body catapult" % what)
	if role == &"":
		out.append("%s: no role" % what)
	if not habitats.is_empty():
		out.append("%s: siege engines have no habitats (garrisons make them)" % what)
	if min_range < 0.0 or max_range <= min_range:
		out.append("%s: max_range must be over min_range" % what)
	if crew_reach <= 0.0 or max_health <= 0.0 or turn_rate <= 0.0:
		out.append("%s: crew_reach, max_health and turn_rate must be over 0" % what)
	if meat > 0.0:
		out.append("%s: a siege engine has no meat" % what)
	return out
