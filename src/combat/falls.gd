class_name Falls
extends RefCounted
## Things let go of in the air falling to the ground (server): a carried
## item, or an animal or human let out of the jaws. Each falls along the arc
## FallRules works out when it is let go, with the carrier's velocity; it
## lands where that arc meets the ground (or a tree's floor). An item can be
## caught again on the way down. Owned and ticked by the CombatService.
## See docs/design/fauna.md, "Dropping".

var session: Session
var _ground: WorldCreatureTerrain
## Falling item id -> peer id of the player who let go of it.
var _items := {}
## Falling creature ids.
var _creatures: Array[int] = []


func _init(p_session: Session, ground: WorldCreatureTerrain) -> void:
	session = p_session
	_ground = ground


## Height of what lies under (x, y, z): the ground, the sea floor, a tree's floor.
func height_under(x: float, z: float, y: float) -> float:
	return _ground.sample_near(x, z, y).x


## Lets `item` fall from `from`, carried at `carrier_velocity`, let go of by
## the player `peer`. A thing already on the ground lands at once.
func drop_item(item: FoodItem, from: Vector3, carrier_velocity: Vector3, peer: int) -> void:
	var vel := FallRules.start_velocity(carrier_velocity)
	item.start_fall(from, vel, FallRules.landing(from, vel, height_under))
	item.version += 1
	if item.falling():
		_items[item.id] = peer
	else:
		_land_item(item, peer)


## Lets the animal or human `c` fall from `from`, out of the jaws of the
## dragon `by` (net id) moving at `carrier_velocity`. It lands on the
## ground, a tree's floor or the water's top; a fall onto ground hurts it
## as a fall off a castle wall does (CastleStrike.fall_damage).
func drop_creature(c: Creature, from: Vector3, carrier_velocity: Vector3, by: int) -> void:
	var vel := FallRules.start_velocity(carrier_velocity)
	var land := FallRules.landing(from, vel, surface_under)
	c.state = Creature.State.HELD
	c.held_by = 0
	c.speed = 0.0
	c.fall_from = from
	c.fall_velocity = vel
	c.fall_time = float(land["time"])
	c.fall_t = 0.0
	c.fall_to = land["to"]
	c.fall_height = float(land["height"])
	c.fall_by = by
	c.position = from
	if c.fall_time > 0.0:
		_creatures.append(c.id)
	else:
		_land_creature(c)


## Height of what a creature lands on under (x, y, z): the water's top
## where there is water.
func surface_under(x: float, z: float, y: float) -> float:
	var s := _ground.sample_near(x, z, y)
	return s.x + s.y


## Whether the creature with this id is falling (tests).
func is_falling(id: int) -> bool:
	return _creatures.has(id)


## How many things are in the air (tests, console).
func count() -> int:
	return _items.size() + _creatures.size()


## Moves every falling thing on by `dt` seconds; lands those that arrive.
func tick(dt: float) -> void:
	if not _creatures.is_empty():
		_tick_creatures(dt)
	if _items.is_empty():
		return
	var items: Dictionary = session.world.items.items
	for id: int in _items.keys():
		var item: FoodItem = items.get(id)
		if item == null or item.carried_by != 0 or not item.falling():
			_items.erase(id)  # eaten, gone, or caught on the way down
			continue
		item.fall_t += dt
		item.position = item.fall_point(item.fall_t)
		if item.fall_t >= item.fall_time:
			var peer: int = _items[id]
			_items.erase(id)
			item.position = item.fall_to
			item.stop_falling()
			item.version += 1
			_land_item(item, peer)


## Landed: a nest takes nest stuff in, a mate looks at a gift.
func _land_item(item: FoodItem, peer: int) -> void:
	if session.nesting.take_in(item, peer) != null or not session.world.items.items.has(item.id):
		return
	var player: NetPlayer = session.players.get(peer)
	if player != null:
		session.courtship.offer(item, player)


func _tick_creatures(dt: float) -> void:
	var sim := session.fauna.sim
	for id: int in _creatures.duplicate():
		var c := sim.get_creature(id)
		if c == null or c.held_by != 0 or c.state != Creature.State.HELD:
			_creatures.erase(id)  # died, gone, or bitten again on the way down
			continue
		c.fall_t += dt
		if c.fall_t < c.fall_time:
			c.position = FallRules.at(c.fall_from, c.fall_velocity, c.fall_t)
			continue
		_creatures.erase(id)
		_land_creature(c)


## Landed: back in play where it came down. A fish needs deep enough water
## (on land it dies); a fall onto ground hurts, into water it does not.
func _land_creature(c: Creature) -> void:
	c.fall_time = 0.0
	var at := c.fall_to
	var s := _ground.sample_near(at.x, at.z, at.y)
	c.state = Creature.State.IDLE
	c.think_in = 0.0
	var killer := -c.fall_by if c.fall_by != 0 else 0
	if c.is_fish():
		if s.y < CombatService.FISH_DROP_WATER:
			c.position = Vector3(at.x, s.x, at.z)
			session.fauna.damage(c.id, c.health + 1.0, killer)  # a fish on land dies
			return
		c.position = Vector3(at.x, TerrainShape.SEA_LEVEL - c.def.swim_depth_min, at.z)
	else:
		c.position = Vector3(at.x, s.x, at.z)
	c.home = c.position
	if s.y > 0.0 or c.is_fish():
		return
	var dmg := CastleStrike.fall_damage(c.fall_height, c.def.health_for(c.scale))
	if dmg > 0.0:
		session.fauna.damage(c.id, dmg, killer)
