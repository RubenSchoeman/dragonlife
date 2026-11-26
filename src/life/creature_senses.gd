class_name CreatureSenses
extends RefCounted
## What one animal notices this think: the nearest dragon, its group and
## (predators) the nearest prey. Filled by FaunaSim, read by CreatureBrain.

## Nearest living dragon (INF distance = none).
var dragon_pos := Vector3.INF
var dragon_dist := INF
## Its body length (m), to judge whether it is prey or a threat.
var dragon_length := 0.0
## Its net id.
var dragon_id := 0
## Humans: the middle of its body (INF = not known) and its velocity
## (archers lead their shots).
var dragon_centre := Vector3.INF
var dragon_velocity := Vector3.ZERO
## Raiders: the dragon above is one of their raid's targets (an egg or
## young of the nest, its mate, one of its players).
var raid_target := false
## Humans: how high (m) the dragon is over the ground under it.
var dragon_above := 0.0
## For a human whose goal (its target, or its raid's nest) is up an ancient
## tree: where to start climbing it (INF: not up a tree).
var climb_from := Vector3.INF
## Cats that climb (CatClimb): a tree near to rest in (looked for only when
## it is choosing what to do next), the ancient tree its foe is up (it is
## below), the ancient tree it stands up in with no reason to stay (the way
## down), and whether its foe is up the tree it rests in.
var rest_tree := {}
var foe_tree := {}
var down_tree := {}
var foe_up_here := false
## Siege engines: crewmen at their posts beside it.
var crew_near := 0
## Crewmen: where the engine they crew stands (INF = gone) and its heading.
var post_pos := Vector3.INF
var post_yaw := 0.0
## Humans and stable horses: the castle it belongs to (null = none).
var castle: CastleSite
## Farm animals and farmers: the farm it belongs to (null = none).
var farm: FarmSite
## Farmers: the farm's fields and farmers, its pens' counts and produce,
## its ways, and the in-game hour (ProduceRules.hours_of).
var farm_work: FarmWork
var farm_herds: FarmHerds
var farm_paths: FarmPaths
## Farmers: the drawn line of the road from the farm to its castle (the
## farm's end first; empty: no road with a way).
var farm_road := PackedVector3Array()
var hours := 0.0
## Humans: share of its group that lies dead (0..1).
var group_lost := 0.0
## Nearest animal that hunts this one (INF distance = none in range).
var predator_pos := Vector3.INF
var predator_dist := INF
## Average position of the other members of its group (INF = alone).
var group_centre := Vector3.INF
## Herds: a danger another member of its group sees and runs from (INF = none).
var herd_alarm := Vector3.INF
## Predators: nearest creature it hunts (null = none in range).
var prey: Creature
var prey_dist := INF
## Dragon allies: the nearest creature or human player that hurt a dragon
## lately (FaunaSim.dragon_foes; target id as Creature.target: a creature's
## id, or -net id of a human player; 0 = none in range).
var foe_pos := Vector3.INF
var foe_dist := INF
var foe_target := 0
## Predators: a corpse to eat (position INF = none).
var corpse_pos := Vector3.INF


## Where the nearest danger is (a dragon or a predator), and how far.
func threat() -> Array:
	if predator_dist < dragon_dist:
		return [predator_pos, predator_dist]
	return [dragon_pos, dragon_dist]
