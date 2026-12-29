class_name DragonDef
extends BodyDef
## One dragon type as data (`content/dragons/*.tres`): proportions, colours
## and movement numbers. Lengths in metres, speeds in m/s, angles in radians.
## The vital numbers (health, food, stamina...) are BodyDef's. See
## docs/design/dragon.md.

@export_group("Colours")
@export var color_body := Color(0.62, 0.16, 0.12)
@export var color_belly := Color(0.85, 0.62, 0.33)
@export var color_wing := Color(0.78, 0.36, 0.18)
@export var color_horn := Color(0.9, 0.86, 0.74)
@export var color_eye := Color(1.0, 0.85, 0.2)
## The colour its eyes glow in the dark (docs/design/night_vision.md,
## "Glowing eyes").
@export var glow_color := Color(1.0, 0.62, 0.32)

@export_group("Look")
## Length of the two head horns (m).
@export var horn_length := 0.78
## 0 = horns swept straight back, 1 = pointing up.
@export_range(0.0, 1.0) var horn_rise := 0.0
## Tallest spike of the back ridge (m); 0 = no ridge.
@export var ridge_height := 0.42
## Shape at the end of the tail: one of TAIL_TIPS.
@export var tail_tip := &"spade"
## Fins on the sides of the head.
@export var head_fins := false

@export_group("Habitat")
## Biome ids where this species feels at home (eggs, wild dragons and nests
## in later phases).
@export var home_biomes: Array[StringName] = []

@export_group("Care")
## Food id the mother of this species brings her young (her prey's meat).
@export var mother_food := &"meat"
## Food ids its young (NPC hatchlings and juveniles of a player's nest) eat;
## anything else lying in the nest they leave. The mate brings
## `mother_food`, so it belongs here too. See docs/design/nesting.md,
## "Eggs, incubation and young".
@export var young_foods: Array[StringName] = []
## In-game hours a fully warm egg of this species keeps warm alone in a
## nest worth 1 (BroodRules.cool_step; a poorer nest less, a fuller one
## more). Ice eggs keep longest.
@export var egg_keep_hours := 1.0
## A breath of its own species warms its eggs instead of hurting them
## (fire eggs like heat).
@export var egg_breath_warms := false

@export_group("Ability")
## Id of its ability (`content/abilities/`), used with the ability key; it
## spends the ability bar (`energy`). Empty = none.
@export var ability := &""
## Its element (Phase 31): what it passes on to its young. Two parents of
## different elements have a hybrid young (`content/hybrids/`, HybridDef).
## Empty = its id. See docs/design/kin.md.
@export var element := &""
## Foods that refill the ability bar: food id -> energy per whole portion
## eaten (on top of the food and water it gives). Other species get only
## the food. See docs/design/abilities.md "Recharge".
@export var energy_foods: Dictionary = {}
## Ability energy per whole portion of a dead dragon of this same species
## (on top of its food). See docs/design/abilities.md "Recharge".
@export var same_type_energy := 60.0

@export_group("Corpse")
## Food (points) a dead adult of this species gives; eaten as `dragon_meat`.
@export var corpse_meat := 360.0
## Weight (kg) of a dead adult (too heavy for one dragon to carry).
@export var corpse_mass := 900.0
## Seconds of world time before a dead dragon rots away.
@export var corpse_rot_seconds := 900.0
## Parts a dead one holds for other dragons to tear off: part id
## (`content/parts/`) -> how many. See docs/design/npc_dragons.md
## "Dragon parts".
@export var parts: Dictionary = {&"horn": 2, &"claw": 4, &"scale": 6}

@export_group("Proportions (adult)")
## Hips to chest.
@export var body_length := 2.4
## Half the width of the torso.
@export var body_radius := 0.62
@export var neck_length := 2.3
@export var head_length := 1.05
@export var tail_length := 4.4
## Height of the hips above the ground when standing.
@export var leg_length := 1.5
## Length of one wing from shoulder to tip.
@export var wing_length := 6.4
## The model's own small offsets (toes, jaw, joints) are made for an adult:
## a young dragon's grown copy sets this to its stage's size so they shrink
## with the rest (GrowthRules.grown_def). Leave at 1 in content.
@export var model_scale := 1.0

@export_group("Ground")
@export var walk_speed := 5.0
@export var run_speed := 11.0
## Crawling over a steep surface (m/s); sprint × DragonClimb.SPRINT.
## See docs/design/climbing.md.
@export var climb_speed := 3.5
@export var ground_accel := 25.0
@export var ground_turn_rate := 4.0
@export var gravity := 22.0
## Seconds without ground under the feet before the wings open.
@export var fall_grace := 0.3

@export_group("Air")
## Upward speed of the take-off jump.
@export var takeoff_speed := 6.0
## Fastest climb with wing beats (m/s); the `climb` upgrades raise it.
@export var flap_climb := 7.0
@export var flap_speed := 16.0
@export var flap_sprint_speed := 24.0
## The player flapping forward where it looks (W + flap): faster than a
## glide; sprinting adds as much as flap_sprint_speed adds to flap_speed.
@export var flap_cruise_speed := 24.0
@export var glide_speed := 18.0
@export var glide_sink := 2.2
## Fastest a glider goes (m/s along its path), reached in a stoop with the
## wings tucked or diving straight down.
@export var stoop_speed := 75.0
## Glide drag times this while climbing at twice the glide speed or more (a
## zoom climb out of a dive; between one and two glide speeds it eases in):
## lower keeps more speed up the climb. The Sleek Wings upgrade lowers it.
@export var zoom_drag := 0.3
@export var dive_speed := 38.0
@export var dive_sink := 18.0
@export var brake_speed := 8.0
@export var brake_sink := 5.0
## Extra sink when gliding far too slowly (just after leaving a cliff).
@export var stall_sink := 6.0
## How fast forward speed changes in the air, m/s².
@export var air_accel := 8.0
## How fast vertical speed changes in the air, m/s².
@export var air_vertical_accel := 14.0
@export var air_turn_rate := 1.4
## Drift in a turn (s): how long the flight path takes to swing most of the
## way round to the new heading, so the body slides wide of the turn. 0 = no
## drift. Full at glide speed and above, less when slower (hovering stays
## exact). DragonMotion.drift_scale multiplies it (console `drift`).
@export var air_drift := 0.45
## Speed above glide speed fades at this rate (m/s²)...
@export var swoop_drag := 2.5
## ...and each m/s of it gives this much lift (m/s upward).
@export var swoop_lift := 0.3

@export_group("Water")
@export var swim_speed := 4.0
@export var swim_sprint_speed := 6.5
@export var swim_vertical_speed := 3.0
@export var swim_accel := 6.0
@export var swim_turn_rate := 2.2
## How far below the surface the feet (origin) float.
@export var float_depth := 1.5


@export_group("Digging")
## Radius of one bite (m).
@export var dig_radius := 1.8
## Bites per second while digging (times the world's dig power ratio).
@export var dig_rate := 2.0
## How far from the chest a bite can reach (m).
@export var dig_reach := 5.0


@export_group("Vitals (dragon)")
## Stamina per bite of digging.
@export var dig_stamina := 2.0
## Stamina one courtship display costs (the `display` key).
@export var display_stamina := 12.0
## The hunt sense (H): seconds it lasts, how far it reaches (m), and seconds
## of rest after it before it can be used again. Not scaled by the stage;
## the Keen senses upgrade lengthens and widens it. docs/design/hunting.md.
@export var hunt_seconds := 6.0
@export var hunt_range := 70.0
@export var hunt_cooldown := 20.0
## Farthest R picks a target (m; a target is kept to TargetRules.keep_range
## of it). Keen senses widens it with the hunt sense (owner request
## 2026-12-29).
@export var target_range := 80.0
## Night vision (G): seconds a full charge lasts, seconds a used-up charge
## takes to fill again, and how far it lets the dragon see (m). Not scaled
## by the stage; the Night eyes upgrade lengthens the time.
## docs/design/night_vision.md.
@export var night_seconds := 30.0
@export var night_cooldown := 60.0
@export var night_range := 60.0


@export_group("Combat")
## Bite (Mouse 1): damage, reach from the mouth (m), stamina, seconds
## between bites.
@export var bite_damage := 25.0
@export var bite_reach := 2.5
@export var bite_stamina := 4.0
@export var bite_cooldown := 0.4
## Damage per second to an animal held in the jaws.
@export var grip_damage := 15.0
## Heaviest thing (kg) it can pick up; a full load halves flapping power.
@export var carry_capacity := 120.0
## Claw strike (Mouse 2): damage, reach from the chest (m), half-width of
## the arc (rad), stamina, seconds between strikes.
@export var claw_damage := 18.0
@export var claw_reach := 3.5
@export var claw_arc := 1.05
@export var claw_stamina := 6.0
@export var claw_cooldown := 0.6
## Tail sweep (Z): damage, reach from the hips (m), half-width of the arc
## round straight backward (rad; 2.0 leaves only the cone in front),
## stamina, seconds between sweeps, knock speed (m/s) on something its size.
## See docs/design/tail_sweep.md.
@export var tail_damage := 14.0
@export var tail_reach := 4.5
@export var tail_arc := 2.0
@export var tail_stamina := 8.0
@export var tail_cooldown := 1.2
@export var tail_knock := 8.0
## Wing gust (V): reach from the chest (m), half-width of the cone (rad),
## push (m/s) on something its size at the chest, seconds a small target is
## knocked down, stamina, seconds between gusts. No damage.
## See docs/design/wing_gust.md.
@export var gust_reach := 9.0
@export var gust_arc := 0.55
@export var gust_knock := 12.0
@export var gust_down := 2.0
@export var gust_stamina := 15.0
@export var gust_cooldown := 5.0
## Clings to a tree trunk within this distance (m) of the chest.
@export var cling_reach := 3.0
## Share of wildfire damage (standing in burning ground or trees) it shrugs
## off, 0–1. Breath in the face is not softened. See docs/design/abilities.md,
## "Wildfire".
@export_range(0.0, 1.0) var fire_resist := 0.0


@export_group("Temper")
## As an NPC it flees a fight when its health is below this share (0..1),
## and it warns a dragon of about its size this many seconds before it
## attacks (AggressionRules; docs/design/npc_dragons.md).
@export var flee_health := 0.3
@export var warn_seconds := 10.0


const TAIL_TIPS: Array[StringName] = [&"none", &"spade", &"fin", &"club", &"spikes"]


## A landing may carry a glide's forward speed without hurting.
func safe_forward_speed() -> float:
	return glide_speed


## Ability energy one whole portion of `food_id` gives this species (0 = none).
func energy_per_portion(food_id: StringName) -> float:
	return float(energy_foods.get(food_id, 0.0))


## Ability energy one whole portion of `item` gives this species: a dead
## dragon of its own species gives `same_type_energy`, other food its
## `energy_foods` entry (0 = none).
func energy_for_item(item: FoodItem) -> float:
	if item.dragon_type != &"":
		return same_type_energy if item.dragon_type == id else 0.0
	return energy_per_portion(item.def.id)


## True when `content/dragons/<id>.tres` exists.
static func exists(wanted: StringName) -> bool:
	return ContentRegistry.has("dragons", wanted)


## Its element (`element`, or its id when none is set).
func element_id() -> StringName:
	return element if element != &"" else id


## The def with this id from `content/dragons/`, or a default one.
static func load_by_id(wanted: StringName) -> DragonDef:
	var def := ContentRegistry.get_def("dragons", wanted) as DragonDef
	if def != null:
		return def
	var fallback := DragonDef.new()
	fallback.id = wanted
	return fallback
