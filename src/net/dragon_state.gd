class_name DragonState
extends RefCounted
## What other machines need to know to show one dragon moving: position,
## velocity, heading, movement mode, wing beat and look direction. Packs into
## SIZE bytes for snapshots and move reports. See docs/design/networking.md.

const SIZE := 36
const FLAG_FLAPPING := 1
const FLAG_DIGGING := 2
const FLAG_EATING := 4
const FLAG_DEAD := 8
## Bite animation running, Mouse 1 held (grip), claw animation running.
const FLAG_BITE := 16
const FLAG_GRIP := 32
const FLAG_CLAW := 64
## Breathing its breath ability.
const FLAG_BREATH := 128
## Second flags byte: an egg being rocked.
const FLAG2_WOBBLE := 1
## Second flags byte: a courtship display running.
const FLAG2_DISPLAY := 2
## Second flags byte: wings tucked in (a stoop).
const FLAG2_TUCK := 4
## Second flags byte, bits 3–5: a human's weapon (index in what it carries).
const WEAPON_SHIFT := 3
const WEAPON_MASK := 7
## Second flags byte, bits 6–7: what a human rides (RideRules.kind_index; 0 = on foot).
const RIDE_SHIFT := 6
const RIDE_MASK := 3
## Third flags byte: its player looks from the head (DragonInput.first_person).
const FLAG3_FIRST_PERSON := 1
## Third flags byte: a tail sweep running.
const FLAG3_TAIL := 2
## Third flags byte: a wing gust running.
const FLAG3_GUST := 4
## Third flags byte: a human player knocked down (a wing gust).
const FLAG3_DOWN := 8
## Third flags byte: resting still on a surface; asleep there
## (docs/design/gecko_climb.md).
const FLAG3_RESTING := 16
const FLAG3_ASLEEP := 32

## Network id of the dragon.
var id := 0
var position := Vector3.ZERO
var velocity := Vector3.ZERO
## Heading, radians (as DragonMotion.yaw).
var yaw := 0.0
## World-space look direction (as DragonInput.look_yaw / look_pitch).
var look_yaw := 0.0
var look_pitch := 0.0
var mode: int = DragonMode.GROUND
var flapping := false
var digging := false
var eating := false
var dead := false
var biting := false
var grip := false
var clawing := false
var breathing := false
var wobbling := false
var displaying := false
var tucked := false
## A human's weapon: the index in what it carries (0..3). A human reads
## `biting` as an attack, `grip` as blocking, `breathing` as a bow drawn.
var weapon := 0
## A human on a horse: RideRules.kind_index of the horse (0 = on foot).
var ride := 0
## Its player looks from the head (DragonInput.first_person).
var first_person := false
## A tail sweep running (Dragon.tail_anim).
var tailing := false
## A wing gust running (Dragon.gust_anim).
var gusting := false
## A human player lying knocked down (HumanMotion.down_left).
var down := false
## Climbing: the normal of the surface held (zero when not climbing) and the
## heading along it (DragonMotion.climb_normal / climb_heading), so a puppet
## lies and faces like its owner (docs/design/gecko_climb.md). Sent as the
## normal in octahedral bytes and the heading's twist about it from
## DragonClimb.up_along.
var climb_normal := Vector3.ZERO
var climb_heading := Vector3.ZERO
## Resting still on a surface; asleep (Dragon.is_resting / is_asleep).
var resting := false
var asleep := false


static func capture(dragon: Dragon, p_id: int = 0) -> DragonState:
	var s := DragonState.new()
	s.id = p_id
	s.position = dragon.global_position
	s.velocity = dragon.motion.velocity
	s.yaw = dragon.motion.yaw
	s.look_yaw = dragon.input.look_yaw
	s.look_pitch = dragon.input.look_pitch
	s.mode = dragon.motion.mode
	s.flapping = dragon.motion.flapping
	s.digging = dragon.digging
	s.eating = dragon.eating
	s.dead = dragon.is_dead()
	s.biting = dragon.bite_anim > 0.0
	s.grip = dragon.input.bite and not dragon.is_egg()
	s.clawing = dragon.claw_anim > 0.0
	s.breathing = dragon.breathing
	s.wobbling = dragon.wobbling
	s.displaying = dragon.display_anim > 0.0
	s.tucked = dragon.motion.tucked
	s.first_person = dragon.input.first_person
	s.tailing = dragon.tail_anim > 0.0
	s.gusting = dragon.gust_anim > 0.0
	s.resting = dragon.is_resting()
	s.asleep = dragon.is_asleep()
	if dragon.motion.mode == DragonMode.CLING:
		s.climb_normal = dragon.motion.climb_normal
		s.climb_heading = dragon.motion.climb_heading
	return s


## Shows this state on a puppet dragon (one moved by the network, not by its
## own rules). `delta`: seconds since the previous state, for the turn rate.
func apply_to_puppet(dragon: Dragon, delta: float) -> void:
	var motion := dragon.motion
	motion.turn_rate = angle_difference(motion.yaw, yaw) / delta if delta > 0.0 else 0.0
	dragon.global_position = position
	dragon.rotation.y = yaw
	motion.velocity = velocity
	motion.yaw = yaw
	motion.mode = mode
	motion.flapping = flapping
	dragon.digging = digging
	dragon.eating = eating
	dragon.set_puppet_dead(dead)
	dragon.bite_anim = Dragon.BITE_ANIM if biting else 0.0
	dragon.input.bite = grip
	dragon.claw_anim = Dragon.CLAW_ANIM if clawing else 0.0
	dragon.breathing = breathing
	dragon.input.ability = breathing
	dragon.wobbling = wobbling
	dragon.display_anim = Dragon.DISPLAY_ANIM if displaying else 0.0
	motion.tucked = tucked
	dragon.input.look_yaw = look_yaw
	dragon.input.look_pitch = look_pitch
	dragon.input.first_person = first_person
	dragon.tail_anim = Dragon.TAIL_ANIM if tailing else 0.0
	dragon.gust_anim = Dragon.GUST_ANIM if gusting else 0.0
	dragon.set_puppet_rest(resting, asleep)
	motion.climb_normal = climb_normal if mode == DragonMode.CLING else Vector3.ZERO
	motion.climb_heading = climb_heading if mode == DragonMode.CLING else Vector3.ZERO


func write(buf: PackedByteArray, at: int) -> void:
	buf.encode_u32(at, id)
	buf.encode_float(at + 4, position.x)
	buf.encode_float(at + 8, position.y)
	buf.encode_float(at + 12, position.z)
	buf.encode_half(at + 16, velocity.x)
	buf.encode_half(at + 18, velocity.y)
	buf.encode_half(at + 20, velocity.z)
	buf.encode_half(at + 22, wrapf(yaw, -PI, PI))
	buf.encode_half(at + 24, wrapf(look_yaw, -PI, PI))
	buf.encode_half(at + 26, look_pitch)
	buf.encode_u8(at + 28, mode)
	buf.encode_u8(at + 29, (FLAG_FLAPPING if flapping else 0) | (FLAG_DIGGING if digging else 0) | (FLAG_EATING if eating else 0) | (FLAG_DEAD if dead else 0) \
			| (FLAG_BITE if biting else 0) | (FLAG_GRIP if grip else 0) | (FLAG_CLAW if clawing else 0) | (FLAG_BREATH if breathing else 0))
	buf.encode_u8(at + 30, (FLAG2_WOBBLE if wobbling else 0) | (FLAG2_DISPLAY if displaying else 0) | (FLAG2_TUCK if tucked else 0) \
			| ((weapon & WEAPON_MASK) << WEAPON_SHIFT) | ((ride & RIDE_MASK) << RIDE_SHIFT))
	buf.encode_u8(at + 31, (FLAG3_FIRST_PERSON if first_person else 0) | (FLAG3_TAIL if tailing else 0) | (FLAG3_GUST if gusting else 0) | (FLAG3_DOWN if down else 0) \
			| (FLAG3_RESTING if resting else 0) | (FLAG3_ASLEEP if asleep else 0))
	var oct := oct_encode(climb_normal)
	buf.encode_u8(at + 32, oct.x)
	buf.encode_u8(at + 33, oct.y)
	buf.encode_half(at + 34, twist_of(climb_normal, climb_heading, yaw))


static func read(buf: PackedByteArray, at: int) -> DragonState:
	var s := DragonState.new()
	s.id = buf.decode_u32(at)
	s.position = Vector3(buf.decode_float(at + 4), buf.decode_float(at + 8), buf.decode_float(at + 12))
	s.velocity = Vector3(buf.decode_half(at + 16), buf.decode_half(at + 18), buf.decode_half(at + 20))
	s.yaw = buf.decode_half(at + 22)
	s.look_yaw = buf.decode_half(at + 24)
	s.look_pitch = buf.decode_half(at + 26)
	s.mode = clampi(buf.decode_u8(at + 28), DragonMode.GROUND, DragonMode.CLING)
	s.flapping = (buf.decode_u8(at + 29) & FLAG_FLAPPING) != 0
	s.digging = (buf.decode_u8(at + 29) & FLAG_DIGGING) != 0
	s.eating = (buf.decode_u8(at + 29) & FLAG_EATING) != 0
	s.dead = (buf.decode_u8(at + 29) & FLAG_DEAD) != 0
	s.biting = (buf.decode_u8(at + 29) & FLAG_BITE) != 0
	s.grip = (buf.decode_u8(at + 29) & FLAG_GRIP) != 0
	s.clawing = (buf.decode_u8(at + 29) & FLAG_CLAW) != 0
	s.breathing = (buf.decode_u8(at + 29) & FLAG_BREATH) != 0
	s.wobbling = (buf.decode_u8(at + 30) & FLAG2_WOBBLE) != 0
	s.displaying = (buf.decode_u8(at + 30) & FLAG2_DISPLAY) != 0
	s.tucked = (buf.decode_u8(at + 30) & FLAG2_TUCK) != 0
	s.weapon = (buf.decode_u8(at + 30) >> WEAPON_SHIFT) & WEAPON_MASK
	s.ride = (buf.decode_u8(at + 30) >> RIDE_SHIFT) & RIDE_MASK
	s.first_person = (buf.decode_u8(at + 31) & FLAG3_FIRST_PERSON) != 0
	s.tailing = (buf.decode_u8(at + 31) & FLAG3_TAIL) != 0
	s.gusting = (buf.decode_u8(at + 31) & FLAG3_GUST) != 0
	s.down = (buf.decode_u8(at + 31) & FLAG3_DOWN) != 0
	s.resting = (buf.decode_u8(at + 31) & FLAG3_RESTING) != 0
	s.asleep = (buf.decode_u8(at + 31) & FLAG3_ASLEEP) != 0
	s.climb_normal = oct_decode(Vector2i(buf.decode_u8(at + 32), buf.decode_u8(at + 33)))
	s.climb_heading = heading_of(s.climb_normal, buf.decode_half(at + 34), s.yaw)
	return s


func pack() -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(SIZE)
	write(buf, 0)
	return buf


static func unpack(buf: PackedByteArray) -> DragonState:
	if buf.size() < SIZE:
		return null
	return read(buf, 0)


static func pack_all(states: Array[DragonState]) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(SIZE * states.size())
	for i in states.size():
		states[i].write(buf, i * SIZE)
	return buf


## Reads every whole state in `buf` (a broken tail is ignored).
static func unpack_all(buf: PackedByteArray) -> Array[DragonState]:
	var out: Array[DragonState] = []
	for i in buf.size() / SIZE:
		out.append(read(buf, i * SIZE))
	return out


func duplicate_state() -> DragonState:
	var s := DragonState.new()
	s.id = id
	s.position = position
	s.velocity = velocity
	s.yaw = yaw
	s.look_yaw = look_yaw
	s.look_pitch = look_pitch
	s.mode = mode
	s.flapping = flapping
	s.digging = digging
	s.eating = eating
	s.dead = dead
	s.biting = biting
	s.grip = grip
	s.clawing = clawing
	s.breathing = breathing
	s.wobbling = wobbling
	s.displaying = displaying
	s.tucked = tucked
	s.weapon = weapon
	s.ride = ride
	s.first_person = first_person
	s.tailing = tailing
	s.gusting = gusting
	s.down = down
	s.climb_normal = climb_normal
	s.climb_heading = climb_heading
	s.resting = resting
	s.asleep = asleep
	return s


## Blend between two states, `t` 0..1. Discrete things (mode, flapping) come
## from `a`; angles take the short way round.
static func interpolate(a: DragonState, b: DragonState, t: float) -> DragonState:
	var s := a.duplicate_state()
	s.position = a.position.lerp(b.position, t)
	s.velocity = a.velocity.lerp(b.velocity, t)
	s.yaw = wrapf(lerp_angle(a.yaw, b.yaw, t), -PI, PI)
	s.look_yaw = wrapf(lerp_angle(a.look_yaw, b.look_yaw, t), -PI, PI)
	s.look_pitch = lerpf(a.look_pitch, b.look_pitch, t)
	if a.climb_normal != Vector3.ZERO and b.climb_normal != Vector3.ZERO:
		s.climb_normal = DragonClimb.ease_toward(a.climb_normal, b.climb_normal, t)
		s.climb_heading = DragonClimb.heading_on(s.climb_normal, DragonClimb.ease_toward(a.climb_heading, b.climb_heading, t))
	return s


## A unit vector in two bytes (octahedral); zero -> (0, 0), which reads
## back as zero.
static func oct_encode(n: Vector3) -> Vector2i:
	if n.length() < 0.01:
		return Vector2i.ZERO
	var v := n.normalized()
	v /= absf(v.x) + absf(v.y) + absf(v.z)
	var p := Vector2(v.x, v.z)
	if v.y < 0.0:
		p = Vector2((1.0 - absf(v.z)) * signf(v.x) if v.x != 0.0 else (1.0 - absf(v.z)),
				(1.0 - absf(v.x)) * signf(v.z) if v.z != 0.0 else (1.0 - absf(v.x)))
	return Vector2i(clampi(roundi((p.x * 0.5 + 0.5) * 254.0) + 1, 1, 255), clampi(roundi((p.y * 0.5 + 0.5) * 254.0) + 1, 1, 255))


static func oct_decode(b: Vector2i) -> Vector3:
	if b.x == 0 or b.y == 0:
		return Vector3.ZERO
	var p := Vector2((b.x - 1) / 254.0 * 2.0 - 1.0, (b.y - 1) / 254.0 * 2.0 - 1.0)
	var v := Vector3(p.x, 1.0 - absf(p.x) - absf(p.y), p.y)
	if v.y < 0.0:
		v = Vector3((1.0 - absf(p.y)) * (signf(p.x) if p.x != 0.0 else 1.0), v.y,
				(1.0 - absf(p.x)) * (signf(p.y) if p.y != 0.0 else 1.0))
	return v.normalized()


## The heading's angle about `normal` from "up" along it (rad).
static func twist_of(normal: Vector3, heading: Vector3, p_yaw: float) -> float:
	if normal == Vector3.ZERO or heading == Vector3.ZERO:
		return 0.0
	var up := DragonClimb.up_along(normal, Vector3(-sin(p_yaw), 0.0, -cos(p_yaw)))
	return up.signed_angle_to(heading, normal)


static func heading_of(normal: Vector3, twist: float, p_yaw: float) -> Vector3:
	if normal == Vector3.ZERO:
		return Vector3.ZERO
	var up := DragonClimb.up_along(normal, Vector3(-sin(p_yaw), 0.0, -cos(p_yaw)))
	return up.rotated(normal, twist).normalized()
