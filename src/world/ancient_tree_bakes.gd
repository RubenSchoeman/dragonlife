class_name AncientTreeBakes
extends Node
## The baked voxel shape (`VoxelMeshSDF`) of each kind of ancient tree. A
## bake takes seconds (docs/DECISIONS.md, Phase 30), so the first ask starts
## it in the background and `get_sdf` returns null until it is done; done
## bakes are saved under CACHE_DIR, keyed by the kind's numbers and
## AncientTreeShape.VERSION, and loaded from there next time.
## See docs/design/ancient_trees.md, decision 6.

signal baked(def_id: StringName)

const CACHE_DIR := "user://cache/ancient_trees"
## Cells along the longest side of the baked box (~1 m match at 128).
const CELLS := 128

## Def id -> VoxelMeshSDF, done.
var _done := {}
## Def id -> VoxelMeshSDF, baking.
var _baking := {}
## Whether to read and write the cache (tests turn it off).
var use_cache := true


## The kind's baked shape, or null while it bakes (the first ask starts it).
func get_sdf(shape: AncientTreeShape) -> VoxelMeshSDF:
	var id := shape.def.id
	if _done.has(id):
		return _done[id]
	if not _baking.has(id):
		_start(shape)
	return _done.get(id)


func is_baking() -> bool:
	return not _baking.is_empty()


## File the kind's bake is cached in.
static func cache_path(def: AncientTreeDef) -> String:
	return "%s/%s_%s.res" % [CACHE_DIR, def.id, key_of(def)]


## Changes with any of the kind's numbers, the shape code's VERSION and CELLS.
static func key_of(def: AncientTreeDef) -> String:
	var values := [AncientTreeShape.VERSION, CELLS]
	for p: Dictionary in def.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			values.append(def.get(p.name))
	return "%08x" % (str(values).hash() & 0xffffffff)


func _start(shape: AncientTreeShape) -> void:
	var def := shape.def
	if use_cache and FileAccess.file_exists(cache_path(def)):
		var cached := ResourceLoader.load(cache_path(def), "", ResourceLoader.CACHE_MODE_IGNORE) as VoxelMeshSDF
		if cached != null and cached.is_baked():
			_done[def.id] = cached
			baked.emit(def.id)
			return
	var sdf := VoxelMeshSDF.new()
	sdf.mesh = AncientTreeMesh.build(shape)
	sdf.cell_count = CELLS
	sdf.bake_mode = VoxelMeshSDF.BAKE_MODE_ACCURATE_PARTITIONED
	sdf.boundary_sign_fix_enabled = true
	_baking[def.id] = sdf
	var started := Time.get_ticks_msec()
	sdf.baked.connect(func() -> void:
		_baking.erase(def.id)
		_done[def.id] = sdf
		print("[trees] baked %s in %d ms" % [def.id, Time.get_ticks_msec() - started])
		if use_cache:
			DirAccess.make_dir_recursive_absolute(CACHE_DIR)
			ResourceSaver.save(sdf, cache_path(def))
		baked.emit(def.id), CONNECT_ONE_SHOT)
	sdf.bake_async(get_tree())
