class_name RoadLayer
extends Node3D
## Draws the roads near the camera (machines that draw only; roads have no
## collision): asks the road net (RoadNet) for the roads that may pass
## within draw range, has them routed on workers, and keeps a RoadView per
## routed road with its ribbon pieces in range. See docs/design/farms.md.

## Pieces drawn within this of the camera at view distance 1 (m), at most
## the terrain's view distance. Roads are flat: far off they are a line.
const DRAW_RANGE := 800.0
## Pieces are freed this much past their range (m).
const SLACK := 100.0
## How often the ranges are checked (s).
const INTERVAL := 0.25
## The roads near the camera are asked for again once it has moved this far (m).
const REQUERY := 64.0
## Pieces built a frame while some in range are missing, nearest first
## (each ~0.7 ms).
const BUILDS := 1

var net: RoadNet
var shape: TerrainShape
## Steps over dug ground are left out (null: none).
var edit_log: EditLog
## The view distance option, as a ratio.
var range_scale := 1.0
## The terrain's view distance (m).
var max_draw := 2048.0

var material: StandardMaterial3D
var _views := {}  # road id -> RoadView
var _roads: Array[RoadEdge] = []
var _queried_at := Vector3.INF
var _queried_range := 0.0
var _wait := 0.0
## [[distance, RoadView, piece index], ...] in range and not built,
## nearest last (popped first).
var _missing: Array = []


func _init(p_net: RoadNet, p_shape: TerrainShape, p_edit_log: EditLog = null) -> void:
	net = p_net
	shape = p_shape
	edit_log = p_edit_log
	material = RoadMeshes.make_material()


func draw_range() -> float:
	return minf(DRAW_RANGE * range_scale, max_draw)


func _process(delta: float) -> void:
	_wait -= delta
	var t := Time.get_ticks_usec()
	if _wait > 0.0:
		if not _missing.is_empty():
			build_missing(BUILDS)
			PerfStats.since(&"roads", t)
		return
	_wait = INTERVAL
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	update(cam.global_position)
	PerfStats.since(&"roads", t)


## Asks for the roads near `eye`, has them routed, builds the pieces in
## range, nearest first (`budget` of them now, -1: all; the rest one a
## frame), and frees the rest. Routed roads come in through `RoadNet.poll`
## (World calls it each frame).
func update(eye: Vector3, budget: int = BUILDS) -> void:
	var draw := draw_range()
	var flat := Vector2(eye.x - _queried_at.x, eye.z - _queried_at.z).length() if _queried_at != Vector3.INF else INF
	if flat > REQUERY or not is_equal_approx(draw, _queried_range):
		var reach := draw + SLACK + REQUERY
		_roads = net.candidates(Rect2(eye.x - reach, eye.z - reach, reach * 2.0, reach * 2.0))
		_queried_at = eye
		_queried_range = draw
	var kept := {}
	_missing = []
	for r in _roads:
		if not r.routed:
			net.request_route(r)
			continue
		if not r.has_way():
			continue
		var view: RoadView = _views.get(r.id)
		if view == null:
			if not _is_near(r, eye, draw):
				continue
			view = RoadView.new(r, shape, edit_log, material)
			add_child(view)
			_views[r.id] = view
		for m: Array in view.update(eye, draw, SLACK):
			_missing.append([m[0], view, m[1]])
		if view.built_count() > 0 or view.is_within(eye, draw + SLACK):
			kept[r.id] = true
	for id: StringName in _views.keys():
		if not kept.has(id):
			(_views[id] as RoadView).queue_free()
			_views.erase(id)
	_missing.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	build_missing(budget)


## Builds up to `count` (-1: all) of the missing pieces, nearest first.
func build_missing(count: int) -> void:
	while count != 0 and not _missing.is_empty():
		var m: Array = _missing.pop_back()
		var view: RoadView = m[1]
		if is_instance_valid(view) and not view.is_queued_for_deletion():
			view.build(m[2])
			count -= 1


## Rebuilds the pieces a dig op reaches (their ground may now be gone).
func on_edit(op: DigOp) -> void:
	for id: StringName in _views:
		(_views[id] as RoadView).on_edit(op)


func view_of(id: StringName) -> RoadView:
	return _views.get(id)


func view_count() -> int:
	return _views.size()


## Pieces drawn over every road.
func piece_count() -> int:
	var n := 0
	for id: StringName in _views:
		n += (_views[id] as RoadView).drawn_count()
	return n


## Whether every road near the camera is routed and its pieces in range
## are built.
func is_settled() -> bool:
	if not _missing.is_empty():
		return false
	for r in _roads:
		if not r.routed:
			return false
	return true


static func _is_near(r: RoadEdge, eye: Vector3, reach: float) -> bool:
	return RoadNet.distance_to(r, eye) <= reach + r.width()
