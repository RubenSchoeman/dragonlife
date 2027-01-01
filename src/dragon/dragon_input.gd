class_name DragonInput
extends RefCounted
## What a dragon is asked to do this physics tick. Filled by the player
## controller, a bot/scenario, or (Phase 3) the network.

## x = right, y = forward, each -1..1, relative to the look direction.
var move := Vector2.ZERO
var sprint := false
## Held: flap (take off, climb, swim up).
var flap := false
## Held: dive in the air, swim down in water.
var descend := false
## Where the player is looking, world space, radians. Yaw 0 looks along -Z;
## positive yaw turns left. Pitch 0 is level; positive looks up. Movement is
## relative to the yaw; the head turns to look this way.
var look_yaw := 0.0
var look_pitch := 0.0
## The player's flight controls: the look pitch steers a forward flight up
## and down and A/D bank instead of turning (bots and NPCs aim their heads
## with the pitch and turn with A/D).
var player_flight := false
## The player looks from the dragon's head (DragonCamera first person): the
## crosshair's ray starts at the eye (Dragon.aim_ray). Networked.
var first_person := false
## Held (middle mouse): wings tucked in while gliding (a stoop).
var tuck := false
## Held: dig at `dig_target` (a terrain surface point in reach, or INF).
var dig := false
var dig_target := Vector3.INF
## Held: eat food in reach of the mouth, or drink.
var eat := false
## Held (Mouse 1): bite on press; keep holding to grip, carry, or cling to a tree.
var bite := false
## Held (Mouse 2): claw strike on press.
var claw := false
## Held (Z): tail sweep on press.
var tail := false
## Held (V): wing gust on press.
var gust := false
## Held (Q): use the species' ability (breath while held; a projectile per press).
var ability := false
## Held (N): a tap looks at the spot as a nesting place, a hold builds a nest.
var nest := false
## A courtship display: a press starts one (set by Targeting for a mating
## call from the radial menu; it only animates, the call courts).
var display := false
## Held (R): a press targets what the aim dot is on (Targeting); a press at
## nothing clears the target.
var target := false
## Held (T): a press opens the call wheel for the dragon targeted, or closes it.
var call_wheel := false
## Held (the bite button, pressed while the call wheel is open): a press
## sends the call the mouse points at.
var choose := false
## Held (H): a press starts the hunt sense.
var hunt := false
## Held (X): a press takes up the next weapon (a human).
var switch_weapon := false


func clear() -> void:
	move = Vector2.ZERO
	sprint = false
	flap = false
	descend = false
	tuck = false
	dig = false
	dig_target = Vector3.INF
	eat = false
	bite = false
	claw = false
	tail = false
	gust = false
	ability = false
	nest = false
	display = false
	target = false
	call_wheel = false
	choose = false
	hunt = false
	switch_weapon = false


## The way the player's camera looks (world, unit): the orbit's view in 3rd
## person (look_pitch + DragonCamera.REST_PITCH), the head's in first
## person. Climbing steers by it (DragonClimb.forward_on).
func view_direction() -> Vector3:
	var p := look_pitch + (0.0 if first_person else DragonCamera.REST_PITCH)
	return -Basis.from_euler(Vector3(p, look_yaw, 0.0)).z


## Horizontal world direction the move keys ask for (zero if none), length 0..1.
func wanted_direction() -> Vector3:
	if move == Vector2.ZERO:
		return Vector3.ZERO
	var forward := Vector3(-sin(look_yaw), 0.0, -cos(look_yaw))
	var right := Vector3(cos(look_yaw), 0.0, -sin(look_yaw))
	return (forward * move.y + right * move.x).limit_length(1.0)
