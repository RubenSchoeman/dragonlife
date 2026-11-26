class_name WorldCreatureTerrain
extends CreatureTerrain
## Ground for animals in a World: the terrain formula, and dug holes from
## the edit log (an animal walks down into a hole, up to 30 m), and the
## castles (CastleGround: plinths, walls, gate ramps) and farms (FarmGround:
## terraces, fences, buildings, gate ramps). Caves under the
## surface are ignored. `sample_near` also stands creatures on the ancient
## trees (AncientTreeSite.floor_below) when they are up in one.

const STEP := 0.5
const MAX_DROP := 30.0
## A creature this far over the ground (m) may stand on a tree.
const TREE_LIFT := 2.0

var world: World
var castles: CastleGround
var farms: FarmGround
## Climbable plain trees (made when a cat first looks for one).
var _flora: FloraFinder


func _init(p_world: World) -> void:
	world = p_world
	castles = CastleGround.new(world.castle_sites())
	farms = FarmGround.new(world.farm_sites())


func tree_at(x: float, z: float) -> AncientTreeSite:
	return world.ancient_trees().covering(x, z)


## The nearest ancient tree within CatClimb.ANCIENT_REACH, else the nearest
## climbable plain tree within CatClimb.REST_REACH ({} = none).
func rest_tree(from: Vector3) -> Dictionary:
	var site := world.ancient_trees().nearest(from, CatClimb.ANCIENT_REACH)
	if site != null:
		return grounded(CatClimb.ancient_tree(site, from, 0.0))
	if _flora == null:
		_flora = FloraFinder.climbable(world.shape, world.biomes, world.flora, world.edits.edit_log)
		_flora.castles = world.castle_sites()
		_flora.trees = world.ancient_trees()
		_flora.farms = world.farm_sites()
		_flora.roads = world.road_net()
	var p := _flora.nearest(from, CatClimb.REST_REACH)
	if p.is_empty():
		return {}
	return CatClimb.plain_tree(p["position"], p["scale"], (p["def"] as FloraDef).trunk_height, from)


func sample_near(x: float, z: float, y: float) -> Vector2:
	var base := sample(x, z)
	if y < base.x + TREE_LIFT:
		return base
	var tree := world.ancient_trees().covering(x, z)
	if tree == null:
		return base
	var top := tree.floor_below(Vector3(x, y, z), base.x)
	if is_nan(top) or top <= base.x:
		return base
	return Vector2(top, 0.0)


func sample(x: float, z: float) -> Vector2:
	var h := world.shape.height_at(x, z)
	var castle := castles.site_at(x, z)
	if castle != null:
		var stand := CastleGround.stand(castle, x, z, h)
		if stand > h:
			return Vector2(stand, 0.0)
	else:
		var farm := farms.site_at(x, z)
		if farm != null:
			var top := farms.stand(farm, x, z, h)
			if top > h:
				return Vector2(top, 0.0)
	var water := maxf(TerrainShape.SEA_LEVEL - h, 0.0)
	var log := world.edits.edit_log
	if log.size() > 0 and log.is_dug(Vector3(x, h - 0.25, z)):
		var y := h - STEP
		while y > h - MAX_DROP and world.terrain_sdf(Vector3(x, y - 0.25, z)) > 0.0:
			y -= STEP
		h = y
	return Vector2(h, water)
