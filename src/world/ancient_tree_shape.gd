class_name AncientTreeShape
extends RefCounted
## The body of one kind of ancient tree: the skeleton `TreeGrower` grows from
## its `AncientTreeDef` (tapered capsules, and a flat-topped disc for the
## crotch, the crown floor a nest is built on),
## in the tree's own frame (foot at the origin, y up), joined by a smooth
## union so forks swell like wood. `sdf()` is that union, worked out part by
## part; `fill_grid()` writes the same values into the grid the voxels use
## (AncientTreeGrids), so the server's checks and the voxels agree. The
## crown floor is measured, not set. Plain class.
## See docs/design/ancient_trees.md, "Phase 30b".

## Bump when the skeleton or the union changes: grids are cached by it.
const VERSION := 4
## The first main limb's turn (TreeGrower.TURN).
const TURN := TreeGrower.TURN
const SINK := TreeGrower.SINK
## Distance given where no part is near (m): the voxels only need the
## surface, and the grid holds no more.
const FAR := 6.0
## A part counts this far past its own bounds plus its smoothing (m).
const INFLUENCE := 3.0
## Grid cell (m) of the voxel shape.
const CELL := 1.5
## Lookup buckets (m).
const BUCKET := 8.0
## Room over the crown floor that is still the crown (m).
const CROWN_ROOM := 20.0
## The crown floor is traced down from this far over the crown height (m).
const FLOOR_LOOK := 8.0
## Crown floor spots are this far from the axis (m).
const FLOOR_OFF := 2.0

enum Kind { CAPSULE, ELLIPSOID, DISC }

var def: AncientTreeDef
## Each part: [Kind, a, b, r1, r2]. A capsule runs a -> b, radius r1 -> r2;
## an ellipsoid has its middle at a and half-sizes b (r1, r2 unused); a disc
## (an upright cylinder with a rounded rim, its top flat) has its middle at a
## and b = (radius, half height, rim rounding) (r1, r2 unused).
var parts: Array = []
## Each part's smoothing (m) and the box it counts in (tree frame).
var _k := PackedFloat32Array()
var _boxes: Array[AABB] = []
## Vector3i bucket -> PackedInt32Array of part indices (ascending).
var _buckets := {}
## Bounds of every part's box (tree frame): the grid's box.
var bounds := AABB()
## Farthest any part reaches from the trunk's axis (m).
var reach := 0.0
## Farthest a part standing on the ground (trunk, roots, pillar roots)
## reaches from the axis (m): no plants or roads inside it.
var ground_reach := 0.0
var _floor_y := 0.0
var _floor_r := 0.0


func _init(p_def: AncientTreeDef) -> void:
	def = p_def
	parts = TreeGrower.grow(def)
	_index()
	_measure_floor()


## Height of the crown floor over the foot (m), measured between two limbs.
func crown_floor() -> float:
	return _floor_y


## A spot on the crown floor (tree frame) toward `side` (flat), between two
## limbs: where a hauling climber or a teleport comes out.
func floor_point(side: Vector2 = Vector2(1.0, 0.0)) -> Vector3:
	var gap := TAU / maxi(def.limbs, 1)
	var a := side.angle() if side.length() > 0.001 else 0.0
	a = TURN + (floor((a - TURN) / gap) + 0.5) * gap
	return Vector3(cos(a) * _floor_r, _floor_y, sin(a) * _floor_r)


## Radius of the trunk at the fork (m).
func fork_radius() -> float:
	return def.fork_radius


## Height of the crotch's underside over the foot (m).
func crotch_bottom() -> float:
	return TreeGrower.fork_y(def) - def.floor_thickness


## Signed distance from `p` (tree frame) to the tree: negative inside.
func sdf(p: Vector3) -> float:
	if not bounds.has_point(p):
		return maxf(FAR, _box_distance(p, bounds))
	var list: PackedInt32Array = _buckets.get(Vector3i(((p - bounds.position) / BUCKET).floor()), PackedInt32Array())
	var d := FAR
	for i in list:
		if _boxes[i].has_point(p):
			d = smin(d, part_sdf(parts[i], p), _k[i])
	return d


## Whether `p` (tree frame) is in the crown: over the crown floor's reach,
## from just under the floor to CROWN_ROOM over it.
func in_crown(p: Vector3) -> bool:
	if Vector2(p.x, p.z).length() > def.floor_radius + 4.0:
		return false
	return p.y >= _floor_y - 2.0 and p.y <= _floor_y + CROWN_ROOM


## Trunk radius at height `y` over the foot (0 above the crown floor).
func trunk_radius_at(y: float) -> float:
	if y < 0.0 or y > _floor_y:
		return 0.0
	return TreeGrower.trunk_radius(def, minf(y, TreeGrower.fork_y(def)))


## The grid the voxels use: the values `sdf()` gives at its points, as a
## `VoxelMeshSDF`'s data. The terrain reads sample i at
## min_pos + i * (max_pos - min_pos) / res (docs/DECISIONS.md, Phase 30b),
## y fastest, then x, then z. Seconds: run it off the main thread.
func fill_grid(cell: float = CELL) -> Dictionary:
	var res := Vector3i((bounds.size / cell).ceil()) + Vector3i.ONE
	var origin := bounds.position
	var grid := PackedFloat32Array()
	grid.resize(res.x * res.y * res.z)
	grid.fill(FAR)
	for i in parts.size():
		var box := _boxes[i]
		var k := _k[i]
		var part: Array = parts[i]
		var lo := Vector3i(((box.position - origin) / cell).ceil()).clamp(Vector3i.ZERO, res - Vector3i.ONE)
		var hi := Vector3i(((box.end - origin) / cell).floor()).clamp(Vector3i.ZERO, res - Vector3i.ONE)
		for z in range(lo.z, hi.z + 1):
			for x in range(lo.x, hi.x + 1):
				var base := res.y * (x + res.x * z)
				for y in range(lo.y, hi.y + 1):
					var p := origin + Vector3(x, y, z) * cell
					if box.has_point(p):
						grid[base + y] = smin(grid[base + y], part_sdf(part, p), k)
	return {"v": 0, "res": res, "min_pos": origin, "max_pos": origin + Vector3(res) * cell, "sdf_f32": grid}


## A grid's value at `p` (tree frame), trilinear; INF outside it.
static func sample_grid(grid: Dictionary, p: Vector3) -> float:
	var res: Vector3i = grid.res
	var lo: Vector3 = grid.min_pos
	var cell: float = (grid.max_pos.x - lo.x) / res.x
	var f := (p - lo) / cell
	if f.x < 0 or f.y < 0 or f.z < 0 or f.x > res.x - 1.001 or f.y > res.y - 1.001 or f.z > res.z - 1.001:
		return INF
	var i := Vector3i(f.floor())
	var t := f - Vector3(i)
	var s: PackedFloat32Array = grid.sdf_f32
	var v := 0.0
	for dz in 2:
		for dx in 2:
			for dy in 2:
				var w := (t.x if dx else 1.0 - t.x) * (t.y if dy else 1.0 - t.y) * (t.z if dz else 1.0 - t.z)
				v += w * s[(i.y + dy) + res.y * ((i.x + dx) + res.x * (i.z + dz))]
	return v


static func part_sdf(part: Array, p: Vector3) -> float:
	var a: Vector3 = part[1]
	if part[0] == Kind.CAPSULE:
		var ba: Vector3 = part[2] - a
		var t := clampf((p - a).dot(ba) / maxf(ba.length_squared(), 1e-6), 0.0, 1.0)
		return (p - (a + ba * t)).length() - lerpf(part[3], part[4], t)
	if part[0] == Kind.DISC:
		var size: Vector3 = part[2]
		var q := p - a
		var d := Vector2(Vector2(q.x, q.z).length() - size.x + size.z, absf(q.y) - size.y + size.z)
		return minf(maxf(d.x, d.y), 0.0) + d.max(Vector2.ZERO).length() - size.z
	var r: Vector3 = part[2]
	var k0 := ((p - a) / r).length()
	var k1 := ((p - a) / (r * r)).length()
	return k0 * (k0 - 1.0) / maxf(k1, 1e-6)


## Smooth minimum: joins two shapes with a fillet of about `k` (m).
static func smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


func _index() -> void:
	for i in parts.size():
		var part: Array = parts[i]
		var a: Vector3 = part[1]
		var own: AABB
		var k := 4.0
		if part[0] == Kind.CAPSULE:
			var b: Vector3 = part[2]
			var r := maxf(part[3], part[4])
			own = AABB(a, Vector3.ZERO).expand(b).grow(r)
			k = clampf(0.6 * minf(part[3], part[4]) + 0.8, 1.0, 6.0)
			var flat := maxf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length()) + r
			reach = maxf(reach, flat)
			if minf(a.y, b.y) <= 0.0:
				ground_reach = maxf(ground_reach, flat)
		elif part[0] == Kind.DISC:
			var size: Vector3 = part[2]
			var half := Vector3(size.x, size.y, size.x)
			own = AABB(a - half, half * 2.0)
			reach = maxf(reach, Vector2(a.x, a.z).length() + size.x)
		else:
			var half: Vector3 = part[2]
			own = AABB(a - half, half * 2.0)
			reach = maxf(reach, Vector2(a.x, a.z).length() + maxf(half.x, half.z))
		var box := own.grow(k + INFLUENCE)
		_k.append(k)
		_boxes.append(box)
		bounds = box if i == 0 else bounds.merge(box)
	for i in parts.size():
		var box := _boxes[i]
		var lo := Vector3i(((box.position - bounds.position) / BUCKET).floor())
		var hi := Vector3i(((box.end - bounds.position) / BUCKET).floor())
		for z in range(lo.z, hi.z + 1):
			for y in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var key := Vector3i(x, y, z)
					var list: PackedInt32Array = _buckets.get(key, PackedInt32Array())
					list.append(i)
					_buckets[key] = list


## The crown floor: traced down near the middle of the fork, between the
## first two limbs (a fir's leader is in the middle: halfway out to the rim).
func _measure_floor() -> void:
	_floor_r = FLOOR_OFF
	if def.leader_height > TreeGrower.fork_y(def):
		# Round a fir's leader: the middle of the flat ring between it and the rim.
		_floor_r = (def.fork_radius + def.floor_radius - TreeGrower.floor_rim(def)) * 0.5
	var gap := TAU / maxi(def.limbs, 1)
	var a := TURN + 0.5 * gap
	var at := Vector3(cos(a) * _floor_r, def.crown_height + FLOOR_LOOK, sin(a) * _floor_r)
	_floor_y = def.crown_height
	if sdf(at) <= 0.0:
		return
	while at.y > def.crown_height - def.floor_thickness * 2.0:
		var d := sdf(at)
		if d < 0.02:
			_floor_y = at.y - maxf(d, 0.0)
			return
		at.y -= maxf(d * 0.9, 0.02)


static func _box_distance(p: Vector3, box: AABB) -> float:
	var q := (p - box.get_center()).abs() - box.size * 0.5
	return q.max(Vector3.ZERO).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0)
