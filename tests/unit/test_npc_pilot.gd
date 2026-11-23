extends GutTest
## NpcPilot: an NPC dragon walks on, swims in and flies over made-up ground
## without physics. See docs/design/life_cycle.md, "Mother".

const DT := 1.0 / 60.0


## A slope along x (1 m up per 5 m).
class SlopeTerrain:
	extends CreatureTerrain
	func sample(x: float, _z: float) -> Vector2:
		return Vector2(x * 0.2 + 10.0, 0.0)


## Flat ground at y = 5 with a lake (floor at -5) where x > 50.
class LakeTerrain:
	extends CreatureTerrain
	func sample(x: float, _z: float) -> Vector2:
		return Vector2(-5.0, 5.0) if x > 50.0 else Vector2(5.0, 0.0)


## Flat ground at y = 2 with a ridge 60 m high across x = 150 (slopes of 45 degrees).
class RidgeTerrain:
	extends CreatureTerrain
	func sample(x: float, _z: float) -> Vector2:
		return Vector2(2.0 + maxf(60.0 - absf(x - 150.0), 0.0), 0.0)


func _pilot(terrain: CreatureTerrain) -> NpcPilot:
	var p := NpcPilot.new(DragonDef.load_by_id(&"fire"), terrain)
	p.place(Vector3.ZERO, 0.0, false)
	return p


func test_walks_to_a_point_and_stops() -> void:
	var p := _pilot(SlopeTerrain.new())
	assert_almost_eq(p.position.y, 10.0, 0.001, "placed on the ground")
	var target := Vector3(30.0, 0.0, 10.0)
	var top := 0.0
	for i in 60 * 15:
		p.step(target, false, false, DT)
		top = maxf(top, p.velocity.length())
		assert_almost_eq(p.position.y, p.position.x * 0.2 + 10.0, 0.001, "feet on the slope")
	assert_lt(p.distance_to(target), NpcPilot.ARRIVE + 0.1, "it arrives")
	assert_lt(p.velocity.length(), 0.5, "and stands still")
	assert_almost_eq(top, p.def.walk_speed, 0.2, "at walking speed")
	assert_eq(p.mode, DragonMode.GROUND)
	assert_false(p.flapping)


func test_runs_faster_than_it_walks() -> void:
	var p := _pilot(CreatureTerrain.new())
	for i in 120:
		p.step(Vector3(0.0, 0.0, -200.0), false, true, DT)
	assert_almost_eq(p.velocity.length(), p.def.run_speed, 0.2)


func test_turns_on_the_spot_to_face() -> void:
	var p := _pilot(CreatureTerrain.new())
	for i in 120:
		p.step(Vector3.INF, false, false, DT, 1.5)
	assert_almost_eq(p.yaw, 1.5, 0.01)
	assert_eq(p.position, Vector3.ZERO, "without moving")


func test_swims_in_deep_water() -> void:
	var p := _pilot(LakeTerrain.new())
	for i in 60 * 20:
		p.step(Vector3(70.0, 0.0, 0.0), false, false, DT)
	assert_eq(p.mode, DragonMode.SWIM)
	assert_almost_eq(p.position.y, TerrainShape.SEA_LEVEL - p.def.float_depth, 0.001, "floating")
	assert_gt(p.position.x, 60.0, "it swims on")


func test_flies_out_and_lands() -> void:
	var p := _pilot(CreatureTerrain.new())
	var far := Vector3(250.0, 40.0, 0.0)
	var seconds := 0.0
	while p.distance_to(far) > 30.0 and seconds < 60.0:
		p.step(far, true, false, DT)
		seconds += DT
		assert_gte(p.position.y, 0.0, "never under the ground")
	gut.p("flew 250 m out in %.1f s" % seconds)
	assert_lt(seconds, 30.0, "it gets there")
	assert_eq(p.mode, DragonMode.AIR)
	assert_true(p.flapping, "beating its wings")
	assert_gt(p.position.y, 35.0, "at the height asked for (%.1f)" % p.position.y)
	var home := Vector3(0.0, 0.0, 5.0)
	seconds = 0.0
	var hardest := 0.0
	while (not p.on_ground() or p.distance_to(home) > NpcPilot.ARRIVE + 0.1) and seconds < 90.0:
		p.step(home, false, false, DT)
		seconds += DT
		hardest = minf(hardest, p.velocity.y)
		assert_gte(p.position.y, 0.0, "never under the ground")
	gut.p("back and down in %.1f s, sinking at most %.1f m/s" % [seconds, -hardest])
	assert_lt(seconds, 60.0, "it comes back and lands")
	assert_eq(p.mode, DragonMode.GROUND)
	assert_false(p.flapping, "wings folded")
	assert_gte(hardest, -NpcPilot.LAND_SINK - 0.1, "it does not drop out of the sky")


func test_cruises_over_a_ridge() -> void:
	var terrain := RidgeTerrain.new()
	var p := _pilot(terrain)
	var far := Vector3(400.0, 20.0, 0.0)
	var lowest := INF
	for i in 60 * 60:
		p.step(far, true, false, DT)
		if p.position.x > 50.0:
			lowest = minf(lowest, p.position.y - terrain.sample(p.position.x, 0.0).x)
		if p.position.x > 300.0:
			break
	assert_gt(p.position.x, 300.0, "it gets across")
	assert_gt(lowest, 3.0, "well clear of the ridge (%.1f m)" % lowest)


func test_slowed_it_walks_slower() -> void:
	var p := _pilot(CreatureTerrain.new())
	p.speed_factor = 0.3
	var top := 0.0
	for i in 60 * 4:
		p.step(Vector3(0.0, 0.0, -200.0), false, true, DT)
		top = maxf(top, p.velocity.length())
	assert_almost_eq(top, p.def.run_speed * 0.3, 0.2, "frost slows an NPC dragon as it slows a player")


func test_a_push_moves_it_where_it_stands() -> void:
	var p := _pilot(SlopeTerrain.new())
	p.knock = Vector3(6.0, 4.0, 0.0)
	for i in 60:
		p.step(Vector3.INF, false, false, DT)
	assert_almost_eq(p.position.x, 6.0, 0.05, "shoved 6 m in a second")
	assert_almost_eq(p.position.y, p.position.x * 0.2 + 10.0, 0.001, "still on the ground")
	assert_almost_eq(p.velocity.length(), 0.0, 0.001, "the push is not its own speed")
	var flying := NpcPilot.new(DragonDef.load_by_id(&"fire"), CreatureTerrain.new())
	flying.place(Vector3(0.0, 50.0, 0.0), 0.0, true)
	flying.knock = Vector3(5.0, 0.0, 0.0)
	for i in 60:
		flying.step(Vector3(0.0, 50.0, -500.0), true, false, DT)
	assert_almost_eq(flying.position.x, 5.0, 0.3, "and in the air")


## Flat ground at y = 0 and a raised floor (a branch) at y = 40 where x < 20.
class BranchTerrain:
	extends CreatureTerrain
	func sample(_x: float, _z: float) -> Vector2:
		return Vector2.ZERO
	func sample_near(x: float, z: float, y: float) -> Vector2:
		if x < 20.0 and y >= 39.0:
			return Vector2(40.0, 0.0)
		return sample(x, z)


## Phase 30: placed up in a tree it stands on the branch; walked off the
## end it is in the air and comes down to the ground.
func test_stands_on_a_raised_floor_and_falls_off_its_end() -> void:
	var p := NpcPilot.new(DragonDef.load_by_id(&"fire"), BranchTerrain.new())
	p.place(Vector3(0.0, 40.5, 0.0), 0.0, false)
	assert_almost_eq(p.position.y, 40.0, 0.001, "on the branch")
	for i in 60:
		p.step(Vector3(5.0, 0.0, 0.0), false, false, DT)
	assert_almost_eq(p.position.y, 40.0, 0.001, "still on it, walking along")
	assert_true(p.on_ground())
	var fell := false
	for i in 60 * 20:
		p.step(Vector3(40.0, 0.0, 0.0), false, false, DT)
		if p.mode == DragonMode.AIR:
			fell = true
	assert_true(fell, "off the end it is in the air")
	assert_lt(p.position.y, 1.0, "and comes down to the ground")
