class_name CloudSpec
extends RefCounted
## One cloud of the CloudField: its kind, where it is in drift space and how
## big, and (after CloudShape.fill) its blobs. Read-only once filled, so a
## worker thread may read it. See docs/design/clouds.md.

## The sky cell it belongs to (CloudField.CELL_SIZE).
var cell := Vector2i.ZERO
var def: CloudDef
## Middle of the footprint at the flat base, in drift space (x, base height, z).
var center := Vector3.ZERO
var width := 0.0
var depth := 0.0
var tall := 0.0
## Turn round y (rad) of the cloud's local x axis.
var yaw := 0.0
var shape_seed := 0
## The form CloudShape built a heap in (CloudShape.HEAP_FORMS), else &"".
var form: StringName = &""
## The direction the wind blows (rad, as Vector2.from_angle in x, z), for
## the lean.
var wind_angle := 0.0
## Multiplier on the kind's shadow (a storm's cloud fading in or out).
var shadow_scale := 1.0
## Blob centres and radii in the cloud's local frame (base at y = 0, x along
## the width before the yaw). Filled by CloudShape.fill.
var blob_centers := PackedVector3Array()
var blob_radii := PackedVector3Array()
var _top := 0.0
var _reach := 0.0


## A local point of the cloud in drift space.
func to_drift(local: Vector3) -> Vector3:
	return center + local.rotated(Vector3.UP, yaw)


## Works out top() and reach() from the blobs (CloudShape.fill calls it).
func measure() -> void:
	_top = center.y
	_reach = 0.0
	for i in blob_centers.size():
		var c := blob_centers[i]
		_top = maxf(_top, center.y + c.y + blob_radii[i].y)
		_reach = maxf(_reach, Vector2(c.x, c.z).length() + maxf(blob_radii[i].x, blob_radii[i].z))


## Height of the highest blob top above sea level (m).
func top() -> float:
	return _top


## Radius (m) round the centre that holds every blob, seen from above.
func reach() -> float:
	return _reach


## How deep drift-space point `p` is inside a blob: 0 outside, 1 at a
## blob's middle (the largest over the blobs).
func inside(p: Vector3) -> float:
	var local := (p - center).rotated(Vector3.UP, -yaw)
	var best := 0.0
	for i in blob_centers.size():
		var r := blob_radii[i]
		var d := ((local - blob_centers[i]) / r).length()
		best = maxf(best, 1.0 - d)
	return clampf(best, 0.0, 1.0)


## A copy at another place and turn (blobs shared, not copied): a storm's
## cloud at its drift-space spot now, for the shadow map.
func moved(p_center: Vector3, p_yaw: float) -> CloudSpec:
	var s := CloudSpec.new()
	s.cell = cell
	s.def = def
	s.center = p_center
	s.width = width
	s.depth = depth
	s.tall = tall
	s.yaw = p_yaw
	s.shape_seed = shape_seed
	s.form = form
	s.wind_angle = wind_angle + yaw - p_yaw
	s.blob_centers = blob_centers
	s.blob_radii = blob_radii
	s._top = _top - center.y + p_center.y
	s._reach = _reach
	return s
