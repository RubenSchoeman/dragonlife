class_name CreatureState
extends RefCounted
## What clients need to draw one animal: position, heading, speed, state,
## health, who holds it, whether it burns or is slowed and whether it rides. Packs into SIZE bytes for snapshots.
## See docs/design/fauna.md, "Wire format".

const SIZE := 28

var id := 0
var position := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
var state: int = Creature.State.IDLE
## Share of full health, 0..1 (in steps of 1/255).
var health := 1.0
var held_by := 0
## StatusEffects flags (burning, slowed), for a tint.
var effects := 0
## A rider sitting on a horse (drawn seated; MountRules).
var riding := false


static func capture(c: Creature) -> CreatureState:
	var s := CreatureState.new()
	s.id = c.id
	s.position = c.position
	s.yaw = c.yaw
	s.speed = c.speed
	s.state = c.state
	s.health = c.health_fraction()
	s.held_by = c.held_by
	s.effects = c.effects.flags()
	s.riding = c.mount_id != 0 and c.def.behaviour == FaunaDef.HUMAN
	return s


func write(buf: PackedByteArray, at: int) -> void:
	buf.encode_u32(at, id)
	buf.encode_float(at + 4, position.x)
	buf.encode_float(at + 8, position.y)
	buf.encode_float(at + 12, position.z)
	buf.encode_half(at + 16, wrapf(yaw, -PI, PI))
	buf.encode_half(at + 18, speed)
	buf.encode_u8(at + 20, state)
	buf.encode_u8(at + 21, roundi(clampf(health, 0.0, 1.0) * 255.0))
	buf.encode_u32(at + 22, held_by)
	buf.encode_u8(at + 26, effects)
	buf.encode_u8(at + 27, 1 if riding else 0)


static func read(buf: PackedByteArray, at: int) -> CreatureState:
	var s := CreatureState.new()
	s.id = buf.decode_u32(at)
	s.position = Vector3(buf.decode_float(at + 4), buf.decode_float(at + 8), buf.decode_float(at + 12))
	s.yaw = buf.decode_half(at + 16)
	s.speed = buf.decode_half(at + 18)
	s.state = clampi(buf.decode_u8(at + 20), 0, Creature.STATE_NAMES.size() - 1)
	s.health = buf.decode_u8(at + 21) / 255.0
	s.held_by = buf.decode_u32(at + 22)
	s.effects = buf.decode_u8(at + 26)
	s.riding = buf.decode_u8(at + 27) != 0
	return s


static func pack_all(states: Array[CreatureState]) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(SIZE * states.size())
	for i in states.size():
		states[i].write(buf, i * SIZE)
	return buf


static func unpack_all(buf: PackedByteArray) -> Array[CreatureState]:
	var out: Array[CreatureState] = []
	for i in buf.size() / SIZE:
		out.append(read(buf, i * SIZE))
	return out
