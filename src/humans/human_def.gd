class_name HumanDef
extends FaunaDef
## One kind of human soldier as data (`content/humans/<id>.tres`). A human
## is a Creature like an animal (FaunaSim, FaunaService, CreatureView); this
## adds its role, weapon, armour, senses and look. The melee weapon is the
## hunting group: `bite_damage` (damage per swing), `attack_range` (reach)
## and `attack_interval` (one swing). See docs/design/humans.md.

## Weapons (`weapon`): what is in its right hand.
## A `lance` is for riders only (`mounted`).
## A `crossbow` is for human players (WeaponDef) only so far.
## A `pitchfork` is a farmer's (held and thrust as a spear).
const WEAPONS: Array[StringName] = [&"sword", &"spear", &"axe", &"bow", &"lance", &"crossbow", &"pitchfork"]
## Helmets (`helmet`).
## `great`: a flat-topped great helm over the whole head (knights).
## `straw`: a farmer's wide straw hat.
const HELMETS: Array[StringName] = [&"kettle", &"cap", &"hood", &"great", &"straw", &"none"]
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
## XP for a kill × this, on top of the levelling's `xp_human_factor`
## (a knight is worth more than its mass says).
@export_range(0.0, 10.0) var xp_factor := 1.0
## Regrowth order (Phase 20): a castle regrows its lower ranks first, the
## highest (knights) last. CastleGarrison.roles() spawns in this order too.
@export var regrow_rank := 0
## Walking or running on a road (RoadFollow) it goes this many times its
## speed off the road.
@export_range(1.0, 2.0) var road_speed := 1.2
## Food value it eats a day from its castle's store (Phase 29, CastleFood;
## farmers eat at home: 0).
@export var eats := 10.0

@export_group("Charge")
## A mounted human with a `lance` charges (KnightCharge): one strike per
## pass of this much damage at a full gallop (× its speed / the gallop).
@export var charge_damage := 0.0
## No strike slower than this (m/s).
@export var charge_min_speed := 9.0
## It rides off this far (m) from the dragon before it turns to charge.
@export var charge_run_up := 35.0

@export_group("Shield")
## A hit from in front (within `shield_arc` degrees each side of its
## facing) is × (1 − shield_block); breath too. Needs `shield`.
@export_range(0.0, 0.9) var shield_block := 0.0
@export_range(0.0, 180.0) var shield_arc := 60.0

@export_group("On foot")
## A mounted human without its horse fights with this weapon (empty: the
## same weapon and numbers as mounted).
@export var foot_weapon: StringName = &""
@export var foot_damage := 0.0
@export var foot_range := 0.0
@export var foot_interval := 1.0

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


## The weapon in its hand: the main one, or `foot_weapon` on foot.
func held_weapon(on_horse: bool) -> StringName:
	return weapon if on_horse or foot_weapon == &"" else foot_weapon


## Damage of one swing of the weapon in hand.
func strike_damage(on_horse: bool) -> float:
	return bite_damage if on_horse or foot_weapon == &"" else foot_damage


## Reach (m) of the weapon in hand.
func strike_range(on_horse: bool) -> float:
	return attack_range if on_horse or foot_weapon == &"" else foot_range


## Seconds per swing of the weapon in hand.
func strike_interval(on_horse: bool) -> float:
	return attack_interval if on_horse or foot_weapon == &"" else foot_interval


## Whether it charges with a lance while mounted (KnightCharge).
func charges() -> bool:
	return weapon == &"lance" and mounted and charge_damage > 0.0


## What share of a hit gets past its shield: a hit from `to_source` (flat
## or not; from it toward where the hit came from) within `shield_arc` of
## its facing `forward` is × (1 − shield_block). INF / zero: from nowhere.
func shield_factor(forward: Vector3, to_source: Vector3) -> float:
	if not shield or shield_block <= 0.0 or to_source == Vector3.INF:
		return 1.0
	var flat := Vector3(to_source.x, 0.0, to_source.z)
	var fwd := Vector3(forward.x, 0.0, forward.z)
	if flat.length_squared() < 0.0001 or fwd.length_squared() < 0.0001:
		return 1.0
	if rad_to_deg(fwd.angle_to(flat)) > shield_arc:
		return 1.0
	return 1.0 - shield_block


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
	if weapon == &"lance" and foot_weapon == &"":
		out.append("%s: a lance rider needs a foot_weapon" % what)
	if foot_weapon != &"":
		if not WEAPONS.has(foot_weapon) or foot_weapon == &"lance" or foot_weapon == &"bow":
			out.append("%s: foot_weapon must be a hand weapon (not a lance or bow)" % what)
		if foot_damage <= 0.0 or foot_range <= 0.0 or foot_interval <= 0.2:
			out.append("%s: the foot weapon needs damage, reach and an interval over 0.2 s" % what)
	if charge_damage > 0.0 and (charge_min_speed <= 0.0 or charge_run_up <= 0.0):
		out.append("%s: a charge needs charge_min_speed and charge_run_up over 0" % what)
	if shield_block > 0.0 and not shield:
		out.append("%s: shield_block needs a shield" % what)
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
	if eats < 0.0:
		out.append("%s: eats must not be negative" % what)
	if xp_factor < 0.0 or regrow_rank < 0:
		out.append("%s: xp_factor and regrow_rank must not be negative" % what)
	if walk_speed <= 0.0 or run_speed < walk_speed:
		out.append("%s: run_speed must be at least walk_speed" % what)
	return out
