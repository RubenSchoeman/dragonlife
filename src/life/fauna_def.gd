class_name FaunaDef
extends Resource
## One kind of animal as data (`content/fauna/*.tres`): body, movement,
## senses, behaviour and where it lives. See docs/design/fauna.md and
## docs/ADDING_CONTENT.md.

## Behaviours (`behaviour`).
const GRAZER := &"grazer"
const PREY := &"prey"
const PREDATOR := &"predator"
const FISH := &"fish"
## Humans (HumanDef, content/humans; HumanBrain decides).
const HUMAN := &"human"
## Siege engines (SiegeDef, content/siege; SiegeBrain decides; never moves).
const SIEGE := &"siege"
const BEHAVIOURS: Array[StringName] = [GRAZER, PREY, PREDATOR, FISH, HUMAN, SIEGE]
## Body plans (`body`).
const QUADRUPED := &"quadruped"
const FISH_BODY := &"fish"
## Humans (two legs, two arms, a weapon).
const BIPED := &"biped"
## A catapult: frame, wheels and a throwing arm.
const CATAPULT := &"catapult"
## A farm bird (a chicken): two legs and two wings that flap as it runs.
const BIRD := &"bird"
## How produce is had (`produce_by`).
const BY_FARMER := &"farmer"
const BY_SELF := &"self"
## Content kinds that hold creatures (FaunaDef or a subclass).
const KINDS: Array[String] = ["fauna", "humans", "siege"]

@export var id: StringName
@export var display_name := ""
## grazer, prey, predator or fish.
@export var behaviour: StringName = GRAZER

@export_group("Body")
## quadruped, fish, biped or bird (mesh builder in CreatureMeshBuilder).
@export var body: StringName = QUADRUPED
## Adult size in metres at scale 1: nose to rump, back height (top of body).
@export var length := 1.6
@export var height := 1.2
@export var leg_length := 0.7
@export var head_size := 0.35
## Each animal gets a random scale in this range.
@export var scale_min := 0.9
@export var scale_max := 1.1
@export var color_body := Color(0.55, 0.4, 0.25)
@export var color_belly := Color(0.8, 0.7, 0.55)
## Horns, antlers, fins, tail tip.
@export var color_detail := Color(0.3, 0.22, 0.15)
## Small decoration: antlers (deer), horns (goat), tusks (boar), ears
## (rabbit), mane (horse: mane, forelock, ears and a long hanging tail),
## udder (cow: patches, udder, ears, short horns), snout (pig: snout, flop
## ears, curly tail), wool (sheep: fleece, dark face and legs), comb (a
## bird's comb and wattle, drawn by the bird body), none.
@export var feature: StringName = &""
## How much higher (m at scale 1) the head is carried than the top of the
## back (a horse's long neck); 0 = level with it.
@export var neck_rise := 0.0

@export_group("Movement")
@export var walk_speed := 1.5
@export var run_speed := 10.0
## rad/s.
@export var turn_rate := 3.0
## Fish: stays at least this far under the surface (m).
@export var swim_depth_min := 1.0

@export_group("Senses")
## Flees a dragon this close (m).
@export var flee_distance := 40.0
## Stops fleeing when the dragon is this far.
@export var calm_distance := 70.0
## Can run away this long (s), then must walk for `rest_seconds`.
@export var flee_seconds := 10.0
@export var rest_seconds := 6.0

@export_group("Life")
@export var max_health := 40.0
## Weight in kg at scale 1 (what a dragon can carry is in DragonDef).
@export var mass := 60.0
## Food in its corpse at scale 1.
@export var meat := 50.0
@export var meat_food: StringName = &"meat"
## World seconds a corpse lies before it rots away.
@export var rot_seconds := 600.0

@export_group("Group")
@export var group_min := 1
@export var group_max := 1
## Group members spawn and keep within about this distance (m) of each other.
@export var group_radius := 12.0
## Wanders within this distance (m) of where it was spawned.
@export var home_radius := 60.0
## A herd: when one member flees a danger it sees, the whole group flees
## from the same point (CreatureSenses.herd_alarm).
@export var herd := false
## A human player may ride a tame one (RideRules; at most RideRules.MAX_KINDS
## rideable kinds).
@export var rideable := false

@export_group("Hunting")
## Fauna ids this animal hunts (predators).
@export var prey: Array[StringName] = []
@export var bite_damage := 8.0
@export var attack_range := 1.6
@export var attack_interval := 1.0
## Attacks dragons shorter (body_length, m) than this; bigger ones it flees.
@export var attack_dragon_below := 0.0
## A friend of dragons (the big cats): never hunts or flees a dragon, and
## goes for whatever hurt a dragon lately (an animal, a human, a human
## player) within `defend_range` m (FaunaSim.dragon_foes).
@export var dragon_ally := false
@export var defend_range := 60.0

@export_group("Climbing")
## Climbs trees (the big cats; CatClimb): rests up plain and ancient trees
## now and then, and goes up an ancient tree after a foe up there.
@export var climbs_trees := false
## How fast it climbs (m/s, at scale 1).
@export var climb_speed := 2.5

@export_group("Produce")
## Farm animals: the good one gives (a good id: milk, eggs, wool; goods
## become content in Phase 27; empty = none), in-game hours for one unit from
## one head, how it is had (`farmer`: milked or sheared, it waits on the
## animal; `self`: laid in the pen, an egg), and how many units a head holds
## (or a coop keeps per hen) before no more come. ProduceRules works the
## stock out from the clock. See docs/design/farms.md, "Phase 25".
@export var produce: StringName = &""
@export var produce_hours := 0.0
@export var produce_by: StringName = BY_FARMER
@export var produce_max := 1.0

@export_group("Sound")
## Its cry when hurt and as it dies (a sound id; empty = silent).
@export var cry_sound: StringName = &""

@export_group("Where")
## Biome id -> animals per square kilometre. Farm animals have none: they
## live only in farm pens (FarmDef.pens; the registry checks some farm
## keeps them).
@export var habitats: Dictionary = {}


## The creature kind with this id (an animal or a human), or null.
static func find(p_id: StringName) -> FaunaDef:
	for kind in KINDS:
		var def := ContentRegistry.get_def(kind, p_id) as FaunaDef
		if def != null:
			return def
	return null


## A siege engine (wood: no blood, no prey to anyone, not a hunt's mark).
func is_siege() -> bool:
	return behaviour == SIEGE


## Weight (kg) of an animal of this scale.
func mass_for(scale: float) -> float:
	return mass * scale * scale * scale


## Food in the corpse of an animal of this scale.
func meat_for(scale: float) -> float:
	return meat * scale * scale * scale


func health_for(scale: float) -> float:
	return max_health * scale * scale
