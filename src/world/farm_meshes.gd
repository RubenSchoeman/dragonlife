class_name FarmMeshes
extends RefCounted
## A farm's look and solid shape, built in code from its site, layout
## (FarmSite.layout()) and field plots, in the farm's own frame (FarmLayout):
## the earth terrace behind its dry-stone wall, the gate ramp, post-and-rail
## fences, the plastered, timber-cornered house and the wooden barn under
## gabled roofs, the well, and the field plots as ploughed soil draped on the
## terrain. Flat-shaded, vertex colours, one mesh per farm. Plain class (no
## scene tree). See docs/design/farms.md, "As built — Phase 23".

## The terrace reaches this far below the lowest ground under it (m).
const TERRACE_SINK := 1.0
## The gate ramp is this much wider (m) than the gate on each side.
const RAMP_EDGE := 0.3
## Roofs: rise as a part of the building's shorter side, overhang (m).
const ROOF_PITCH := 0.45
const EAVE := 0.4
## Timber corner posts of the house: side (m), standing out of the walls.
const CORNER := 0.3
## Fences: post side, rail thickness and height (m), posts at most this far
## apart (m), rails at these parts of the fence's height.
const POST := 0.16
const RAIL := Vector2(0.07, 0.12)
const POST_STEP := 2.0
const RAILS := [0.38, 0.82]
## Doors: house and barn (width, height in m), standing out of the wall (m).
const HOUSE_DOOR := Vector2(1.1, 2.0)
const BARN_DOOR := Vector2(3.0, 3.2)
const DOOR_OUT := 0.03
## The well's posts' height and its little roof's side (m).
const WELL_POSTS := 2.3
const WELL_ROOF := 2.9
## Plots: drawn this far over the ground (m), on a grid this many cells a
## side, the furrows run along local x.
const PLOT_LIFT := 0.08
const PLOT_GRID := 4
const WATER := Color(0.16, 0.24, 0.3)
const DOOR_WOOD := Color(0.3, 0.2, 0.12)


## The terrace: the whole yard from its top (y 0) down below the lowest
## ground.
static func terrace_box(site: FarmSite) -> AABB:
	var half := site.footprint * 0.5
	var depth := site.base - site.ground_low + TERRACE_SINK
	return AABB(Vector3(-half, -depth, -half), Vector3(site.footprint, depth, site.footprint))


## Every solid box: the terrace and each standing segment's boxes (a
## broken one's heap is not solid: a dragon walks into a burnt barn).
static func collision_boxes(site: FarmSite) -> Array[AABB]:
	var out: Array[AABB] = [terrace_box(site)]
	for seg in site.layout().segments:
		if not site.broken.has(seg.index):
			out.append_array(seg.boxes)
	return out


## Convex solids that are not boxes: the gate ramp and the house's and
## barn's roofs.
static func collision_hulls(site: FarmSite) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = [ramp_points(site)]
	var l := site.layout()
	for seg in [l.house, l.barn]:
		if seg != null and not site.broken.has(seg.index):
			out.append(roof_points(seg))
	return out


## The ramp down from the gate: a wedge of six points (two at the gate on the
## terrace top, two at its foot, two under the gate sunk into the ground).
static func ramp_points(site: FarmSite) -> PackedVector3Array:
	var size := site.ramp_size()
	var w := site.def.gate_width * 0.5 + RAMP_EDGE
	var z0 := -site.footprint * 0.5
	var z1 := z0 - size.x
	var low := -size.y - TERRACE_SINK
	return PackedVector3Array([Vector3(w, 0.0, z0), Vector3(-w, 0.0, z0),
			Vector3(w, -size.y, z1), Vector3(-w, -size.y, z1),
			Vector3(w, low, z0), Vector3(-w, low, z0)])


## A gabled roof over a building, the ridge along its longer side: the four
## eave corners (overhanging by EAVE), then the two ends of the ridge.
static func roof_points(seg: CastleSegment) -> PackedVector3Array:
	var b := seg.bounds.grow(EAVE)
	var y := seg.bounds.end.y
	var c := b.get_center()
	var along_x := seg.bounds.size.x >= seg.bounds.size.z
	var rise := minf(seg.bounds.size.x, seg.bounds.size.z) * ROOF_PITCH
	var lo := b.position
	var hi := b.end
	var eaves := [Vector3(lo.x, y, lo.z), Vector3(hi.x, y, lo.z), Vector3(hi.x, y, hi.z), Vector3(lo.x, y, hi.z)]
	var ridge := [Vector3(lo.x, y + rise, c.z), Vector3(hi.x, y + rise, c.z)] if along_x \
			else [Vector3(c.x, y + rise, lo.z), Vector3(c.x, y + rise, hi.z)]
	return PackedVector3Array(eaves + ridge)


## The whole farm as one mesh: yard, buildings, fences (broken ones as
## heaps, FarmSite.broken) and `plots` (laid by
## FarmSites.plots_of), the plots draped on `shape` (null: no plots drawn).
static func build(site: FarmSite, plots: Array[FarmPlot] = [], shape: TerrainShape = null) -> ArrayMesh:
	var def := site.def
	var l := site.layout()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, 0xfa4])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	var t := terrace_box(site)
	CastleMeshes.box(st, t, def.stone_color)
	# The yard's earth over the terrace's stone.
	var yard := def.soil_color.lightened(0.25)
	var h := site.footprint * 0.5
	CastleMeshes.quad(st, Vector3(-h, 0.02, -h), Vector3(h, 0.02, -h), Vector3(h, 0.02, h), Vector3(-h, 0.02, h), Vector3.UP, yard)
	_ramp(st, ramp_points(site), yard.darkened(0.08))
	for seg in l.segments:
		if site.broken.has(seg.index):
			_heap(st, site, seg, def)
			continue
		match seg.kind:
			&"house":
				_house(st, seg, l.house_door, def)
			&"barn":
				_barn(st, seg, l.barn_door, def, rng)
			&"well":
				_well(st, seg, def)
			&"fence", &"pen_fence":
				_fence(st, seg.bounds, def.wood_color.lightened(rng.randf_range(-0.04, 0.04)))
			&"pen_gate":
				_fence(st, seg.bounds, def.wood_color.lightened(0.15), true)
	if shape != null:
		for p in plots:
			_plot(st, site, p, shape)
	var mesh := st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	mesh.surface_set_material(0, material)
	return mesh


## A broken segment: a low heap of charred timber (stones for the well),
## the same on every machine.
static func _heap(st: SurfaceTool, site: FarmSite, seg: CastleSegment, def: FarmDef) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, seg.index, 0xc4a5])
	var base := def.stone_color if seg.kind == &"well" else def.wood_color.darkened(0.55)
	for b in CastleMeshes.rubble_boxes(seg, site.layout_seed):
		CastleMeshes.box(st, b, base.lightened(rng.randf_range(-0.08, 0.12)))


static func _ramp(st: SurfaceTool, p: PackedVector3Array, color: Color) -> void:
	# Top slope, the two sides and the foot's face are seen.
	CastleMeshes.quad(st, p[1], p[0], p[2], p[3], Vector3(0.0, 1.0, -0.6), color)
	CastleMeshes.quad(st, p[0], p[4], Vector3(p[2].x, p[4].y, p[2].z), p[2], Vector3.RIGHT, color.darkened(0.1))
	CastleMeshes.quad(st, p[1], p[3], Vector3(p[3].x, p[5].y, p[3].z), p[5], Vector3.LEFT, color.darkened(0.1))


static func _house(st: SurfaceTool, seg: CastleSegment, door: Vector3, def: FarmDef) -> void:
	var b := seg.bounds
	CastleMeshes.box(st, b, def.wall_color)
	# Timber posts at the corners and a beam round the top of the walls.
	var wood := def.wood_color.darkened(0.15)
	for corner: Vector2 in [Vector2(b.position.x, b.position.z), Vector2(b.end.x, b.position.z),
			Vector2(b.end.x, b.end.z), Vector2(b.position.x, b.end.z)]:
		CastleMeshes.box(st, AABB(Vector3(corner.x - CORNER * 0.5, 0.0, corner.y - CORNER * 0.5), Vector3(CORNER, b.size.y, CORNER)), wood)
	CastleMeshes.box(st, AABB(b.position + Vector3(-0.05, b.size.y - 0.3, -0.05), Vector3(b.size.x + 0.1, 0.3, b.size.z + 0.1)), wood)
	_door(st, b, door, HOUSE_DOOR, DOOR_WOOD)
	_roof(st, roof_points(seg), def.roof_color, def.wall_color.darkened(0.08))


static func _barn(st: SurfaceTool, seg: CastleSegment, door: Vector3, def: FarmDef, rng: RandomNumberGenerator) -> void:
	var b := seg.bounds
	CastleMeshes.box(st, b, def.wood_color.lightened(rng.randf_range(0.0, 0.06)))
	_door(st, b, door, BARN_DOOR, DOOR_WOOD)
	_roof(st, roof_points(seg), def.roof_color.darkened(0.15), def.wood_color)


## A door on the wall of `b` nearest `door` (a point just outside it).
static func _door(st: SurfaceTool, b: AABB, door: Vector3, size: Vector2, color: Color) -> void:
	var w := size.x * 0.5
	if door.x < b.position.x or door.x > b.end.x:
		var x := (b.position.x - DOOR_OUT) if door.x < b.position.x else (b.end.x + DOOR_OUT)
		var out := Vector3.LEFT if door.x < b.position.x else Vector3.RIGHT
		CastleMeshes.quad(st, Vector3(x, 0.0, door.z - w), Vector3(x, 0.0, door.z + w),
				Vector3(x, size.y, door.z + w), Vector3(x, size.y, door.z - w), out, color)
	else:
		var z := (b.position.z - DOOR_OUT) if door.z < b.position.z else (b.end.z + DOOR_OUT)
		var out := Vector3.FORWARD if door.z < b.position.z else Vector3.BACK
		CastleMeshes.quad(st, Vector3(door.x - w, 0.0, z), Vector3(door.x + w, 0.0, z),
				Vector3(door.x + w, size.y, z), Vector3(door.x - w, size.y, z), out, color)


## A gabled roof (roof_points): two slopes, the underside, and the two gable
## triangles over the end walls.
static func _roof(st: SurfaceTool, p: PackedVector3Array, color: Color, gable: Color) -> void:
	var along_x := is_equal_approx(p[4].z, p[5].z)
	var top := Vector3.UP
	if along_x:
		CastleMeshes.quad(st, p[0], p[1], p[5], p[4], Vector3(0.0, 1.0, -1.0), color)
		CastleMeshes.quad(st, p[3], p[2], p[5], p[4], Vector3(0.0, 1.0, 1.0), color.darkened(0.06))
		CastleMeshes.tri_out(st, p[0], p[3], p[4], Vector3.LEFT, gable)
		CastleMeshes.tri_out(st, p[1], p[2], p[5], Vector3.RIGHT, gable)
	else:
		CastleMeshes.quad(st, p[0], p[3], p[5], p[4], Vector3(-1.0, 1.0, 0.0), color)
		CastleMeshes.quad(st, p[1], p[2], p[5], p[4], Vector3(1.0, 1.0, 0.0), color.darkened(0.06))
		CastleMeshes.tri_out(st, p[0], p[1], p[4], Vector3.FORWARD, gable)
		CastleMeshes.tri_out(st, p[3], p[2], p[5], Vector3.BACK, gable)
	CastleMeshes.quad(st, p[0], p[1], p[2], p[3], -top, color.darkened(0.3))


## A post-and-rail fence in box `b` (its long side is the run).
static func _fence(st: SurfaceTool, b: AABB, color: Color, gate := false) -> void:
	var along_x := b.size.x >= b.size.z
	var length := b.size.x if along_x else b.size.z
	var c := b.get_center()
	var posts := maxi(1, ceili(length / POST_STEP - 0.001))
	for i in posts + 1:
		var d := -length * 0.5 + length * i / posts
		var at := Vector3(c.x + d, 0.0, c.z) if along_x else Vector3(c.x, 0.0, c.z + d)
		if gate and i > 0 and i < posts:
			continue
		CastleMeshes.box(st, AABB(at - Vector3(POST * 0.5, 0.0, POST * 0.5), Vector3(POST, b.size.y, POST)), color.darkened(0.1))
	var rails: Array = RAILS + ([0.6] if gate else [])
	for r: float in rails:
		var y := b.size.y * r - RAIL.y * 0.5
		var size := Vector3(length, RAIL.y, RAIL.x) if along_x else Vector3(RAIL.x, RAIL.y, length)
		CastleMeshes.box(st, AABB(Vector3(c.x - size.x * 0.5, y, c.z - size.z * 0.5), size), color)


static func _well(st: SurfaceTool, seg: CastleSegment, def: FarmDef) -> void:
	var b := seg.bounds
	CastleMeshes.box(st, b, def.stone_color.lightened(0.05))
	var c := b.get_center()
	var inner := b.size.x * 0.32
	CastleMeshes.quad(st, Vector3(c.x - inner, b.end.y + 0.01, c.z - inner), Vector3(c.x + inner, b.end.y + 0.01, c.z - inner),
			Vector3(c.x + inner, b.end.y + 0.01, c.z + inner), Vector3(c.x - inner, b.end.y + 0.01, c.z + inner), Vector3.UP, WATER)
	var wood := def.wood_color.darkened(0.1)
	for side: float in [-1.0, 1.0]:
		var x := c.x + side * (b.size.x * 0.5 - POST)
		CastleMeshes.box(st, AABB(Vector3(x - POST * 0.5, b.end.y, c.z - POST * 0.5), Vector3(POST, WELL_POSTS - b.end.y, POST)), wood)
	CastleMeshes.box(st, AABB(Vector3(b.position.x, WELL_POSTS - 0.6, c.z - 0.06), Vector3(b.size.x, 0.12, 0.12)), wood)
	var roof := AABB(Vector3(c.x - WELL_ROOF * 0.5, WELL_POSTS, c.z - WELL_ROOF * 0.5), Vector3(WELL_ROOF, 0.01, WELL_ROOF))
	var top := roof.get_center() + Vector3(0.0, WELL_ROOF * 0.35, 0.0)
	var r0 := roof.position
	var r1 := roof.end
	CastleMeshes.quad(st, Vector3(r0.x, r0.y, r0.z), Vector3(r1.x, r0.y, r0.z), Vector3(r1.x, top.y, c.z), Vector3(r0.x, top.y, c.z), Vector3(0.0, 1.0, -1.0), def.roof_color)
	CastleMeshes.quad(st, Vector3(r0.x, r0.y, r1.z), Vector3(r1.x, r0.y, r1.z), Vector3(r1.x, top.y, c.z), Vector3(r0.x, top.y, c.z), Vector3(0.0, 1.0, 1.0), def.roof_color.darkened(0.06))


## A ploughed plot: a grid draped on the terrain, its rows in two tones
## (furrows along local x).
static func _plot(st: SurfaceTool, site: FarmSite, p: FarmPlot, shape: TerrainShape) -> void:
	var xf := site.transform()
	var n := PLOT_GRID
	var cell := p.size / n
	var corner := p.local - Vector3(p.size * 0.5, 0.0, p.size * 0.5)
	var pts := []
	for i in n + 1:
		var row := []
		for j in n + 1:
			var local := corner + Vector3(j * cell, 0.0, i * cell)
			var world := xf * local
			local.y = shape.height_at(world.x, world.z) - site.base + PLOT_LIFT
			row.append(local)
		pts.append(row)
	var soil := site.def.soil_color
	for i in n:
		var tone := soil if i % 2 == 0 else soil.darkened(0.14)
		for j in n:
			CastleMeshes.quad(st, pts[i][j], pts[i][j + 1], pts[i + 1][j + 1], pts[i + 1][j], Vector3.UP, tone)
