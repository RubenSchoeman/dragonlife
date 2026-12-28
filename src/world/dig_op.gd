class_name DigOp
extends RefCounted
## One terrain edit: remove a sphere (a dig), or level a disc (a tail
## sweep: cut and fill to a flat floor). The server owns the order of ops
## (the edit log); every machine applies the same ops in the same order to
## the same generated terrain. Packs into SIZE bytes. See
## docs/design/digging.md and docs/design/tail_sweep.md.

enum Kind { REMOVE_SPHERE, LEVEL }

## A level: solid is cut from the floor up to LEVEL_UP above it and air is
## filled from the floor down to LEVEL_DOWN under it (m); the disc's last
## LEVEL_SOFT m blend into the ground round it.
const LEVEL_UP := 3.0
const LEVEL_DOWN := 1.5
const LEVEL_SOFT := 1.0

const SIZE := 14
## Radius is sent in steps of this many metres (u8), so it is rounded on
## creation and every machine applies exactly the same sphere.
const RADIUS_STEP := 0.1
const MAX_RADIUS := 25.5

var kind := Kind.REMOVE_SPHERE
var center := Vector3.ZERO
var radius := 1.0


static func remove_sphere(p_center: Vector3, p_radius: float) -> DigOp:
	return _make(Kind.REMOVE_SPHERE, p_center, p_radius)


## Levels a disc of `p_radius` round `p_center` to a flat floor at its height.
static func level(p_center: Vector3, p_radius: float) -> DigOp:
	return _make(Kind.LEVEL, p_center, p_radius)


static func _make(p_kind: Kind, p_center: Vector3, p_radius: float) -> DigOp:
	var op := DigOp.new()
	op.kind = p_kind
	# Through f32 so the server's copy equals what it sends.
	var buf := PackedByteArray()
	buf.resize(12)
	buf.encode_float(0, p_center.x)
	buf.encode_float(4, p_center.y)
	buf.encode_float(8, p_center.z)
	op.center = Vector3(buf.decode_float(0), buf.decode_float(4), buf.decode_float(8))
	op.radius = clampf(roundf(p_radius / RADIUS_STEP), 1.0, MAX_RADIUS / RADIUS_STEP) * RADIUS_STEP
	return op


## Box the op can change (plus a voxel of margin for the smooth surface).
func bounds() -> AABB:
	var r := radius + 1.0
	if kind == Kind.LEVEL:
		return AABB(center - Vector3(r, LEVEL_DOWN + 1.0, r), Vector3(r * 2.0, LEVEL_DOWN + LEVEL_UP + 2.0, r * 2.0))
	return AABB(center - Vector3.ONE * r, Vector3.ONE * r * 2.0)


## The terrain value at `pos` after this op, from `sdf` before it (negative
## = solid). The voxel terrain and EditLog.carve both use this.
func apply_sdf(pos: Vector3, sdf: float) -> float:
	if kind == Kind.LEVEL:
		var w := level_weight(pos)
		return lerpf(sdf, pos.y - center.y, w) if w > 0.0 else sdf
	return maxf(sdf, radius - center.distance_to(pos))


## How much a level sets `pos` to the floor: 1 inside the disc, falling to 0
## over its last LEVEL_SOFT m; 0 outside the band from LEVEL_DOWN under the
## floor to LEVEL_UP over it (and for a dig).
func level_weight(pos: Vector3) -> float:
	if kind != Kind.LEVEL or pos.y < center.y - LEVEL_DOWN or pos.y > center.y + LEVEL_UP:
		return 0.0
	var d := Vector2(pos.x - center.x, pos.z - center.z).length()
	return clampf((radius - d) / LEVEL_SOFT, 0.0, 1.0)


## True when `pos` is in what the op took away or buried (shrunk by
## `margin`; negative grows it): inside a dug sphere, or inside a levelled
## disc's band (things standing on the disc are cleared, as are those the
## fill buries).
func covers(pos: Vector3, margin: float = 0.0) -> bool:
	if kind == Kind.LEVEL:
		if pos.y < center.y - LEVEL_DOWN or pos.y > center.y + LEVEL_UP:
			return false
		return Vector2(pos.x - center.x, pos.z - center.z).length() < radius - margin
	return center.distance_to(pos) < radius - margin


func pack() -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(SIZE)
	pack_into(buf, 0)
	return buf


func pack_into(buf: PackedByteArray, at: int) -> void:
	buf.encode_float(at, center.x)
	buf.encode_float(at + 4, center.y)
	buf.encode_float(at + 8, center.z)
	buf.encode_u8(at + 12, kind)
	buf.encode_u8(at + 13, roundi(radius / RADIUS_STEP))


## Null if the bytes are too short or the kind is unknown.
static func unpack(buf: PackedByteArray, at: int = 0) -> DigOp:
	if buf.size() < at + SIZE:
		return null
	var k := buf.decode_u8(at + 12)
	if k != Kind.REMOVE_SPHERE and k != Kind.LEVEL:
		return null
	var op := DigOp.new()
	op.kind = k
	op.center = Vector3(buf.decode_float(at), buf.decode_float(at + 4), buf.decode_float(at + 8))
	op.radius = buf.decode_u8(at + 13) * RADIUS_STEP
	return op
