class_name AncientTreeLayer
extends Node
## Puts the ancient trees into the voxel terrain round every terrain viewer
## (every machine: the server needs them solid round its players too): one
## `VoxelModifierMesh` (add) per tree, from its kind's baked shape
## (AncientTreeGrids), as a child of the terrain. A tree comes in when a
## viewer is within its view distance plus the tree's reach and goes out
## SLACK past that. Digs near a tree wait until it is in (`is_ready_at`), so
## they cut the tree rather than being covered by it.
## See docs/design/ancient_trees.md, decision 1.

## How often the viewers are checked (s).
const INTERVAL := 0.5
## Kept this far past its range before it is taken out (m).
const SLACK := 600.0
## Digs wait for a tree whose reach comes within this of them (m): a voxel
## block holding part of the tree may be edited from that far.
const DIG_MARGIN := 40.0

var sites: AncientTreeSites
var terrain: VoxelLodTerrain
var grids: AncientTreeGrids

## Site id -> VoxelModifierMesh.
var _in := {}
var _wait := 0.0


func _init(p_sites: AncientTreeSites, p_terrain: VoxelLodTerrain) -> void:
	sites = p_sites
	terrain = p_terrain


func _ready() -> void:
	grids = AncientTreeGrids.new()
	grids.name = "Grids"
	add_child(grids)
	grids.grid_ready.connect(func(_id: StringName) -> void: _wait = 0.0)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = INTERVAL
	var t := Time.get_ticks_usec()
	var viewers: Array = []
	for viewer: Node in get_tree().get_nodes_in_group(TerrainEdits.VIEWER_GROUP):
		if viewer is VoxelViewer and viewer.is_inside_tree():
			viewers.append([(viewer as Node3D).global_position, float((viewer as VoxelViewer).view_distance)])
	update(viewers)
	PerfStats.since(&"ancient_trees", t)


## Brings trees in and out for these viewers: [position, view distance] each.
func update(viewers: Array) -> void:
	var kept := {}
	for v: Array in viewers:
		var at: Vector3 = v[0]
		var range: float = v[1] + sites.max_reach
		for s in sites.near(at, range + SLACK):
			kept[s.id] = true
			if s.flat_distance(at) <= range:
				bring_in(s)
	for id: StringName in _in.keys():
		if not kept.has(id):
			(_in[id] as Node).queue_free()
			_in.erase(id)


## Puts the tree into the voxels now, if its kind is baked (else starts the
## bake; a later update puts it in). Returns whether it is in.
func bring_in(s: AncientTreeSite) -> bool:
	if _in.has(s.id):
		return true
	var sdf := grids.get_sdf(s.shape)
	if sdf == null:
		return false
	var m := VoxelModifierMesh.new()
	m.name = String(s.id)
	m.mesh_sdf = sdf
	m.operation = VoxelModifier.OPERATION_ADD
	m.position = s.foot
	m.rotation = Vector3(0.0, s.yaw, 0.0)
	terrain.add_child(m)
	_in[s.id] = m
	return true


func is_in(id: StringName) -> bool:
	return _in.has(id)


func count_in() -> int:
	return _in.size()


## Whether every tree whose body may reach near `pos` is in the voxels
## (asks for any that is not). TerrainEdits holds digs until it is.
func is_ready_at(pos: Vector3) -> bool:
	var ready := true
	for s in sites.near(pos, sites.max_reach + DIG_MARGIN):
		if s.flat_distance(pos) <= s.shape.reach + DIG_MARGIN and not bring_in(s):
			ready = false
	return ready
