class_name WorldCreatureTerrain
extends CreatureTerrain
## Ground for animals in a World: the terrain formula, and dug holes from
## the edit log (an animal walks down into a hole, up to 30 m), and the
## castles (CastleGround: plinths, walls, gate ramps) and farms (FarmGround:
## terraces, fences, buildings, gate ramps). Caves under the
## surface are ignored.

const STEP := 0.5
const MAX_DROP := 30.0

var world: World
var castles: CastleGround
var farms: FarmGround


func _init(p_world: World) -> void:
	world = p_world
	castles = CastleGround.new(world.castle_sites())
	farms = FarmGround.new(world.farm_sites())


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
