class_name World
extends Node3D
## The game world for one seed: voxel terrain plus (on clients) its visuals.
## Create with `World.new(seed)` and add to the tree. See docs/design/world.md.

const TERRAIN_SHADER := preload("res://src/world/shaders/terrain.gdshader")
const WATER_SHADER := preload("res://src/world/shaders/water.gdshader")
## Side of the water plane; must reach past the far clip plane.
const WATER_SIZE := 12000.0

var world_seed := 1
## How far terrain is loaded and drawn around each viewer, in metres.
var view_distance := 2048
var shape: TerrainShape
var biomes: BiomeSet
var flora: FloraSet
var clock := WorldClock.new()
## The weather (every machine works it out from the seed and the clock; the
## server sends and saves what the console sets). See docs/design/clouds.md.
var weather: WeatherState
## The storm (at most one; the server decides and sends it, every machine
## works out its clouds, rain and wind). See docs/design/storms.md.
var storm := StormState.new()
## Sun and moon shadows (client setting; set before adding to the tree).
var shadows := true
## Distance (m) of the terrain's finest detail level (the quality option).
var lod_distance := 64.0
## How far plants are drawn, as a ratio (the view distance option).
var flora_scale := 1.0
## How far trees are drawn (m; the tree distance option, never past the terrain).
var tree_distance := GameOptions.BASE_TREE_DISTANCE
## How far (m) trees have leaves (the leaf distance option).
var leaf_distance := GameOptions.BASE_LEAF_DISTANCE
var terrain: VoxelLodTerrain
## Client only (null on a headless server).
var map: WorldMap
var water: MeshInstance3D
var flora_layer: FloraLayer
## Client only: grass round the camera (visual, nothing networked).
var grass_layer: GrassLayer
var sky: SkyRig
## Client only: the clouds round the camera and their shadows.
var cloud_layer: CloudLayer
## Client only: the overcast deck, rain, grey sky and wet ground.
var weather_layer: WeatherLayer
## Client only: fog in the woods on nights after rain.
var forest_fog: ForestFog
## How thick the fog in the woods is and who it hides (every machine).
var fog: FogState
## How far in a cave the camera is (dark fog, dim light, the glow, sound).
var cave_sense: CaveSense
## Stalactites, stalagmites and crystals round the camera underground.
var cave_decor: CaveDecorLayer
## The edit log and its application to the terrain (see TerrainEdits).
var edits: TerrainEdits
## Food lying about (placeholder until Phase 6; the server decides).
var items: FoodItems
## Client only: dirt thrown out of fresh holes.
var debris: DigDebris
## Wing gust dust (null on a headless server).
var gust_fx: GustFx
var blood: BloodSpatter
## Client only: the animals this machine knows about.
var fauna_layer: FaunaLayer
## The castles near players and the camera (every machine).
var castle_layer: CastleLayer
var farm_layer: FarmLayer
## Puts the ancient trees into the voxels round the viewers (every machine).
var tree_layer: AncientTreeLayer
## The roads near the camera (machines that draw only).
var road_layer: RoadLayer
## The ground patches near this machine (PatchService: the server's, or a
## client's copy); null before the session starts them.
var patches: PatchField
## Where each species' nest is (from the seed; every machine works it out).
var nests: NestSites
## Where the wild dragons' lairs and the castles are (from the seed; made on
## first use with territories() and castle_sites()).
var _territories: Territories
var _castles: CastleSites
var _farms: FarmSites
var _roads: RoadNet
var _trees: AncientTreeSites

var _voxel_tool: VoxelTool


func _init(p_seed: int = 1) -> void:
	world_seed = p_seed
	if TestLevelShape.is_test_seed(world_seed):
		# The flat test level (docs/design/test_level.md).
		shape = TestLevelShape.new(world_seed)
		biomes = TestLevelShape.biomes()
	elif CaveLevelShape.is_cave_seed(world_seed):
		# A cave test level (docs/design/cave_level.md).
		shape = CaveLevelShape.new(world_seed)
		biomes = CaveLevelShape.biomes()
	else:
		shape = TerrainShape.new(world_seed)
		biomes = BiomeSet.load_content()
	weather = WeatherState.new(world_seed, ContentRegistry.all("weather"), clock.day_length)
	flora = FloraSet.load_content(biomes)
	fog = FogState.new(shape, biomes, flora, weather, storm, clock)
	nests = NestSites.new(shape, biomes)


func _ready() -> void:
	# Nothing in the world moves in physics ticks.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	terrain = VoxelLodTerrain.new()
	terrain.name = "Terrain"
	terrain.generator = TerrainGraphBuilder.build(shape)
	var mesher := VoxelMesherTransvoxel.new()
	# The default margin (0.02) snaps vertices near voxel corners, which
	# leaves tiny folded faces that show as dark dots in lines across the
	# ground. 0 removes them at no cost (docs/DECISIONS.md, terrain lines).
	mesher.edge_clamp_margin = 0.0
	terrain.mesher = mesher
	terrain.view_distance = view_distance
	terrain.lod_count = 7
	terrain.lod_distance = lod_distance
	terrain.mesh_block_size = 32
	terrain.generate_collisions = true
	# Collision only for the finest detail level (within lod_distance, 64 m
	# at medium quality, of a viewer): the only place a body may move
	# (`is_collision_ready` asks for that level). Building it for the next
	# level too was the worst stutter in flight (fix/movement-smoothness:
	# frames over 16.6 ms in a 60 s flythrough 57–170 → 13–19). Far aiming
	# uses the terrain's shape (AimRules.terrain_hit).
	terrain.collision_lod_count = 1
	# Edited blocks stay in memory while their area is unloaded (without
	# this they come back from the generator undug). Not a memory stream:
	# with one, full detail round a dug block was never built again after
	# a trip of a few hundred metres (docs/DECISIONS.md, Phase 10).
	terrain.full_load_mode_enabled = true
	if has_visuals():
		var material := ShaderMaterial.new()
		material.shader = TERRAIN_SHADER
		terrain.material = material
	add_child(terrain)
	edits = TerrainEdits.new(terrain)
	edits.name = "Edits"
	add_child(edits)
	tree_layer = AncientTreeLayer.new(ancient_trees(), terrain)
	tree_layer.name = "AncientTrees"
	add_child(tree_layer)
	edits.gate = tree_layer.is_ready_at
	castle_layer = CastleLayer.new(castle_sites(), has_visuals())
	castle_layer.name = "Castles"
	castle_layer.max_draw = view_distance
	castle_layer.range_scale = flora_scale
	add_child(castle_layer)
	farm_layer = FarmLayer.new(farm_sites(), shape, has_visuals())
	farm_layer.name = "Farms"
	farm_layer.max_draw = view_distance
	farm_layer.range_scale = flora_scale
	add_child(farm_layer)
	items = FoodItems.new()
	items.name = "Items"
	add_child(items)
	if has_visuals():
		map = WorldMap.new(shape, biomes)
		map.trees = ancient_trees()
		map.woods = fog.woods
		map.name = "Map"
		add_child(map)
		_add_water()
		flora_layer = FloraLayer.new(shape, biomes, flora)
		flora_layer.set_range_scale(flora_scale)
		flora_layer.set_tree_distance(tree_distance)
		flora_layer.set_leaf_distance(leaf_distance)
		flora_layer.edit_log = edits.edit_log
		flora_layer.castles = castle_sites()
		flora_layer.trees = ancient_trees()
		flora_layer.farms = farm_sites()
		flora_layer.roads = road_net()
		edits.applied.connect(func(_i: int, op: DigOp, _live: bool) -> void: flora_layer.on_edit(op))
		road_layer = RoadLayer.new(road_net(), shape, edits.edit_log)
		road_layer.name = "Roads"
		road_layer.max_draw = view_distance
		road_layer.range_scale = flora_scale
		edits.applied.connect(func(_i: int, op: DigOp, _live: bool) -> void: road_layer.on_edit(op))
		add_child(road_layer)
		flora_layer.name = "Flora"
		add_child(flora_layer)
		cave_decor = CaveDecorLayer.new(shape, world_seed, ContentRegistry.all("cave_decor"), edits.edit_log)
		cave_decor.name = "CaveDecor"
		edits.applied.connect(func(_i: int, op: DigOp, _live: bool) -> void: cave_decor.on_edit(op))
		add_child(cave_decor)
		grass_layer = GrassLayer.new(shape, biomes)
		grass_layer.set_range_scale(flora_scale)
		grass_layer.map.edit_log = edits.edit_log
		grass_layer.map.castles = castle_sites()
		grass_layer.map.trees = ancient_trees()
		grass_layer.map.farms = farm_sites()
		grass_layer.map.roads = road_net()
		edits.applied.connect(func(_i: int, op: DigOp, _live: bool) -> void: grass_layer.map.on_edit(op))
		grass_layer.name = "Grass"
		add_child(grass_layer)
		if Cmdline.user_args().has("nograss"):
			grass_layer.set_enabled(false)  # measuring without it
		fauna_layer = FaunaLayer.new()
		fauna_layer.name = "Fauna"
		add_child(fauna_layer)
		debris = DigDebris.new(self)
		debris.name = "Debris"
		add_child(debris)
		gust_fx = GustFx.new(self)
		gust_fx.name = "GustFx"
		add_child(gust_fx)
		blood = BloodSpatter.new()
		blood.name = "Blood"
		add_child(blood)
		_add_nests()
		sky = SkyRig.new(clock, shadows)
		sky.name = "Sky"
		add_child(sky)
		cloud_layer = CloudLayer.new(CloudField.new(world_seed, ContentRegistry.all("clouds")), sky, clock)
		cloud_layer.name = "Clouds"
		cloud_layer.shadows = shadows
		cloud_layer.weather = weather
		cloud_layer.storm = storm
		add_child(cloud_layer)
		weather_layer = WeatherLayer.new(self)
		weather_layer.name = "Weather"
		add_child(weather_layer)
		forest_fog = ForestFog.new(self)
		forest_fog.name = "ForestFog"
		add_child(forest_fog)
		if Cmdline.user_args().has("noclouds"):
			cloud_layer.set_enabled(false)  # measuring without them
	cave_sense = CaveSense.new(self)
	cave_sense.name = "CaveSense"
	add_child(cave_sense)


## The video options that belong to the world: view distance (terrain and
## plants), shadows and terrain detail. Before it is in the tree or live.
## A headless run (dedicated server) keeps its defaults.
func use_options(o: GameOptions) -> void:
	if not has_visuals():
		return
	view_distance = o.terrain_distance()
	shadows = o.shadows()
	lod_distance = o.lod_distance()
	flora_scale = o.view_distance
	tree_distance = o.tree_range()
	leaf_distance = o.leaf_distance
	if terrain == null:
		return
	terrain.view_distance = view_distance
	terrain.lod_distance = lod_distance
	for viewer: Node in get_tree().get_nodes_in_group(TerrainEdits.VIEWER_GROUP):
		(viewer as VoxelViewer).view_distance = view_distance
	if sky != null:
		sky.light.shadow_enabled = shadows
	if cloud_layer != null:
		cloud_layer.shadows = shadows
	if flora_layer != null:
		flora_layer.set_range_scale(flora_scale)
		flora_layer.set_tree_distance(tree_distance)
		flora_layer.set_leaf_distance(leaf_distance)
	if grass_layer != null:
		grass_layer.set_range_scale(flora_scale)
	if castle_layer != null:
		castle_layer.max_draw = view_distance
		castle_layer.range_scale = flora_scale
	if farm_layer != null:
		farm_layer.max_draw = view_distance
		farm_layer.range_scale = flora_scale
	if road_layer != null:
		road_layer.max_draw = view_distance
		road_layer.range_scale = flora_scale


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"world_focus", t)


func _do_process(delta: float) -> void:
	clock.advance(delta)
	fog.advance(delta)
	if _roads != null and _roads.is_routing():
		_roads.poll()
	if map == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var focus := cam.global_position
	var t := Time.get_ticks_usec()
	map.update_focus(focus)
	PerfStats.since(&"world_map", t)
	if flora_layer != null:
		t = Time.get_ticks_usec()
		flora_layer.update_focus(focus)
		PerfStats.since(&"flora", t)
	if grass_layer != null:
		grass_layer.update_focus(focus, delta)
	if cave_decor != null:
		t = Time.get_ticks_usec()
		cave_decor.update_focus(focus, delta)
		PerfStats.since(&"cave_decor", t)
	# Snap so the plane's vertices do not swim as the camera moves.
	water.position = Vector3(snappedf(focus.x, 64.0), TerrainShape.SEA_LEVEL, snappedf(focus.z, 64.0))


func _add_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(WATER_SIZE, WATER_SIZE)
	var material := ShaderMaterial.new()
	material.shader = WATER_SHADER
	# Under the forest fog, which is under everything else see-through.
	material.render_priority = -2
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


## One nest model for every species that has a nest site.
func _add_nests() -> void:
	var parent := Node3D.new()
	parent.name = "Nests"
	add_child(parent)
	for def: DragonDef in ContentRegistry.all("dragons"):
		var p := nests.ground_of(def)
		if p == Vector3.INF:
			continue
		var model := NestModel.new(def, shape.height_at)
		model.name = "Nest_%s" % def.id
		model.position = p
		parent.add_child(model)


## False on a headless (dedicated server) run: skip everything that only draws.
static func has_visuals() -> bool:
	return DisplayServer.get_name() != "headless"


func biome_at(x: float, z: float) -> BiomeDef:
	return biomes.biome_at(shape, x, z)


## All plants and rocks in the 64 m cell containing (x, z); see FloraScatter.
## Includes plants over dug holes (they are not drawn).
func flora_in_cell_at(x: float, z: float) -> Dictionary:
	var cell := FloraScatter.cell_of(x, z)
	return FloraScatter.scatter(shape, biomes, flora, flora.all(), cell, FloraScatter.castles_for(castle_sites(), cell),
			FloraScatter.farms_for(farm_sites(), cell), FloraScatter.roads_for(road_net(), cell, true),
			FloraScatter.trees_for(ancient_trees(), cell))


## Makes terrain load around `node`. The server needs one (with collisions) at
## every player and wherever AI must collide or dig.
func add_viewer(node: Node3D, collisions: bool = true) -> VoxelViewer:
	var viewer := VoxelViewer.new()
	viewer.view_distance = view_distance
	viewer.requires_collisions = collisions
	viewer.requires_visuals = has_visuals()
	viewer.add_to_group(TerrainEdits.VIEWER_GROUP)
	node.add_child(viewer)
	return viewer


## Height of the loaded, collidable ground at (x, z), including digging and
## caves open to the sky. NAN until full-detail terrain is loaded there.
func loaded_ground_height(x: float, z: float) -> float:
	var h := shape.height_at(x, z)
	if not terrain.is_area_meshed(AABB(Vector3(x - 2.0, h - 6.0, z - 2.0), Vector3(4.0, 12.0, 4.0)), 0):
		return NAN
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 2000.0, z), Vector3(x, -2000.0, z), terrain.collision_layer)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var pos: Vector3 = hit["position"]
	return pos.y


## Height of the first loaded ground straight below `from` (within
## `max_drop` m), or NAN. Works inside caves and tunnels.
func ground_below(from: Vector3, max_drop: float = 20.0) -> float:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * max_drop, terrain.collision_layer)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


## True when full-detail terrain around `pos` is loaded, so bodies there have
## ground to stand on (its collision shape follows a few physics ticks later)
## and no edits wait to be applied there.
func is_collision_ready(pos: Vector3) -> bool:
	return terrain.is_area_meshed(AABB(pos - Vector3(4.0, 6.0, 4.0), Vector3(8.0, 12.0, 8.0)), 0) \
			and not edits.edit_log.has_pending_near(pos, 8.0)


## True when voxels in the box around `center` are loaded and can be read or edited.
func is_area_loaded(center: Vector3, half_size: float) -> bool:
	var box := AABB(center - Vector3.ONE * half_size, Vector3.ONE * half_size * 2.0)
	return voxel_tool().is_area_editable(box)


## Terrain value at any position, loaded or not, worked out from the
## formula and the edit log (negative = solid). Matches the voxels within
## their rounding. The server's checks use this: `VoxelLodTerrain` loads
## full detail round one viewer only, so a server cannot keep voxels loaded
## round every player (see docs/design/vitals.md, "Server terrain").
func terrain_sdf(pos: Vector3) -> float:
	return edits.edit_log.carve(pos, minf(shape.sdf_at(pos.x, pos.y, pos.z), ancient_trees().sdf(pos)))


## Raw voxel value at a loaded position: negative = solid, positive = air.
func voxel_sdf(pos: Vector3) -> float:
	return voxel_tool().get_voxel_f(Vector3i(pos.floor()))


## Shared tool for reading voxels (SDF channel).
func voxel_tool() -> VoxelTool:
	if _voxel_tool == null:
		_voxel_tool = terrain.get_voxel_tool()
		_voxel_tool.channel = VoxelBuffer.CHANNEL_SDF
	return _voxel_tool


## The wild dragons' territories of this world (made on first use; every
## machine can work them out).
func territories() -> Territories:
	if _territories == null:
		var species: Array[DragonDef] = []
		for def: DragonDef in ContentRegistry.all("dragons"):
			species.append(def)
		_territories = Territories.new(shape, biomes, species, nest_points(), GrowthRules.stages())
	return _territories


## Where the human castles stand (made on first use; every machine works
## them out, clear of the nests and lairs).
func castle_sites() -> CastleSites:
	if _castles == null:
		_castles = CastleSites.new(shape, biomes, nest_points(), territories())
	return _castles


## Where the ancient trees stand (made on first use; every machine works
## them out, clear of the castles, nests and lairs). Part of the terrain:
## `terrain_sdf` includes them.
func ancient_trees() -> AncientTreeSites:
	if _trees == null:
		_trees = AncientTreeSites.new(shape, biomes, castle_sites(), nest_points())
	return _trees


## The farms round the castles (worked out per castle on first ask).
func farm_sites() -> FarmSites:
	if _farms == null:
		_farms = FarmSites.new(castle_sites())
	return _farms


## The roads between castles and to their farms (worked out on first ask).
func road_net() -> RoadNet:
	if _roads == null:
		_roads = RoadNet.new(farm_sites())
		_roads.trees = ancient_trees()
	return _roads


func _exit_tree() -> void:
	if _roads != null:
		_roads.wait_all()


## Every species' nest (x, z) that has a site.
func nest_points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for def: DragonDef in ContentRegistry.all("dragons"):
		var site := nests.site_of(def)
		if site != Vector2.INF:
			out.append(site)
	return out
