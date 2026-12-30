class_name AncientTreeGrids
extends Node
## The voxel shape (`VoxelMeshSDF`) of each kind of ancient tree, from
## `AncientTreeShape.fill_grid` (no mesh bake). A fill takes a second or so,
## so the first ask starts it on a worker thread and `get_sdf` returns null
## until it is done; done grids are saved under CACHE_DIR (compressed), keyed
## by the kind's numbers and AncientTreeShape.VERSION, and read from there
## next time (on the worker too). See docs/design/ancient_trees.md, "Phase 30b".

signal grid_ready(def_id: StringName)

const CACHE_DIR := "user://cache/ancient_trees"

## Def id -> VoxelMeshSDF, done.
var _done := {}
## Def id -> [task id, result Dictionary (filled by the worker), started msec].
var _jobs := {}
## Whether to read and write the cache (tests turn it off).
var use_cache := true


## The kind's voxel shape, or null while its grid is made (the first ask
## starts it).
func get_sdf(shape: AncientTreeShape) -> VoxelMeshSDF:
	var id := shape.def.id
	if _done.has(id):
		return _done[id]
	if not _jobs.has(id):
		_start(shape)
	return null


func is_busy() -> bool:
	return not _jobs.is_empty()


## File the kind's grid is cached in.
static func cache_path(def: AncientTreeDef) -> String:
	return "%s/%s_%s.grid" % [CACHE_DIR, def.id, key_of(def)]


## Changes with any of the kind's numbers, the shape's VERSION and CELL.
static func key_of(def: AncientTreeDef) -> String:
	var values := [AncientTreeShape.VERSION, AncientTreeShape.CELL]
	for p: Dictionary in def.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			values.append(def.get(p.name))
	return "%08x" % (str(values).hash() & 0xffffffff)


## The kind's grid: from the cache when there, else filled (and saved).
## Runs on a worker thread.
static func make_grid(shape: AncientTreeShape, cached: bool) -> Dictionary:
	var path := cache_path(shape.def)
	if cached and FileAccess.file_exists(path):
		var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		if f != null:
			var grid: Variant = f.get_var()
			if grid is Dictionary and (grid as Dictionary).has("sdf_f32"):
				return grid
	var grid := shape.fill_grid()
	if cached:
		DirAccess.make_dir_recursive_absolute(CACHE_DIR)
		# Write aside, then rename: games running side by side (tools/check.sh
		# -j) share this cache and must never read a half-written file.
		var tmp := "%s.%d.tmp" % [path, OS.get_process_id()]
		var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
		if f != null:
			f.store_var(grid)
			f.close()
			DirAccess.rename_absolute(tmp, path)
	return grid


## A `VoxelMeshSDF` holding `grid`.
static func to_sdf(grid: Dictionary) -> VoxelMeshSDF:
	var sdf := VoxelMeshSDF.new()
	sdf._set_data(grid)
	return sdf


func _start(shape: AncientTreeShape) -> void:
	var out := {}
	var cached := use_cache
	var task := WorkerThreadPool.add_task(func() -> void: out["grid"] = make_grid(shape, cached), false, "ancient tree grid")
	_jobs[shape.def.id] = [task, out, Time.get_ticks_msec()]


func _process(_delta: float) -> void:
	if _jobs.is_empty():
		return
	for id: StringName in _jobs.keys():
		var job: Array = _jobs[id]
		if not WorkerThreadPool.is_task_completed(job[0]):
			continue
		WorkerThreadPool.wait_for_task_completion(job[0])
		_jobs.erase(id)
		var grid: Dictionary = (job[1] as Dictionary).get("grid", {})
		if grid.is_empty():
			continue
		_done[id] = to_sdf(grid)
		print("[trees] grid %s ready in %d ms" % [id, Time.get_ticks_msec() - int(job[2])])
		grid_ready.emit(id)


func _exit_tree() -> void:
	for job: Array in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job[0])
	_jobs.clear()
