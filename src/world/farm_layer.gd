class_name FarmLayer
extends Node3D
## Keeps the farms near the action in the scene (every machine), as
## CastleLayer keeps castles: solid within COLLIDE_RANGE of any terrain
## viewer that needs collisions, drawn within the draw range of the camera
## (machines that draw), freed beyond with some slack. See docs/design/farms.md.

## Solid within this of a terrain viewer (m).
const COLLIDE_RANGE := 400.0
## Drawn within this of the camera at view distance 1 (m), at most the
## terrain's view distance. Farms are small: nearer than castles.
const DRAW_RANGE := 1200.0
## Kept this much past its range before it is freed (m).
const SLACK := 150.0
## How often the ranges are checked (s).
const INTERVAL := 0.25
## `ensure` keeps a farm this long (s).
const PIN := 5.0

var sites: FarmSites
## The terrain shape the plots are draped on (null: no plots drawn).
var shape: TerrainShape
## The view distance option, as a ratio.
var range_scale := 1.0
## The terrain's view distance (m).
var max_draw := 2048.0
## Whether this machine draws (false on a headless server).
var draws := true
## The plot states a drawn farm's fields show: fields.call(site) ->
## Array[PlotState] (Session: the server's FarmWork, or a client's record or
## work-out). Not set: no plants drawn.
var fields: Callable

var _views := {}  # farm id -> FarmView
var _pinned := {}  # farm id -> ticks msec until which `ensure` keeps it
var _wait := 0.0


func _init(p_sites: FarmSites, p_shape: TerrainShape, p_draws: bool) -> void:
	sites = p_sites
	shape = p_shape
	draws = p_draws


func draw_range() -> float:
	return minf(DRAW_RANGE * range_scale, max_draw)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = INTERVAL
	var t := Time.get_ticks_usec()
	var solid: Array[Vector3] = []
	for viewer: Node in get_tree().get_nodes_in_group(TerrainEdits.VIEWER_GROUP):
		if viewer is Node3D and (viewer as VoxelViewer).requires_collisions:
			solid.append((viewer as Node3D).global_position)
	var eye := Vector3.INF
	if draws:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			eye = cam.global_position
	update(solid, eye)
	PerfStats.since(&"farms", t)


## Makes, shows, hides and frees farms for these points: `solid` need
## collision near them, `eye` (INF: none) draws.
func update(solid: Array[Vector3], eye: Vector3) -> void:
	var wanted := wanted_views(sites, solid, eye, COLLIDE_RANGE, draw_range(), 0.0)
	var kept := wanted_views(sites, solid, eye, COLLIDE_RANGE, draw_range(), SLACK)
	for id: StringName in _views.keys():
		if not kept.has(id) and Time.get_ticks_msec() >= int(_pinned.get(id, 0)):
			_pinned.erase(id)
			(_views[id] as FarmView).queue_free()
			_views.erase(id)
	for id: StringName in wanted:
		if not _views.has(id):
			_make(sites.by_id(id))
	for id: StringName in _views:
		var view := _views[id] as FarmView
		view.set_drawn(draws and wanted.get(id, kept.get(id, false)))
		if view.fields != null and view.is_drawn() and fields.is_valid():
			view.fields.show_states(fields.call(view.site))


## The farms wanted near these points: farm id -> whether drawn. Within
## `collide` (+ `slack`) of a `solid` point or `draw` (+ `slack`) of `eye`.
static func wanted_views(p_sites: FarmSites, solid: Array[Vector3], eye: Vector3, collide: float, draw: float, slack: float) -> Dictionary:
	var out := {}
	if eye != Vector3.INF and draw > 0.0:
		for f in p_sites.near(eye, draw + slack):
			out[f.id] = true
	for p in solid:
		for f in p_sites.near(p, collide + slack):
			if not out.has(f.id):
				out[f.id] = false
	return out


## Makes a farm solid now (before a teleport onto it) and keeps it PIN s.
func ensure(id: StringName) -> FarmView:
	var view: FarmView = _views.get(id)
	if view == null:
		view = _make(sites.by_id(id))
		if view == null:
			return null
	_pinned[id] = Time.get_ticks_msec() + int(PIN * 1000.0)
	return view


## The farm node of a site, or null when it is not in the scene.
func view_of(id: StringName) -> FarmView:
	return _views.get(id)


func view_count() -> int:
	return _views.size()


func _make(site: FarmSite) -> FarmView:
	if site == null or site.def == null:
		return null
	var plots: Array[FarmPlot] = []
	if draws:
		plots = sites.plots_of(site)
	var view := FarmView.new(site, plots, shape)
	add_child(view)
	_views[site.id] = view
	return view
