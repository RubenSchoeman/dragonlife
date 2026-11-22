class_name FarmerBrain
extends RefCounted
## What a farmer does (CreatureBrain sends a human with a farm here): runs
## from a dragon (a hatchling it pokes at with its pitchfork, as HumanBrain
## fights), goes indoors at night, and by day works: picks the most urgent
## free job of its farm (harvest a ripe plot, water a dry one, milk, shear
## or gather eggs, plough, sow; nearest first, claimed so no two farmers
## take one), walks there by the farm's ways (FarmPaths; to the well first
## for water), works a few seconds (Creature.State.WORK) and carries what it
## got to the barn. At a load hour one farmer carries a load from the barn
## along the road to the castle's store and walks back (CART, Phase 28).
## Nothing to do: it walks about the yard. Plain rules.
## See docs/design/farms.md, "Phase 26" and "Phase 28".

const TEND := &"tend"
const CARRY := &"carry"
const HOME := &"home"
const INDOORS := &"indoors"
## Running into the house from a dragon.
const HIDE := &"hide"
## Running to the castle along the farm's road (Phase 28).
const ROAD := &"road"
## Carrying a load to the castle's store and back (Phase 28; job_index:
## CART_BARN, CART_OUT, CART_BACK).
const CART := &"cart"
## A farmer running for the road takes to it this near the ramp's foot (m).
const ROAD_FOOT := 3.0
const CART_BARN := 0
const CART_OUT := 1
const CART_BACK := 2
## A farmer this near the yard (m past its edge) runs into the house from
## a dragon; farther out it runs away over the fields.
const HIDE_REACH := 12.0
## Hidden farmers stay in this long (in-game hours; FarmWork.hide_until).
const HIDE_HOURS := 0.6
## _walk: still walking, there, or it could not get there.
const WALKING := 0
const THERE := 1
const FAILED := -1
## A walk ending blocked this far (m) or more from its end failed.
const FAIL_DISTANCE := 3.0
## Seconds of work per job (`fill`: the bucket at the well).
const WORK_SECONDS := {FieldRules.PLOUGH: 8.0, FieldRules.SOW: 6.0, FieldRules.WATER: 5.0,
		FieldRules.HARVEST: 8.0, TEND: 6.0, &"fill": 2.0}
## Units a farmer takes from a pen at one visit.
const TEND_TAKE := 6
## A dragon shorter than this (m) is fought (a hatchling); else it runs.
const FIGHT_BELOW := HumanBrain.ADULT_LENGTH * 0.4
## A waypoint is reached within this (m); the last one within ARRIVED_LAST.
const ARRIVED := 1.0
const ARRIVED_LAST := 0.7
## Idle: a pause (s) at each yard spot.
const PAUSE_MIN := 3.0
const PAUSE_MAX := 8.0


## One decision (CreatureBrain counts the timers).
static func think(c: Creature, s: CreatureSenses, dt: float) -> void:
	var h := c.def as HumanDef
	var w := s.farm_work
	if c.job == INDOORS:
		c.want_speed = 0.0
		return
	var seen := HumanBrain.sees(c, s)
	if c.job == HIDE:
		_hide(c, s)
		return
	if c.job == ROAD:
		_run_road(c, s)
		return
	if c.job == CART:
		_cart(c, s, seen and (s.dragon_length >= FIGHT_BELOW or HumanBrain.broken(c, s)), h)
		return
	if seen and (s.dragon_length >= FIGHT_BELOW or HumanBrain.broken(c, s)):
		_flee(c, s, h)
		return
	if c.state == Creature.State.FLEE:
		if s.dragon_dist < h.calm_distance:
			_flee(c, s, h)
			return
		c.state = Creature.State.IDLE
		c.way = PackedVector3Array()
	if seen:
		_drop_job(c, w)
		HumanBrain._fight(c, s, dt)
		return
	if c.state in [Creature.State.CHASE, Creature.State.ATTACK, Creature.State.ALERT]:
		c.state = Creature.State.IDLE
		c.way = PackedVector3Array()
	if is_night(s.hours) and c.job != CARRY and c.job != HOME:
		_drop_job(c, w)
		c.job = HOME
		_go(c, s, s.farm_paths.places["house"])
	match c.job:
		HOME:
			if _walk(c) != WALKING:
				c.job = INDOORS
				c.state = Creature.State.IDLE
				c.want_speed = 0.0
		CARRY:
			if _walk(c) != WALKING:
				if not c.carry.is_empty():
					w.store_add(c.carry[0], int(c.carry[1]))
				c.carry = []
				c.job = &""
		&"":
			if not pick(c, s):
				_idle(c, s)
		_:
			_do_job(c, s)


## Whether hour `hours` (in-game hours since the world began) is night.
static func is_night(hours: float) -> bool:
	var hr := fposmod(hours, 24.0)
	return hr < FieldRules.DAY_START or hr >= FieldRules.DAY_END


## Picks and claims the most urgent free job; true when it took one.
static func pick(c: Creature, s: CreatureSenses) -> bool:
	var w := s.farm_work
	if _pick_cart(c, s):
		return true
	var site := s.farm
	var plots := site.plots
	var best := [INF, -1, &""]
	for want: StringName in [FieldRules.HARVEST, FieldRules.WATER, TEND, FieldRules.PLOUGH, FieldRules.SOW]:
		if want == TEND:
			var l := site.layout()
			for i in l.pens.size():
				if not w.is_free("pen%d" % i, c.id) or not can_tend(s, i):
					continue
				var at := site.transform() * (s.farm_paths.places["pen%d" % i] as Vector3)
				var d := _flat(c.position, at)
				if d < float(best[0]):
					best = [d, i, TEND]
		else:
			for i in mini(plots.size(), w.plots.size()):
				if FieldRules.job_of(w.plots[i]) != want or not w.is_free("plot%d" % i, c.id):
					continue
				var d := _flat(c.position, plots[i].centre)
				if d < float(best[0]):
					best = [d, i, want]
		if int(best[1]) >= 0:
			break
	if int(best[1]) < 0:
		return false
	c.job = best[2]
	c.job_index = int(best[1])
	w.claim(_key(c), c.id)
	c.carry = []
	c.state = Creature.State.PATROL
	if c.job == FieldRules.WATER:
		_go(c, s, s.farm_paths.places["well"])
	elif c.job == TEND:
		_go(c, s, s.farm_paths.places["pen%d" % c.job_index])
	else:
		_go_world(c, s, _target(c, s))
	return true


## Whether pen `i` has produce a farmer takes (milk, wool; eggs).
static func can_tend(s: CreatureSenses, i: int) -> bool:
	var pen := s.farm.layout().pens[i]
	var def := FaunaDef.find(pen.kind)
	return ProduceRules.gives(def) and s.farm_herds != null and s.farm_herds.stock(pen.kind, s.hours) >= 1.0


## Walks to its job, works it, and sets off to the barn with what it got.
static func _do_job(c: Creature, s: CreatureSenses) -> void:
	var w := s.farm_work
	# Still wanted? (A dragon ate the plot, another hand did it.)
	var valid := can_tend(s, c.job_index) if c.job == TEND else \
			(c.job_index < w.plots.size() and FieldRules.job_of(w.plots[c.job_index]) == c.job)
	if not valid and c.state != Creature.State.WORK:
		_drop_job(c, w)
		return
	if c.state == Creature.State.WORK:
		c.want_speed = 0.0
		if c.timer > 0.0:
			return
		_finish(c, s)
		return
	var walked := _walk(c)
	if walked == WALKING:
		return
	if walked == FAILED:
		_drop_job(c, w)
		c.state = Creature.State.IDLE
		c.timer = c.rng.randf_range(PAUSE_MIN, PAUSE_MAX)
		return
	var water_fill := c.job == FieldRules.WATER and c.carry.is_empty()
	c.state = Creature.State.WORK
	c.timer = float(WORK_SECONDS[&"fill" if water_fill else c.job])
	var to := _target(c, s)
	if water_fill:
		to = s.farm.transform() * FarmPaths.well_centre(s.farm_paths)
	c.want_dir = Vector3(to.x - c.position.x, 0.0, to.z - c.position.z).normalized()


## The work is done: the plot or pen changes, and what it got is carried.
static func _finish(c: Creature, s: CreatureSenses) -> void:
	var w := s.farm_work
	c.state = Creature.State.PATROL
	if c.job == FieldRules.WATER and c.carry.is_empty():
		c.carry = [&"water", 1]
		_go_world(c, s, _target(c, s))
		return
	var got: Array = []
	if c.job == TEND:
		var kind := s.farm.layout().pens[c.job_index].kind
		var n := s.farm_herds.take(kind, TEND_TAKE, s.hours)
		if n > 0:
			got = [FaunaDef.find(kind).produce, n]
	else:
		got = w.work(c.job_index, c.job, s.hours, false)
	w.release(c.id)
	c.carry = got
	c.job_index = -1
	if got.is_empty():
		c.job = &""
		return
	c.job = CARRY
	_go(c, s, s.farm_paths.places["barn"])


## Where its job is done (world): the plot's middle or before the pen's gate.
static func _target(c: Creature, s: CreatureSenses) -> Vector3:
	if c.job == TEND:
		# The pen's gate itself: it faces into the pen.
		return s.farm.transform() * s.farm.layout().pens[c.job_index].gate
	return s.farm.plots[c.job_index].centre


static func _key(c: Creature) -> String:
	return ("pen%d" if c.job == TEND else "plot%d") % c.job_index


## Sets its way to `local` (a point in the farm's own frame).
static func _go(c: Creature, s: CreatureSenses, local: Vector3) -> void:
	var site := s.farm
	var from := site.to_local(c.position)
	var pts := s.farm_paths.way(Vector3(from.x, 0.0, from.z), Vector3(local.x, 0.0, local.z))
	var out := PackedVector3Array()
	for p in pts:
		out.append(site.transform() * p)
	c.way = out
	c.way_at = 0


## Sets its way to world point `to`.
static func _go_world(c: Creature, s: CreatureSenses, to: Vector3) -> void:
	_go(c, s, s.farm.to_local(to))


## Walks its way: WALKING, THERE (at its end, or it has none) or FAILED
## (blocked short of its end).
static func _walk(c: Creature, speed: float = 0.0) -> int:
	if c.way_at >= c.way.size():
		c.want_speed = 0.0
		return THERE
	var p := c.way[c.way_at]
	var to := Vector3(p.x - c.position.x, 0.0, p.z - c.position.z)
	var last := c.way_at == c.way.size() - 1
	# Blocked while facing its way (not merely still turning): on to the
	# next point (a corner cut too fine).
	var stuck := c.blocked and to.length() > 0.001 and c.forward().dot(to.normalized()) > 0.85
	c.blocked = false
	if to.length() < (ARRIVED_LAST if last else ARRIVED) or stuck:
		c.way_at += 1
		if c.way_at >= c.way.size():
			c.want_speed = 0.0
			return FAILED if stuck and to.length() >= FAIL_DISTANCE else THERE
		p = c.way[c.way_at]
		to = Vector3(p.x - c.position.x, 0.0, p.z - c.position.z)
	if c.state != Creature.State.FLEE:
		c.state = Creature.State.PATROL
	c.want_dir = to.normalized() if to.length() > 0.001 else c.forward()
	c.want_speed = speed if speed > 0.0 else c.def.walk_speed
	return WALKING


## Nothing to do: walks to a yard spot, pauses, walks on.
static func _idle(c: Creature, s: CreatureSenses) -> void:
	if c.way_at < c.way.size():
		if _walk(c) == FAILED:
			c.way = PackedVector3Array()
		return
	c.want_speed = 0.0
	if c.state != Creature.State.IDLE:
		c.state = Creature.State.IDLE
		c.timer = c.rng.randf_range(PAUSE_MIN, PAUSE_MAX)
		return
	if c.timer > 0.0:
		return
	var nodes := s.farm_paths.nodes
	if nodes.is_empty():
		return
	_go(c, s, nodes[c.rng.randi_range(0, nodes.size() - 1)])


## Runs from the dragon (dropping its job and what it carries): into the
## house when in or near the yard (and the house stands), else away over the
## fields.
static func _flee(c: Creature, s: CreatureSenses, h: HumanDef) -> void:
	if c.job == CARRY and not c.carry.is_empty():
		s.farm_work.store_add(c.carry[0], int(c.carry[1]))  # dropped at the door
	_drop_job(c, s.farm_work)
	c.carry = []
	var local := s.farm.to_local(c.position)
	var reach := s.farm.footprint * 0.5 + HIDE_REACH
	var house := s.farm.layout().house
	var can_hide := house != null and not s.farm.broken.has(house.index)
	if can_hide and absf(local.x) <= reach and absf(local.z) <= reach:
		c.job = HIDE
		c.state = Creature.State.FLEE
		_go(c, s, s.farm_paths.places["house"])
		_hide(c, s)
		return
	# Out on the fields, or with nowhere to hide: to the castle by road
	# (round the terrace to the ramp's foot first).
	if RoadFollow.start_line(c, s.farm_road, RoadEdge.FARM_WIDTH * 0.5, true):
		c.job = ROAD
		c.state = Creature.State.FLEE
		_go(c, s, s.farm_paths.places["foot"])
		_run_road(c, s)
		return
	c.state = Creature.State.FLEE
	var away := Vector3(c.position.x - s.dragon_pos.x, 0.0, c.position.z - s.dragon_pos.z)
	if s.dragon_dist == INF or away.length() < 0.01:
		away = c.forward()
	var dir := away.normalized()
	if c.blocked:
		dir = dir.rotated(Vector3.UP, PI * 0.5 * (1.0 if c.id % 2 == 0 else -1.0))
	c.want_dir = dir
	c.want_speed = c.def.walk_speed * 1.5 if c.tired > 0.0 else h.run_speed


## Runs along its way into the house; there it is indoors (folded) and the
## farm keeps its farmers in a while.
static func _hide(c: Creature, s: CreatureSenses) -> void:
	c.state = Creature.State.FLEE
	var speed := c.def.walk_speed * 1.5 if c.tired > 0.0 else c.def.run_speed
	if _walk(c, speed) != WALKING:
		c.job = INDOORS
		c.want_speed = 0.0
		s.farm_work.hide_until = maxf(s.farm_work.hide_until, s.hours + HIDE_HOURS)


## Whether `c` is within `reach` m (flat) of the end of its way.
static func _near_end(c: Creature, reach: float) -> bool:
	if c.way.is_empty():
		return true
	var e := c.way[c.way.size() - 1]
	return Vector2(e.x - c.position.x, e.z - c.position.z).length() <= reach


## Runs along the road to its castle; at the castle's end it goes in
## (folded, as hiding ones are) and the farm keeps its farmers in a while.
static func _run_road(c: Creature, s: CreatureSenses) -> void:
	c.state = Creature.State.FLEE
	var pace := c.def.walk_speed * 1.5 if c.tired > 0.0 else c.def.run_speed
	# Near the ramp's foot is near enough (a sally may stand on it).
	if c.way_at < c.way.size() and not _near_end(c, ROAD_FOOT) and _walk(c, pace) == WALKING:
		return
	c.way = PackedVector3Array()
	if not RoadFollow.march(c, null, pace):
		c.job = INDOORS
		c.want_speed = 0.0
		if s.farm_work != null:
			s.farm_work.hide_until = maxf(s.farm_work.hide_until, s.hours + HIDE_HOURS)


## At a load hour (CarryRules.due) with enough in the store and a road to
## the castle, one free farmer takes the cart: to the barn first.
static func _pick_cart(c: Creature, s: CreatureSenses) -> bool:
	var w := s.farm_work
	if not w.ship.is_valid() or s.farm_road.size() < 2 or not w.is_free("cart", c.id):
		return false
	if (CarryRules.due(w.carried, s.hours) == -INF and not w.cart_wanted) or not CarryRules.enough(w.store):
		return false
	c.job = CART
	c.job_index = CART_BARN
	w.claim("cart", c.id)
	c.carry = []
	c.state = Creature.State.PATROL
	_go(c, s, s.farm_paths.places["barn"])
	return true


## The cart: to the barn for the load, out of the gate and along the road to
## the castle at a walk (a run once a dragon is seen), the load into the
## castle's store, and back along the road. A dragon seen before it leaves
## the farm: the load goes back and it runs as any farmer; on the way back:
## it runs to the castle by road.
static func _cart(c: Creature, s: CreatureSenses, danger: bool, h: HumanDef) -> void:
	var w := s.farm_work
	var half := RoadEdge.FARM_WIDTH * 0.5
	match c.job_index:
		CART_BARN:
			if danger:
				_drop_cart(c, w)
				_flee(c, s, h)
				return
			var walked := _walk(c)
			if walked == WALKING:
				return
			var got := w.take_load() if walked == THERE else []
			if got.is_empty():
				_drop_cart(c, w)
				return
			w.carried = maxf(w.carried, s.hours)
			w.cart_wanted = false
			c.carry = got
			c.job_index = CART_OUT
			_go(c, s, s.farm_paths.places["foot"])
			RoadFollow.start_line(c, s.farm_road, half, false)
		CART_OUT:
			if danger:
				if c.way_at < c.way.size():
					_drop_cart(c, w)  # still in the farm
					_flee(c, s, h)
					return
				c.road_run = true
				c.state = Creature.State.FLEE
			var pace := RoadFollow.speed(c, false)
			if c.way_at < c.way.size() and _walk(c, pace) == WALKING:
				return
			c.way = PackedVector3Array()
			if RoadFollow.march(c, null, pace):
				return
			deliver(c, w)
			c.job_index = CART_BACK
			c.state = Creature.State.PATROL
			var back := s.farm_road.duplicate()
			back.reverse()
			RoadFollow.start_line(c, back, half, false)
		_:
			if danger:
				# Back to the castle at a run, from where it is on the road.
				var line := s.farm_road
				w.release(c.id)
				if RoadFollow.start_line(c, line, half, true):
					c.road_at = int(RoadFollow.nearest(line, c.position).x)
					c.job = ROAD
					c.job_index = -1
					c.way = PackedVector3Array()
					_run_road(c, s)
					return
			if c.state != Creature.State.FLEE:
				c.state = Creature.State.PATROL
			if RoadFollow.march(c, null, RoadFollow.speed(c, false)):
				return
			w.release(c.id)
			c.job = &""
			c.job_index = -1
			c.state = Creature.State.IDLE


## Its load reaches the castle's store (at the road's end, or folded on the
## way there); the castle pays for it (Phase 29, at the load's hour).
static func deliver(c: Creature, w: FarmWork) -> void:
	if not c.carry.is_empty() and w.ship.is_valid():
		w.deliver_load(c.carry, w.carried)
	c.carry = []


## Gives up the cart: a load not yet away goes back into the store.
static func _drop_cart(c: Creature, w: FarmWork) -> void:
	for e: Array in c.carry:
		w.store_add(e[0], float(e[1]))
	c.carry = []
	RoadFollow.stop(c)
	c.job = &""
	c.job_index = -1
	_drop_job(c, w)


## Gives up its job and claim (what it carries is kept for the barn).
static func _drop_job(c: Creature, w: FarmWork) -> void:
	if w != null:
		w.release(c.id)
	if c.job != CARRY and c.job != HOME and c.job != HIDE and c.job != ROAD:
		c.job = &""
		c.job_index = -1
		if not c.carry.is_empty() and c.carry[0] == &"water":
			c.carry = []
	c.way = PackedVector3Array()
	c.way_at = 0
	if c.state == Creature.State.WORK:
		c.state = Creature.State.IDLE


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
