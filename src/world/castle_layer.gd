class_name CastleLayer
extends Node3D
## Keeps the castles near the action in the scene (every machine): a castle
## is made solid within COLLIDE_RANGE of any terrain viewer (players, AI
## that collides) and drawn within the draw range of the camera (machines
## that draw). Freed beyond, with some slack. See docs/design/castles.md.

## Solid within this of a terrain viewer (m).
const COLLIDE_RANGE := 500.0
## Drawn within this of the camera at view distance 1 (m), at most the
## terrain's view distance.
const DRAW_RANGE := 1800.0
## Kept this much past its range before it is freed (m).
const SLACK := 200.0
## How often the ranges are checked (s).
const INTERVAL := 0.25
## `ensure` keeps a castle this long (s).
const PIN := 5.0

var sites: CastleSites
## The view distance option, as a ratio.
var range_scale := 1.0
## The terrain's view distance (m); castles are not drawn past it.
var max_draw := 2048.0
## Whether this machine draws (false on a headless server).
var draws := true

var _views := {}  # site id -> CastleView
var _pinned := {}  # site id -> ticks msec until which `ensure` keeps it
var _wait := 0.0


func _init(p_sites: CastleSites, p_draws: bool) -> void:
	sites = p_sites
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
	PerfStats.since(&"castles", t)


## Makes, shows, hides and frees castles for these points: `solid` need
## collision near them, `eye` (INF: none) draws.
func update(solid: Array[Vector3], eye: Vector3) -> void:
	var wanted := wanted_views(sites, solid, eye, COLLIDE_RANGE, draw_range(), 0.0)
	var kept := wanted_views(sites, solid, eye, COLLIDE_RANGE, draw_range(), SLACK)
	for id: StringName in _views.keys():
		if not kept.has(id) and Time.get_ticks_msec() >= int(_pinned.get(id, 0)):
			_pinned.erase(id)
			(_views[id] as CastleView).queue_free()
			_views.erase(id)
	for id: StringName in wanted:
		var view: CastleView = _views.get(id)
		if view == null:
			view = CastleView.new(sites.by_id(id))
			add_child(view)
			_views[id] = view
	for id: StringName in _views:
		var drawn: bool = wanted.get(id, kept.get(id, false))
		var view: CastleView = _views[id]
		view.set_broken(view.site.broken)
		view.set_drawn(drawn)


## The castles wanted near these points: site id -> whether drawn. Within
## `collide` (+ `slack`) of a `solid` point or `draw` (+ `slack`) of `eye`.
static func wanted_views(p_sites: CastleSites, solid: Array[Vector3], eye: Vector3, collide: float, draw: float, slack: float) -> Dictionary:
	var out := {}
	if eye != Vector3.INF and draw > 0.0:
		for s in p_sites.near(eye, draw + slack):
			out[s.id] = true
	for p in solid:
		for s in p_sites.near(p, collide + slack):
			if not out.has(s.id):
				out[s.id] = false
	return out


## Makes a castle solid now, e.g. before a teleport onto it, and keeps it
## for PIN seconds whatever the ranges (a client's teleport takes a round
## trip). Then it is freed again when nothing is near.
func ensure(id: StringName) -> CastleView:
	var view: CastleView = _views.get(id)
	if view == null:
		var site := sites.by_id(id)
		if site == null:
			return null
		view = CastleView.new(site)
		add_child(view)
		_views[id] = view
	_pinned[id] = Time.get_ticks_msec() + int(PIN * 1000.0)
	return view


## The castle node of a site, or null when it is not in the scene.
func view_of(id: StringName) -> CastleView:
	return _views.get(id)


func view_count() -> int:
	return _views.size()
