class_name PlayerStatusPack
extends RefCounted
## The statuses only the server knows for a player's body (burning and wet
## seconds left), packed for its owner's HUD (`Session.status_seen`): each
## in quarter seconds as one byte, capped at 63.75 s. See
## docs/design/rpg_hud.md, "Networking".

const SIZE := 2
const STEP := 0.25

var burn_left := 0.0
var wet_left := 0.0


static func of(effects: StatusEffects) -> PlayerStatusPack:
	var p := PlayerStatusPack.new()
	if effects != null:
		p.burn_left = effects.burn_left
		p.wet_left = effects.wet_left
	return p


func pack() -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(SIZE)
	buf.encode_u8(0, clampi(ceili(burn_left / STEP), 0, 255))
	buf.encode_u8(1, clampi(ceili(wet_left / STEP), 0, 255))
	return buf


## Reads a packed copy; false if the bytes are too short.
func apply_packed(buf: PackedByteArray) -> bool:
	if buf.size() < SIZE:
		return false
	burn_left = buf.decode_u8(0) * STEP
	wet_left = buf.decode_u8(1) * STEP
	return true


## Nothing to show.
func is_clear() -> bool:
	return burn_left <= 0.0 and wet_left <= 0.0
