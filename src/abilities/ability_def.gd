class_name AbilityDef
extends Resource
## One dragon ability as data (`content/abilities/*.tres`), named by
## `DragonDef.ability`. It spends the ability bar (the `energy` vital).
## See docs/design/abilities.md.

const KINDS: Array[StringName] = [&"breath", &"projectile"]
const EFFECTS: Array[StringName] = [&"none", &"burn", &"push", &"slow"]
const PLANT_EFFECTS: Array[StringName] = [&"none", &"burn", &"water", &"knock"]
const CORPSE_EFFECTS: Array[StringName] = [&"none", &"cook", &"freeze"]
## Who uses it: a dragon (its species' ability), a human (an archer's
## `HumanDef.missile`) or a siege engine (a catapult). See docs/design/siege.md.
const SHOOTERS: Array[StringName] = [&"dragon", &"human", &"siege"]
## How a projectile is drawn.
const SHAPES: Array[StringName] = [&"rock", &"arrow"]
## Element icons the HUD can draw (HudIcons; `icon`, empty = a plain orb).
const ICONS: Array[StringName] = [&"flame", &"snowflake", &"drop", &"rock", &"bolt", &"crystal", &"steam", &"magma", &"hail", &"mud"]

@export var id: StringName
@export var display_name := ""
## `breath`: held, a cone in front of the mouth while energy lasts.
## `projectile`: one shot per press, flies on a ballistic arc.
@export var kind := &"breath"
## One of SHOOTERS. Humans and siege engines have no bar: their costs mean
## nothing, `cooldown` is the time between one shooter's shots.
@export var shooter := &"dragon"

@export_group("Cost")
## Breath: energy per second while held.
@export var energy_per_second := 12.0
## Projectile: energy per shot, and seconds between shots.
@export var energy_per_use := 15.0
@export var cooldown := 0.8

@export_group("Reach")
## Breath: reach from the mouth (m) and half-angle of the cone (rad).
@export var reach := 14.0
@export var cone_angle := 0.31
## Projectile: launch speed (m/s), gravity (m/s²), longest flight (s).
@export var speed := 35.0
@export var gravity := 12.0
@export var max_flight := 6.0

@export_group("Hit")
## Breath: damage per second to what is in the cone.
@export var damage_per_second := 0.0
## Projectile: damage on a hit, within `splash_radius` (m) of where it lands.
@export var damage := 0.0
@export var splash_radius := 0.0
## Share of its damage that castle stone takes (0: none). Breath: of its
## damage per second; projectile: of its damage, to every segment in the
## splash. See docs/design/castles.md, "Phase 20 addendum".
@export var stone_ratio := 0.0
## Share of its damage that farm timber (buildings, fences, the well) takes,
## as `stone_ratio`. A dragon's or siege engine's ability that does damage
## must hurt both stone and wood (the registry checks it). See
## docs/design/farms.md, "Phase 27".
@export var wood_ratio := 0.0
## What it does besides damage: one of EFFECTS. Strength: burn = damage per
## second, push = speed (m/s) away from the mouth, slow = speed factor.
@export var effect := &"none"
@export var effect_strength := 0.0
@export var effect_seconds := 0.0
## What it does to plants (PLANT_EFFECTS: burn strips edible ones in a
## breath; water regrows stripped ones and waters the farm plot it meets;
## knock fells the plants a shot lands on) and corpses (CORPSE_EFFECTS).
@export var plant_effect := &"none"
@export var corpse_effect := &"none"
## `freeze`: seconds a frozen corpse does not rot (from the last hit).
@export var corpse_seconds := 600.0
## Projectile: radius (m) of the crater it knocks where it lands (0 = none).
@export var crater_radius := 0.0
## Multiplier on dig radius and rate while the ability key is held during
## digging (1 = no boost; costs `energy_per_second`).
@export var dig_boost := 1.0

## Ground patch (`content/patches/`, PatchDef) it leaves where it meets
## land, and where it meets water (empty: none). See docs/design/kin.md,
## "Part b".
@export var patch := &""
@export var water_patch := &""
## Its slow is frost: a body it slows is shown frozen (StatusEffects.slow_cold).
@export var chills := false
## Projectile: where it comes down on land the ground catches fire and the
## nearest flammable plant (a tree first) within this (m) is struck alight
## (0 = none; lightning).
@export var strikes := 0.0

@export_group("Look")
@export var color := Color(1.0, 0.55, 0.15)
## The element icon on the HUD's ability circle: one of HudIcons.ELEMENTS
## (ICONS; empty: a plain orb). See docs/design/rpg_hud.md.
@export var icon := &""
## Size (m) of one breath puff at the mouth (it grows on the way), or of the
## projectile.
@export var particle_size := 0.5
## Projectile: one of SHAPES. A rock is a sphere `particle_size` across; an
## arrow is a shaft `particle_size` × 10 long pointing along its flight.
@export var shape := &"rock"


@export_group("Sound")
## Breath: the roar repeated while it is held. Projectile: the launch.
@export var sound: StringName = &""
## Projectile: where it comes down.
@export var hit_sound: StringName = &""


## Whether it does damage (a breath per second, a shot on a hit).
func does_damage() -> bool:
	return (damage_per_second if is_breath() else damage) > 0.0


func is_breath() -> bool:
	return kind == &"breath"


## The ability with this id, or null.
static func load_by_id(wanted: StringName) -> AbilityDef:
	return ContentRegistry.get_def("abilities", wanted) as AbilityDef
