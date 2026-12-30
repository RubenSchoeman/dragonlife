class_name CatClimb
extends RefCounted
## Big cats climb trees (owner request 2026-11-26): a cat with
## `FaunaDef.climbs_trees` rests up a climbable tree now and then (a plain
## tree: up its trunk in the leaves; an ancient tree: on its crown floor),
## comes down when the rest is over or something needs doing, and goes up an
## ancient tree after a foe that is up there. Plain rules (no scene tree);
## FaunaSim finds the trees (CreatureTerrain.rest_tree) and CreatureMotion
## moves a cat in a tree with `step`. See docs/design/fauna.md, "Big cats".
##
## A tree is a Dictionary: {"foot": where on the ground it climbs from and
## back down to, "top": where it rests, "trunk": the trunk's middle at the
## ground, "site": the AncientTreeSite or null for a plain tree; once it is
## climbed, "stay": seconds it rests at the top}.

## A cat looks for a plain tree this far off (m) to rest in...
const REST_REACH := 30.0
## ...and goes to an ancient tree this far off.
const ANCIENT_REACH := 90.0
## Share of its idle choices that are a rest up a tree (when one is near).
const REST_CHANCE := 0.3
## How long a rest up a tree lasts (s).
const REST_MIN := 25.0
const REST_MAX := 70.0
## Seconds it may take to walk to a tree before it gives up.
const GO_SECONDS := 30.0
## It starts climbing within this (m, flat) of the foot.
const AT_FOOT := 1.2
## A plain tree: the cat clings this far from the trunk's middle (× the
## tree's scale), and rests this far up into the crown (m: among the leaves,
## where a branch would be; there are no branch shapes to stand on).
const BARK_GAP := 0.35
const INTO_CROWN := 0.25
## Lowest perch up a plain tree (m).
const LOWEST := 1.5


## A plain tree at `base` (its scale and trunk height): climbed on the side
## facing `from`.
static func plain_tree(base: Vector3, scale: float, trunk_height: float, from: Vector3) -> Dictionary:
	var side := Vector2(from.x - base.x, from.z - base.z)
	side = side.normalized() if side.length() > 0.01 else Vector2(1.0, 0.0)
	var foot := base + Vector3(side.x, 0.0, side.y) * BARK_GAP * scale
	var top := foot + Vector3.UP * maxf(trunk_height * scale + INTO_CROWN, LOWEST)
	return {"foot": foot, "top": top, "trunk": base, "site": null}


## An ancient tree, climbed on the side facing `from` (`ground`: the ground's
## height there): up the trunk to its crown floor.
static func ancient_tree(site: AncientTreeSite, from: Vector3, ground: float) -> Dictionary:
	var local := site.to_local(from)
	var side := Vector2(local.x, local.z)
	side = side.normalized() if side.length() > 0.01 else Vector2(1.0, 0.0)
	return {"foot": ClimbRules.npc_foot(site, from, ground), "top": site.to_world(site.shape.floor_point(side)),
		"trunk": site.foot, "site": site}


static func in_tree(c: Creature) -> bool:
	return not c.tree.is_empty()


## Starts up `tree` (the cat at its foot), facing the trunk.
static func start(c: Creature, tree: Dictionary) -> void:
	c.tree = tree
	c.tree_goal = {}
	c.tree_climb = 1
	c.speed = 0.0
	c.want_speed = 0.0
	c.state = Creature.State.IDLE
	var trunk: Vector3 = tree["trunk"]
	var to := Vector3(trunk.x - c.position.x, 0.0, trunk.z - c.position.z)
	if to.length() > 0.01:
		c.yaw = atan2(-to.x, -to.z)


## Starts down (from wherever it is in the tree).
static func climb_down(c: Creature) -> void:
	if in_tree(c):
		c.tree_climb = -1
		# Head first with its belly to the trunk: it faces away from it.
		var trunk: Vector3 = c.tree["trunk"]
		var out := Vector3(c.position.x - trunk.x, 0.0, c.position.z - trunk.z)
		if out.length() > 0.01:
			c.yaw = atan2(-out.x, -out.z)


## Out of the tree (on the ground, or let go of it: held, or walking about
## an ancient tree's crown floor).
static func leave(c: Creature) -> void:
	c.tree = {}
	c.tree_climb = 0


## Whether it sits at its rest spot (not climbing).
static func resting(c: Creature) -> bool:
	return in_tree(c) and c.tree_climb == 0


## Starts it walking to `tree` to rest in it (CreatureBrain._idle).
static func go_rest(c: Creature, tree: Dictionary) -> void:
	c.tree_goal = tree
	c.timer = GO_SECONDS
	c.state = Creature.State.WANDER
	_head_for(c, tree["foot"], c.def.walk_speed)


## The brain's part for a cat that climbs (CreatureBrain._predator asks it
## first; `hungry`: prey is near and it wants to eat). Returns whether it
## decided what the cat does; false leaves it to the usual predator rules.
##  - Climbing: it keeps on. Resting: down when the rest is over, when a foe
##    shows up below or it is hungry; a foe up its own ancient tree: off the
##    rest spot after it (the crown floor is ground to walk on).
##  - A foe up an ancient tree over it: to the trunk's foot, and up.
##  - Up an ancient tree with nothing to do there: down the trunk.
##  - Walking to a tree to rest: on to its foot and up (given up for a foe,
##    hunger, or after GO_SECONDS).
static func think(c: Creature, s: CreatureSenses, hungry: bool) -> bool:
	if in_tree(c):
		c.want_speed = 0.0
		if c.tree_climb != 0:
			return true
		if s.foe_target != 0 and s.foe_up_here:
			leave(c)
			return false
		if s.foe_target != 0 or hungry or c.timer <= 0.0:
			climb_down(c)
		c.state = Creature.State.IDLE
		return true
	if not s.foe_tree.is_empty():
		c.tree_goal = {}
		return _to_foot(c, s.foe_tree, 3.0, c.def.run_speed)
	if not s.down_tree.is_empty() and s.foe_target == 0:
		c.tree = s.down_tree
		c.tree_goal = {}
		climb_down(c)
		c.state = Creature.State.IDLE
		c.want_speed = 0.0
		return true
	if c.tree_goal.is_empty():
		return false
	if s.foe_target != 0 or hungry or c.timer <= 0.0:
		c.tree_goal = {}
		return false
	return _to_foot(c, c.tree_goal, c.rng.randf_range(REST_MIN, REST_MAX), c.def.walk_speed)


## Heads for `tree`'s foot at up to `speed`; there, starts up it and stays
## `stay` s at the top. Always decides (true).
static func _to_foot(c: Creature, tree: Dictionary, stay: float, speed: float) -> bool:
	var foot: Vector3 = tree["foot"]
	if Vector2(foot.x - c.position.x, foot.z - c.position.z).length() <= AT_FOOT:
		c.position = Vector3(foot.x, c.position.y, foot.z)
		start(c, tree)
		c.tree["stay"] = stay
		c.timer = stay
		return true
	c.state = Creature.State.CHASE if speed > c.def.walk_speed else Creature.State.WANDER
	_head_for(c, foot, speed)
	return true


static func _head_for(c: Creature, to: Vector3, speed: float) -> void:
	var d := Vector3(to.x - c.position.x, 0.0, to.z - c.position.z)
	if d.length() > 0.01:
		c.want_dir = d.normalized()
	# Slows near the foot so as not to run past it between two decisions.
	c.want_speed = minf(speed, maxf(d.length() * 2.0, 0.6))


## One step of a cat in a tree: up at its climb speed to the rest spot, or
## down to the foot (then it is out of the tree); sitting, it stays put.
static func step(c: Creature, dt: float) -> void:
	c.speed = 0.0
	if c.tree_climb == 0:
		return
	var speed := c.def.climb_speed * clampf(c.scale, 0.7, 1.3)
	var site: AncientTreeSite = c.tree["site"]
	var foot: Vector3 = c.tree["foot"]
	var top: Vector3 = c.tree["top"]
	if c.tree_climb > 0:
		if site != null:
			c.position = ClimbRules.npc_climb(site, c.position, dt, speed)
		else:
			c.position = c.position.move_toward(top, speed * dt)
		var there := ClimbRules.npc_at_top(site, c.position) if site != null else c.position.distance_squared_to(top) < 0.0001
		if there:
			# At the top: the rest starts now, however long the climb took.
			c.tree_climb = 0
			c.timer = maxf(c.timer, float(c.tree.get("stay", 0.0)))
		return
	if site != null:
		c.position = ClimbRules.npc_descend(site, c.position, dt, speed, foot.y, foot)
	else:
		c.position = c.position.move_toward(foot, speed * dt)
	if c.position.y <= foot.y + 0.01:
		c.position = foot
		leave(c)
