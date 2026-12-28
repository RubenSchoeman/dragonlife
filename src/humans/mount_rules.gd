class_name MountRules
extends RefCounted
## A rider and its horse: two creatures linked by `Creature.mount_id` (each
## points at the other). The rider's HumanBrain decides; its wishes go to
## the horse (a run becomes a gallop), the horse moves (its own brain
## sleeps), and the rider sits in the saddle. The rider dies → the horse
## goes wild and bolts; the horse dies → the rider drops to the ground and
## fights on foot. Plain rules; FaunaSim calls them.
## See docs/design/horses.md, "Mounted humans".

## The saddle is this share of the horse's back height up.
const SADDLE := 0.97
## A rider strikes this much (m) farther than on foot, down from the saddle.
const REACH := 1.2
## ...and this much (m) farther below it.
const STRIKE_DOWN := 2.0
## Chasing a dragon, the horse gallops no faster (m/s) than this times the
## distance (m) left before the rider can strike, down to CLOSE_MIN of its
## gallop (so it does not overshoot by much).
const CLOSE_IN := 1.5
const CLOSE_MIN := 0.3
## Within its castle's walls a horse goes no faster (m/s): it turns in
## the courtyard and through the gate without running into the stone.
const WALLED_SPEED := 4.0
## A tired rider, or one wanting less than its run, canters: this share of
## the gallop.
const CANTER := 0.5
## Charging, each rider bends its line by one of these (rad, by its id).
const FAN := [0.0, 0.4, -0.4]


## Puts `rider` on `horse` (both alive and free). The horse leaves its herd
## and castle stall: it goes where the rider wants.
static func mount(rider: Creature, horse: Creature) -> void:
	rider.mount_id = horse.id
	horse.mount_id = rider.id
	horse.state = Creature.State.IDLE
	horse.want_speed = 0.0
	horse.target = 0
	horse.spooked_by = Vector3.INF
	horse.yaw = rider.yaw
	seat(rider, horse)


static func is_rider(c: Creature) -> bool:
	return c.mount_id != 0 and c.def.behaviour == FaunaDef.HUMAN


static func is_ridden(c: Creature) -> bool:
	return c.mount_id != 0 and c.def.behaviour != FaunaDef.HUMAN


## Where a rider sits on `horse` (its feet's reference point: the hips are
## drawn there).
static func saddle(horse: Creature) -> Vector3:
	return horse.position + Vector3.UP * horse.def.height * SADDLE * horse.scale


## The rider sits in the saddle, facing and moving as the horse does.
static func seat(rider: Creature, horse: Creature) -> void:
	rider.position = saddle(horse)
	rider.yaw = horse.yaw
	rider.speed = horse.speed
	rider.blocked = horse.blocked


## The rider's wishes become the horse's: a walk stays a walk (in step),
## anything faster a canter, its run a gallop; chasing a dragon `dist` m off (flat; INF =
## not chasing) it slows as it closes in; `walled` (inside its castle) it
## trots at most.
static func command(rider: Creature, horse: Creature, dist: float = INF, walled: bool = false) -> void:
	horse.want_dir = rider.want_dir
	if dist < INF and dist > 0.0:
		# Riders fan out to come at it from different sides, not all on one spot.
		horse.want_dir = rider.want_dir.rotated(Vector3.UP, fan(rider))
	horse.want_speed = horse_speed(rider, horse, dist)
	if walled:
		horse.want_speed = minf(horse.want_speed, WALLED_SPEED)
	horse.target = rider.target
	match rider.state:
		Creature.State.FLEE:
			horse.state = Creature.State.FLEE
		Creature.State.CHASE:
			horse.state = Creature.State.CHASE
		_:
			horse.state = Creature.State.WANDER if horse.want_speed > 0.0 else Creature.State.IDLE


## How much (rad) a rider bends its charge (FAN).
static func fan(rider: Creature) -> float:
	return FAN[rider.id % FAN.size()]


static func horse_speed(rider: Creature, horse: Creature, dist: float = INF) -> float:
	var want := rider.want_speed
	if want <= 0.0:
		return 0.0
	var walk := maxf(rider.def.walk_speed, 0.1)
	if want <= walk * 1.01:
		return horse.def.walk_speed * want / walk
	var gallop := horse.def.run_speed
	if rider.tired > 0.0 or want < rider.def.run_speed * 0.99:
		gallop *= CANTER  # tired, or not in a hurry
	if dist < INF:
		gallop = clampf(dist * CLOSE_IN, gallop * CLOSE_MIN, gallop)
	return gallop


## A thrown rider loses this share of its full health, more at a gallop:
## THROWN_HURT at a stand, twice it at THROWN_FAST m/s or more.
const THROWN_HURT := 0.1
const THROWN_FAST := 10.0


## Health (points) a rider thrown off a horse going `speed` m/s loses.
static func thrown_damage(rider: Creature, speed: float) -> float:
	return rider.def.health_for(rider.scale) * THROWN_HURT * (1.0 + clampf(speed / THROWN_FAST, 0.0, 1.0))


## Breaks the link of `c` (dead, held in a dragon's mouth or gone) with
## its partner `other`: a riderless horse goes wild and bolts on; an
## unhorsed rider drops to the ground (`ground`: the height under it).
static func unlink(c: Creature, other: Creature, ground: float, new_group: int) -> void:
	c.mount_id = 0
	if other == null or other.mount_id != c.id:
		return
	other.mount_id = 0
	if other.def.behaviour == FaunaDef.HUMAN:
		other.position.y = ground
		other.speed = 0.0
		return
	go_wild(other, new_group)


## A horse that lost its rider: no castle, a herd of its own, and it bolts
## on the way it was going (its senses keep it running while a dragon is near).
static func go_wild(horse: Creature, new_group: int) -> void:
	horse.castle = &""
	horse.group = new_group
	horse.home = horse.position
	horse.goal = Vector3.INF
	horse.target = 0
	horse.state = Creature.State.FLEE
	horse.flee_time = 0.0
	horse.timer = 0.0
	horse.want_dir = horse.forward()
	horse.want_speed = horse.def.run_speed
