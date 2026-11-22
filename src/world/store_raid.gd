class_name StoreRaid
extends RefCounted
## Where a dragon can get at a farm's store: anywhere over the barn's ground
## once the barn is broken, or at the door of a standing one when the
## dragon is small enough to go in. Plain static rules. See
## docs/design/farms.md, "Phase 27".

## A broken barn's ground grown by this much (m) each way.
const MARGIN := 1.0
## The mouth at most this high over the yard (m).
const HEIGHT := 3.0
## A standing barn: the mouth this near its door (m), and only for a dragon
## whose back (legs + body) is lower than DOOR_FIT m: a hatchling or a
## juvenile creeps in; an adult (2.7 m) must break the barn.
const DOOR_REACH := 1.5
const DOOR_FIT := 2.0
## How far from a farm's yard a store can be reached (m; for the lookup).
const REACH := 2.0


## Whether world point `mouth` is at `site`'s store for a dragon of `def`.
static func at_store(site: FarmSite, mouth: Vector3, def: DragonDef) -> bool:
	var l := site.layout()
	if l == null or l.barn == null:
		return false
	var local := site.to_local(mouth)
	if local.y < -1.0 or local.y > HEIGHT:
		return false
	if site.broken.has(l.barn.index):
		var b := l.barn.bounds.grow(MARGIN)
		return local.x >= b.position.x and local.x <= b.end.x and local.z >= b.position.z and local.z <= b.end.z
	if not fits_door(def):
		return false
	return Vector2(local.x - l.barn_door.x, local.z - l.barn_door.z).length() <= DOOR_REACH


## Whether a dragon of `def` is small enough to creep in by a barn's door.
static func fits_door(def: DragonDef) -> bool:
	return def.leg_length + def.body_radius * 2.0 < DOOR_FIT
