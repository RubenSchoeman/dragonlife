class_name Creature
extends RefCounted
## One living animal: the server's record (rules in CreatureBrain and
## CreatureMotion; FaunaSim runs them). Clients see it as CreatureState.
## See docs/design/fauna.md.

## New states go at the end (the numbers are sent to clients).
enum State { IDLE, WANDER, GRAZE, FLEE, CHASE, ATTACK, EAT, SWIM, HELD, PATROL, ALERT, SHOOT, WORK }

const STATE_NAMES: Array[String] = ["idle", "wander", "graze", "flee", "chase", "attack", "eat", "swim", "held", "patrol", "alert", "shoot", "work"]

var id := 0
var def: FaunaDef
var scale := 1.0
var position := Vector3.ZERO
## Heading, radians; 0 faces -Z (as dragons).
var yaw := 0.0
## Current forward speed (m/s).
var speed := 0.0
var health := 1.0
var state: int = State.IDLE
## Where it was spawned; it wanders near here.
var home := Vector3.ZERO
## Animals spawned together share a group id.
var group := 0
## Spawn cell it belongs to (FaunaSpawner), or a far-away value for
## animals made by commands.
var cell := Vector2i(1 << 20, 1 << 20)

## What the brain wants: horizontal direction, speed, and for fish a depth
## (0 = just above the floor .. 1 = the top of its depth range; -INF =
## dive to the floor; NAN = keep its depth).
var want_dir := Vector3.ZERO
var want_speed := 0.0
var want_y := NAN
## Seconds left in the current idle/wander/graze/eat spell.
var timer := 0.0
## Seconds spent fleeing in this spell; once over `flee_seconds` it is tired.
var flee_time := 0.0
## Seconds it must walk (too tired to run).
var tired := 0.0
## Predators: seconds before it hunts again after eating.
var full := 0.0
## Predators: seconds until it can bite again.
var attack_cooldown := 0.0
## Creature id (positive) or dragon net id (negative) it chases; 0 = none.
var target := 0
## The last move ran into water, a cliff or the edge of the home area.
var blocked := false
## Net id of the dragon holding it in its mouth (0 = free).
var held_by := 0
## Falling after it was let out of the jaws in the air (Falls, server):
## state stays HELD (out of play) with `held_by` 0 until it lands.
## Where from, the velocity, how long the fall takes (s; 0 = not falling),
## how far into it it is, where it lands, the height it falls (m) and the
## net id of the dragon that let it go (who a deadly fall counts for).
var fall_from := Vector3.ZERO
var fall_velocity := Vector3.ZERO
var fall_time := 0.0
var fall_t := 0.0
var fall_to := Vector3.ZERO
var fall_height := 0.0
var fall_by := 0
## Prey: current sideways turn (rad) of its zigzag while fleeing.
var zigzag := 0.0
## Seconds until the brain thinks again.
var think_in := 0.0
## Seconds of simulation it owes (far animals step less often).
var pending := 0.0
## Burning, slowed, pushed by a dragon's ability (StatusEffects).
var effects := StatusEffects.new()
## Seconds it keeps running from where an ability hit it
## (`effects.hit_from`), whatever it was doing.
var scared := 0.0
## The danger it sees itself and runs from (INF = none): a herd's members
## run from it too (FaunaDef.herd, CreatureSenses.herd_alarm).
var spooked_by := Vector3.INF
var rng := RandomNumberGenerator.new()

## Humans (HumanBrain) and tame animals (TameBrain): the castle it belongs
## to (site id, empty = none).
var castle := &""
## Farm animals (PenBrain): the farm it belongs to (FarmSite.id, empty =
## none) and its pen there (index in the layout's pens). Server only.
var farm := &""
var pen := -1
## Humans, tame and farm animals: where it is walking to (INF = nowhere yet).
var goal := Vector3.INF
## Humans: a dragon it heard shouted about (net id, 0 = none), where it was
## and for how much longer (s) the alarm holds.
var alarm_id := 0
var alarm_pos := Vector3.INF
var alarm_time := 0.0
## Humans: it shouted the alarm this think (FaunaSim spreads it).
var shouted := false
## Humans: the siege engine it crews (creature id, 0 = none).
var post_of := 0
## Mounted pairs (MountRules): a rider's horse, a ridden horse's rider
## (creature id, 0 = none).
var mount_id := 0
## A horse a human player got off (RideRules): it may be ridden again and
## human players' blows leave it alone.
var tame := false
## A knight's lance charge: where in it (KnightCharge phases; 0 = none).
var charge := 0
## Raiders (and their horses): the raid party (RaidService; 0 = none), the
## nest it raids (BuiltNest id), where that nest is, and whether it is on
## its way home. See docs/design/raids.md, "March and attack".
var raid := 0
var raid_nest := 0
var raid_to := Vector3.INF
var raid_home := false
## Climbing an ancient tree's trunk (a raider going for a nest up there;
## CreatureMotion moves it, ClimbRules.npc_climb).
var climbing := false
## Big cats up a tree (CatClimb; server only): the tree it is in ({} =
## none), +1 climbing up, −1 down, 0 resting there; and the tree it is
## walking to, to rest in.
var tree := {}
var tree_climb := 0
var tree_goal := {}
## Humans walking a road (RoadFollow): the road's drawn line from where it
## set off to where it goes (empty = not on a road), the road's id, the
## segment it is on, whether it runs, and half the road's width (m).
## Server only: not sent or saved.
var road := PackedVector3Array()
var road_id := &""
var road_at := 0
var road_run := false
var road_half := 1.5
## Farmers (FarmerBrain): the job it is on (FieldRules' jobs, `tend`,
## `carry`, `home`, `indoors`; empty = none), the plot or pen it is for,
## the way it walks (world points) and how far along, and what it carries
## ([good, units]; [`water`, 1] from the well). Server only.
var job := &""
var job_index := -1
var way := PackedVector3Array()
var way_at := 0
var carry: Array = []


func _init(p_id: int = 0, p_def: FaunaDef = null, p_scale: float = 1.0, p_position: Vector3 = Vector3.ZERO) -> void:
	id = p_id
	def = p_def if p_def != null else FaunaDef.new()
	scale = p_scale
	position = p_position
	home = p_position
	health = def.health_for(scale)
	rng.seed = hash(p_id) ^ 0x5DEECE66D
	# Brains are staggered so they do not all think on the same tick.
	think_in = rng.randf() * CreatureBrain.THINK_INTERVAL


func is_alive() -> bool:
	return health > 0.0


func is_fish() -> bool:
	return def.behaviour == FaunaDef.FISH


func health_fraction() -> float:
	return clampf(health / maxf(def.health_for(scale), 0.001), 0.0, 1.0)


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## Takes damage; returns true if this killed it.
func hurt(amount: float) -> bool:
	if health <= 0.0:
		return false
	health -= amount
	return health <= 0.0


func state_name() -> String:
	return STATE_NAMES[state]


func describe() -> String:
	var text := "%s #%d %s %.0f/%.0f hp at (%.0f, %.0f, %.0f)" % [def.id, id, state_name(), health, def.health_for(scale), position.x, position.y, position.z]
	if castle != &"":
		text += " of %s" % castle
	if farm != &"":
		text += " in pen %d of %s" % [pen, farm]
	if raid != 0:
		text += " raiding nest %d%s" % [raid_nest, " (going home)" if raid_home else ""]
	if not tree.is_empty():
		text += " up a tree (%s)" % ["resting", "climbing up", "climbing down"][tree_climb if tree_climb >= 0 else 2]
	elif not tree_goal.is_empty():
		text += " going to rest up a tree"
	if mount_id != 0:
		text += (" riding #%d" if def.behaviour == FaunaDef.HUMAN else " ridden by #%d") % mount_id
	var fx := effects.describe()
	return text if fx.is_empty() else "%s; %s" % [text, fx]
