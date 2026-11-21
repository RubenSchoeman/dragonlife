class_name RoadView
extends Node3D
## One routed road in the scene (machines that draw): its ribbon pieces
## (RoadMeshes) within draw range of the camera, freed past it. Pieces over
## ground dug since they were built are rebuilt (`on_edit`). Made and freed
## by RoadLayer. Only a look: roads have no collision. See
## docs/design/farms.md.

var edge: RoadEdge
var pts := PackedVector2Array()
var shape: TerrainShape
var edit_log: EditLog
var material: Material
var _bounds: Array[Rect2] = []
## piece index -> MeshInstance3D (null: built, but all of it dug away).
var _pieces := {}


func _init(p_edge: RoadEdge, p_shape: TerrainShape, p_edit_log: EditLog, p_material: Material) -> void:
	edge = p_edge
	shape = p_shape
	edit_log = p_edit_log
	material = p_material
	name = "Road_%s" % String(edge.id).replace("/", "_").replace("|", "-")
	pts = RoadMeshes.samples(edge.drawn_line())
	var margin := edge.width() * 0.5 + RoadMeshes.VERGE
	for i in RoadMeshes.piece_count(pts.size()):
		_bounds.append(RoadMeshes.piece_bounds(pts, i, margin))


func piece_count() -> int:
	return _bounds.size()


## Pieces now built (drawn or dug away).
func built_count() -> int:
	return _pieces.size()


## Pieces now drawn (built and not all dug away).
func drawn_count() -> int:
	var n := 0
	for i: int in _pieces:
		if _pieces[i] != null:
			n += 1
	return n


func piece_node(i: int) -> MeshInstance3D:
	return _pieces.get(i)


## Frees the pieces past `draw + slack` of `eye` (x, z) and gives those
## within `draw` not yet built: [[distance, piece index], ...].
func update(eye: Vector3, draw: float, slack: float) -> Array:
	var at := Vector2(eye.x, eye.z)
	var missing := []
	for i in _bounds.size():
		var d := _distance(_bounds[i], at)
		if d <= draw:
			if not _pieces.has(i):
				missing.append([d, i])
		elif d > draw + slack and _pieces.has(i):
			_free(i)
	return missing


## Builds piece `i` unless it is built.
func build(i: int) -> void:
	if not _pieces.has(i):
		_build(i)


## Whether any piece is within `reach` of `eye`.
func is_within(eye: Vector3, reach: float) -> bool:
	var at := Vector2(eye.x, eye.z)
	for b in _bounds:
		if _distance(b, at) <= reach:
			return true
	return false


## Rebuilds the built pieces a dig op may reach.
func on_edit(op: DigOp) -> void:
	var at := Vector2(op.center.x, op.center.z)
	for i: int in _pieces.keys():
		if _bounds[i].grow(op.radius + RoadMeshes.DUG_MARGIN).has_point(at):
			_free(i)
			_build(i)


func _build(i: int) -> void:
	var first := pts[RoadMeshes.piece_range(pts.size(), i).x]
	var origin := Vector3(first.x, 0.0, first.y)
	var mesh := RoadMeshes.build(pts, i, edge.width(), RoadMeshes.color_of(edge), shape, origin, edit_log, material)
	if mesh == null:
		_pieces[i] = null
		return
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = origin
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_pieces[i] = node


func _free(i: int) -> void:
	var node: MeshInstance3D = _pieces[i]
	if node != null:
		node.queue_free()
	_pieces.erase(i)


static func _distance(box: Rect2, p: Vector2) -> float:
	var q := p.clamp(box.position, box.end)
	return p.distance_to(q)
