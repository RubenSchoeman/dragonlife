class_name HumanDef
extends FaunaDef
## One kind of human soldier as data (`content/humans/<id>.tres`). A human
## is a Creature like an animal (FaunaSim, FaunaService, CreatureView); this
## adds its role, weapon, armour, senses and look. The melee weapon is the
## hunting group: `bite_damage` (damage per swing), `attack_range` (reach)
## and `attack_interval` (one swing). See docs/design/humans.md.

## Weapons (`weapon`): what is in its right hand.
## A `lance` is for riders only (`mounted`).
const WEAPONS: Array[StringName] = [&"sword", &"spear", &"axe", &"bow", &"lance"]
## Helmets (`helmet`).
## `great`: a flat-topped great helm over the whole head (knights).
const HELMETS: Array[StringName] = [&"kettle", &"cap", &"hood", &"great", &"none"]
## Where a garrison puts it (`post`): the courtyard or the wall walk.
const POST_YARD := &"yard"
const POST_WALL := &"wall"

@export_group("Soldier")
## footman, archer, rider, horse_archer, knight (garrisons count humans by role).
@export var role: StringName = &"footman"
@export var weapon: StringName = &"sword"
## A round shield on the left arm.
@export var shield := false
@export var helmet: StringName = &"kettle"
## Mail over the tunic.
@export var mail := false
## Plate: breastplate, pauldrons, plated forearms and greaves (a look;
## the toughness is `armour` and `breath_resist`).
@export var plate := false
## Damage taken × (1 − armour).
@export_range(0.0, 0.9) var armour := 0.0
## Breath and ability damage × (1 − breath_resist).
@export_range(0.0, 0.9) var breath_resist := 0.0
## Sees an adult dragon this far (m); smaller dragons nearer (HumanBrain).
@export var sight := 90.0
## How much loss it bears before it runs (0 = runs at once, 1 = never).
@export_range(0.0, 1.0) var morale := 0.5
## Its alarm call reaches the humans of its castle this far (m).
@export var alarm_radius := 60.0
## An ability it shoots (Phase 17; empty = melee only). See ArcherAim.
@export var missile: StringName = &""
## It shoots no farther than this (m; also never past 90 % of the
## missile's flat reach).
@export var missile_range := 140.0
## Aim error (rad, σ of a normal draw): this much at any distance...
@export_range(0.0, 0.5) var aim_spread := 0.006
## ...plus this much per metre to the target.
@export_range(0.0, 0.01) var aim_spread_per_m := 0.00025
## ...plus this much per m/s the target crosses its view (a fast dragon
## sweeping past is hard to follow; one flying straight at it is not).
@export_range(0.0, 0.05) var aim_spread_per_speed := 0.002
## Rides a horse (garrisons: Phase 18 task 4).
@export var mounted := false
## The animal it rides (a FaunaDef id; MountRules).
@export var mount_fauna: StringName = &"horse"
## Where its castle's garrison puts it: `yard` (courtyard spots) or `wall`
## (the wall walk; it keeps to its wall piece).
@export var post: StringName = POST_YARD

@export_group("Look")
@export var color_skin := Color(0.85, 0.67, 0.53)
@export var color_hair := Color(0.35, 0.24, 0.14)
## Shafts, bows, shields, boots.
@export var color_wood := Color(0.42, 0.29, 0.17)


var _missile: AbilityDef


func _init() -> void:
	behaviour = FaunaDef.HUMAN
	body = FaunaDef.BIPED


static func by_id(p_id: StringName) -> HumanDef:
	return ContentRegistry.get_def("humans", p_id) as HumanDef


## The ability it shoots (null = none or unknown).
func missile_def() -> AbilityDef:
	if missile == &"":
		return null
	if _missile == null or _missile.id != missile:
		_missile = AbilityDef.load_by_id(missile)
	return _missile


## Damage it takes from a hit of `amount` (`breath`: fire, ice, water, rock).
func damage_taken(amount: float, breath: bool = false) -> float:
	return amount * (1.0 - armour) * (1.0 - (breath_resist if breath else 0.0))


## What is wrong with the numbers (empty when all is well).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "human %s" % id
	if behaviour != FaunaDef.HUMAN or body != FaunaDef.BIPED:
		out.append("%s: behaviour must be human and body biped" % what)
	if role == &"":
		out.append("%s: no role" % what)
	if not WEAPONS.has(weapon):
		out.append("%s: unknown weapon '%s'" % [what, weapon])
	if weapon == &"lance" and not mounted:
		out.append("%s: a lance needs mounted" % what)
	if not HELMETS.has(helmet):
		out.append("%s: unknown helmet '%s'" % [what, helmet])
	if height <= leg_length + 0.4 or leg_length <= 0.2:
		out.append("%s: height must be well over leg_length" % what)
	if not habitats.is_empty():
		out.append("%s: humans have no habitats (garrisons make them)" % what)
	if bite_damage <= 0.0 or attack_range <= 0.0 or attack_interval <= 0.2:
		out.append("%s: the weapon needs damage, reach and an interval over 0.2 s" % what)
	if sight <= 0.0 or alarm_radius < 0.0:
		out.append("%s: sight must be over 0" % what)
	if post != POST_YARD and post != POST_WALL:
		out.append("%s: post must be yard or wall" % what)
	if missile != &"" and missile_range <= 0.0:
		out.append("%s: a missile needs a missile_range over 0" % what)
	if walk_speed <= 0.0 or run_speed < walk_speed:
		out.append("%s: run_speed must be at least walk_speed" % what)
	return out
