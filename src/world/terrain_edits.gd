class_name TerrainEdits
extends Node
## Applies the world's edit log to the voxel terrain. Ops are applied only
## where the terrain is loaded; the rest wait (pending) and are applied when
## a viewer comes near, a little per physics tick. Since Phase 10 the
## terrain runs in full load mode: every area can be edited at any time, so
## live ops apply at once wherever they are, edited blocks stay in memory,
## and only ops read from a log or save wait for a viewer.
## See docs/design/digging.md.

## An op changed the terrain here. `live`: it just happened (dig feedback),
## rather than being replayed from a log or save.
signal applied(index: int, op: DigOp, live: bool)

## Viewers (VoxelViewer nodes) are in this group; pending ops near them are applied.
const VIEWER_GROUP := &"terrain_viewers"
## Time per physics tick spent applying pending ops (one op ~0.2 ms).
const BUDGET_USEC := 1500
## Cells (64 m) round each viewer searched for pending ops.
const SEARCH_CELLS := 3

var edit_log := EditLog.new()
var applied_count := 0
## Optional: (op centre) -> bool; an op waits while it is false (ancient
## trees not yet in the voxels near it: AncientTreeLayer.is_ready_at).
var gate := Callable()

var _terrain: VoxelLodTerrain
var _tool: VoxelTool


func _init(p_terrain: VoxelLodTerrain = null) -> void:
	_terrain = p_terrain


func _ready() -> void:
	_tool = _terrain.get_voxel_tool()
	_tool.channel = VoxelBuffer.CHANNEL_SDF
	_tool.mode = VoxelTool.MODE_REMOVE


## Appends an op to the log and applies it now if its area is loaded.
## Returns its index.
func add(op: DigOp, live: bool) -> int:
	var index := edit_log.add(op)
	_try_apply(index, live)
	return index


## Appends ops from a log or save; they are applied as their areas load.
func add_many(ops: Array[DigOp]) -> void:
	for op in ops:
		edit_log.add(op)


func _physics_process(_delta: float) -> void:
	if edit_log.pending_count == 0:
		return
	var start := Time.get_ticks_usec()
	for viewer: Node in get_tree().get_nodes_in_group(VIEWER_GROUP):
		var p := (viewer as Node3D).global_position
		var home := EditLog.cell_of(p.x, p.z)
		for dx in range(-SEARCH_CELLS, SEARCH_CELLS + 1):
			for dz in range(-SEARCH_CELLS, SEARCH_CELLS + 1):
				for index: int in edit_log.pending_in(home + Vector2i(dx, dz)):
					_try_apply(index, false)
					if Time.get_ticks_usec() - start > BUDGET_USEC:
						return


func _try_apply(index: int, live: bool) -> bool:
	var op := edit_log.ops[index]
	if not _tool.is_area_editable(op.bounds()):
		return false
	if gate.is_valid() and not gate.call(op.center):
		return false
	match op.kind:
		DigOp.Kind.REMOVE_SPHERE:
			_tool.do_sphere(op.center, op.radius)
	edit_log.mark_applied(index)
	applied_count += 1
	applied.emit(index, op, live)
	return true


func describe() -> String:
	return "%d edits, %d applied here, %d waiting for their area to load" % [edit_log.size(), applied_count, edit_log.pending_count]
