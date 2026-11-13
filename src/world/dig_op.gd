class_name DigOp
extends RefCounted
## One terrain edit: today only "remove a sphere". The server owns the order
## of ops (the edit log); every machine applies the same ops to the same
## generated terrain. Packs into SIZE bytes. See docs/design/digging.md.

enum Kind { REMOVE_SPHERE }

const SIZE := 14
## Radius is sent in steps of this many metres (u8), so it is rounded on
## creation and every machine applies exactly the same sphere.
const RADIUS_STEP := 0.1
const MAX_RADIUS := 25.5

var kind := Kind.REMOVE_SPHERE
var center := Vector3.ZERO
var radius := 1.0


static func remove_sphere(p_center: Vector3, p_radius: float) -> DigOp:
	var op := DigOp.new()
	op.kind = Kind.REMOVE_SPHERE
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
	return AABB(center - Vector3.ONE * r, Vector3.ONE * r * 2.0)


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
	if k != Kind.REMOVE_SPHERE:
		return null
	var op := DigOp.new()
	op.kind = k
	op.center = Vector3(buf.decode_float(at), buf.decode_float(at + 4), buf.decode_float(at + 8))
	op.radius = buf.decode_u8(at + 13) * RADIUS_STEP
	return op
