class_name WeaponDef
extends Resource
## A weapon a human player carries, as data (`content/weapons/<id>.tres`):
## a melee weapon (damage, reach, arc, swing time) that may block, or a
## ranged one that shoots a missile (an AbilityDef of `shooter` human) after
## a draw (bow) or with a reload (crossbow). WeaponHand and WeaponRules
## use it. See docs/design/human_player.md ("Part C").

@export var id: StringName
@export var display_name := ""
## The mesh in the hand (HumanDef.WEAPONS).
@export var held: StringName = &"sword"
## A round shield on the left arm while it is held.
@export var shield := false

@export_group("Attack")
## A melee hit; for a missile, its damage at a full draw.
@export var damage := 10.0
## Melee: from the chest to the target's body (m).
@export var reach := 1.6
## Melee: degrees each side of the facing.
@export_range(0.0, 180.0) var arc := 55.0
## Seconds from one attack to the next.
@export var swing_time := 0.8
## Stamina one attack (or shot) costs.
@export var stamina := 8.0

@export_group("Block")
## A hit from within `block_arc` degrees of the facing is
## × (1 − block_share) while blocking (0 = cannot block).
@export_range(0.0, 0.95) var block_share := 0.0
@export_range(0.0, 180.0) var block_arc := 60.0
## Stamina each blocked hit costs (none left: not blocked).
@export var block_stamina := 4.0

@export_group("Missile")
## An ability of shooter `human` (empty = melee).
@export var missile: StringName = &""
## Launch speed at a full draw (m/s).
@export var missile_speed := 45.0
## Bow: seconds to a full draw while the attack key is held. Crossbow
## (`reload`): seconds to load again after a shot.
@export var draw_time := 1.0
## Bow: under this share of a full draw, letting go shoots nothing.
@export_range(0.0, 1.0) var min_draw := 0.3
## Crossbow: a press shoots at once (when loaded), then it reloads.
@export var reload := false


func is_ranged() -> bool:
	return missile != &""


func can_block() -> bool:
	return block_share > 0.0 and not is_ranged()


func missile_def() -> AbilityDef:
	return ContentRegistry.get_def("abilities", missile) as AbilityDef if missile != &"" else null


## What is wrong with its numbers (empty when all is well; the missile is
## checked by the ContentRegistry).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "weapon %s" % id
	if not HumanDef.WEAPONS.has(held) or held == &"lance":
		out.append("%s: held must be a hand weapon of HumanDef.WEAPONS (not a lance)" % what)
	if damage <= 0.0 or swing_time < 0.2 or stamina < 0.0:
		out.append("%s: damage over 0, swing_time at least 0.2 s, stamina not negative" % what)
	if is_ranged():
		if missile_speed <= 0.0 or draw_time <= 0.0:
			out.append("%s: a missile needs missile_speed and draw_time over 0" % what)
		if block_share > 0.0:
			out.append("%s: a ranged weapon cannot block" % what)
	elif reach <= 0.0 or arc <= 0.0:
		out.append("%s: a melee weapon needs reach and arc over 0" % what)
	if reload and not is_ranged():
		out.append("%s: reload is for a ranged weapon" % what)
	return out


static func by_id(p_id: StringName) -> WeaponDef:
	return ContentRegistry.get_def("weapons", p_id) as WeaponDef
