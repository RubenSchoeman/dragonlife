class_name CreatureMotion
extends RefCounted
## Moves an animal toward what its brain wants: turn at `turn_rate`, speed
## up or slow down, step, then stand on the ground (or keep to its depth in
## water, for fish). Land animals stop at water deeper than WADE_DEPTH and
## at slopes steeper than MAX_SLOPE; fish stop where water gets shallower
## than FISH_MIN_WATER. Plain rules. See docs/design/fauna.md.

const WADE_DEPTH := 0.4
const MAX_SLOPE := 1.2
const FISH_MIN_WATER := 2.0
## Fish keep this far above the floor.
const FISH_FLOOR_GAP := 0.6
## Fish rise and sink at most this fast (m/s).
const FISH_VERTICAL_SPEED := 1.5
## Humans step up this much (m) at any pace (a plinth's lip), and never
## step down more than HUMAN_DROP (off a wall).
const HUMAN_STEP := 0.4
const HUMAN_DROP := 2.5


static func step(c: Creature, terrain: CreatureTerrain, dt: float) -> void:
	if c.state == Creature.State.HELD or not c.is_alive():
		return
	if not c.tree.is_empty():
		CatClimb.step(c, dt)
		return
	if c.climbing:
		_climb(c, terrain, dt)
		return
	_knock(c, terrain, dt)
	if c.effects.is_down():
		# Knocked down: it lies where the gust left it.
		c.speed = 0.0
		return
	# Turn toward the wanted direction.
	if c.want_dir != Vector3.ZERO:
		var want_yaw := atan2(-c.want_dir.x, -c.want_dir.z)
		var diff := angle_difference(c.yaw, want_yaw)
		var max_turn := c.def.turn_rate * dt
		c.yaw = wrapf(c.yaw + clampf(diff, -max_turn, max_turn), -PI, PI)
	var accel := maxf(c.def.run_speed, 1.0) * 2.0
	c.speed = move_toward(c.speed, c.want_speed * clampf(c.scale, 0.7, 1.3) * c.effects.speed_factor(), accel * dt)
	if c.speed <= 0.001:
		_settle(c, terrain, dt)
		return
	var next := c.position + c.forward() * c.speed * dt
	var there := terrain.sample_near(next.x, next.z, c.position.y)
	if c.is_fish():
		if there.y < FISH_MIN_WATER:
			c.blocked = true
			c.speed = 0.0
			return
		c.position = Vector3(next.x, c.position.y, next.z)
		_settle(c, terrain, dt, there)
		return
	# A land animal stands on the ground it was put on last step: its height
	# is the ground here (one terrain sample fewer; performance pass).
	var rise := there.x - c.position.y
	var run := c.speed * dt
	if c.def.behaviour == FaunaDef.HUMAN:
		run = maxf(run, HUMAN_STEP / MAX_SLOPE)
		if rise < -HUMAN_DROP:
			c.blocked = true
			c.speed = 0.0
			return
	elif c.def.climbs_trees and rise < -HUMAN_DROP and terrain.tree_at(c.position.x, c.position.z) != null:
		# A cat up an ancient tree does not walk off a branch (CatClimb takes
		# it down the trunk).
		c.blocked = true
		c.speed = 0.0
		return
	if there.y > WADE_DEPTH or (rise > 0.0 and rise > MAX_SLOPE * run):
		c.blocked = true
		c.speed = 0.0
		return
	c.blocked = false
	c.position = Vector3(next.x, there.x, next.z)


## Up an ancient tree's trunk at the tree's pace; off at the crown floor.
static func _climb(c: Creature, terrain: CreatureTerrain, dt: float) -> void:
	var site := terrain.tree_at(c.position.x, c.position.z)
	c.speed = 0.0
	if site == null:
		c.climbing = false
		return
	c.position = ClimbRules.npc_climb(site, c.position, dt)
	if ClimbRules.npc_at_top(site, c.position):
		c.climbing = false


## A push from an ability moves it sideways (not into deep water for land
## animals, not out of the water for fish).
static func _knock(c: Creature, terrain: CreatureTerrain, dt: float) -> void:
	var k := c.effects.knock_velocity()
	if k == Vector3.ZERO:
		return
	var next := c.position + Vector3(k.x, 0.0, k.z) * dt
	var there := terrain.sample_near(next.x, next.z, c.position.y)
	if c.is_fish():
		if there.y < FISH_MIN_WATER:
			return
		c.position = Vector3(next.x, c.position.y, next.z)
		return
	if there.y > WADE_DEPTH:
		return
	c.position = Vector3(next.x, there.x, next.z)


## Keeps it on the ground (land) or within its depth range (fish).
static func _settle(c: Creature, terrain: CreatureTerrain, dt: float, sample: Vector2 = Vector2.INF) -> void:
	var s := sample if sample != Vector2.INF else terrain.sample_near(c.position.x, c.position.z, c.position.y)
	if not c.is_fish():
		c.position.y = s.x
		return
	var bottom := s.x + FISH_FLOOR_GAP
	var top := maxf(TerrainShape.SEA_LEVEL - c.def.swim_depth_min * c.scale, bottom)
	var want := c.position.y
	if c.want_y == -INF:
		want = bottom
	elif not is_nan(c.want_y):
		want = lerpf(bottom, top, clampf(c.want_y, 0.0, 1.0))
	c.position.y = clampf(move_toward(c.position.y, want, FISH_VERTICAL_SPEED * dt), bottom, top)
