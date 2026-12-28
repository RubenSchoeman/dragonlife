class_name PlayerBody
extends CharacterBody3D
## What a player plays and the network moves: a Dragon or a HumanBody. The session, move check, snapshots, combat targets
## and HUD talk to this; each kind of body fills the calls in.
## See docs/design/human_player.md ("Part A").

const KIND_DRAGON := &"dragon"
const KIND_HUMAN := &"human"
## Physics ticks of loaded terrain required before the body may move.
const READY_TICKS := 10
## A ready body rides out this many not-ready ticks (`is_terrain_ready`).
const GAP_TICKS := 8

var world: World
## Health, food, water, stamina, energy. The server's copy is the real one;
## the owner's client holds a copy sent by the server (for its HUD).
var vitals: Vitals

## Network identity (set by Session). `owner_peer` is the multiplayer peer id
## of the player it belongs to (0 = nobody: NPCs).
var net_id := 0
var owner_peer := 0
var player_name := ""
## False for a puppet: a body moved by network states (another player's,
## seen from here) instead of by its own movement rules.
var simulated := true
## Puppets only: received states to interpolate.
var net_buffer: StateBuffer
## What it is asked to do this tick (the player controller, a bot or a
## scenario writes it; puppets: from network states).
var input := DragonInput.new()
## Experience (a dragon's: in this life, with its upgrades; a human's: its
## record as a soldier, no upgrades). The server's copy is the real one,
## the owner's client holds a copy. docs/design/levelling.md.
var experience := Experience.new()
## Physics ticks spent waiting for terrain to load since the last teleport
## (should stay near zero; scenarios watch it).
var waiting_ticks := 0

var _ready_ticks := 0
## Ticks in a row the terrain round a body that was ready has not been.
var _gap_ticks := 0


## False while the terrain around the body is still loading; it does not
## move then, so it cannot fall through ground that has no collision yet.
## A body that was ready keeps moving through a short gap (GAP_TICKS): an
## edit under it (a tail sweep's level, a dig) re-meshes the ground for a
## tick or two while the old collision is still there, and freezing then
## ate the sweep's knock (feature/tail-sweep).
func is_terrain_ready() -> bool:
	if world == null:
		return true
	if not world.is_collision_ready(global_position):
		if _ready_ticks >= READY_TICKS and _gap_ticks < GAP_TICKS:
			_gap_ticks += 1
			return true
		_ready_ticks = 0
		_gap_ticks = 0
		waiting_ticks += 1
		return false
	_gap_ticks = 0
	_ready_ticks += 1
	return _ready_ticks >= READY_TICKS


## How far the feet are below the water surface (m); negative out of water.
func submersion() -> float:
	if world == null:
		return -1000.0
	var p := global_position
	if world.shape.water_depth_at(p.x, p.z) <= 0.0:
		return -1000.0
	# Standing on ice (a walkable patch): out of the water.
	if world.patches != null and world.patches.ice_at(p) != null:
		return -1000.0
	return TerrainShape.SEA_LEVEL - p.y


## Where it takes food and water in (eating, drinking).
func mouth() -> Vector3:
	return global_position


## `KIND_DRAGON` or `KIND_HUMAN`.
func body_kind() -> StringName:
	return &""


## Its state for snapshots and move reports.
func capture_state(_id: int) -> DragonState:
	return null


## A puppet shows a received state. `delta`: seconds since the previous one.
func apply_state(_s: DragonState, _delta: float) -> void:
	pass


## Its owner's machine puts it where the server says (a refused move).
func apply_correction(_s: DragonState) -> void:
	pass


## Moves it at once, standing still, facing `p_yaw` (NAN = as it faces).
func teleport(pos: Vector3, _p_yaw: float = NAN) -> void:
	global_position = pos


## Its heading (radians, as DragonMotion.yaw).
func heading() -> float:
	return rotation.y


func is_dead() -> bool:
	return vitals != null and vitals.dead


## Highest speed (m/s, any direction) its movement rules can reach
## (MoveCheck allows a margin on top).
func fastest_speed() -> float:
	return 0.0


## For a body standing at `at`: the point that must not be inside solid
## ground (MoveCheck.is_buried).
func buried_point(at: Vector3) -> Vector3:
	return at


## Whether this state may be inside the ground without being refused.
func may_be_inside(_s: DragonState) -> bool:
	return false


## Why a reported move from `from` to `to` is refused for this kind of
## body ("" = fine). `exhausted_seconds`: how long the server has known it
## is out of stamina (< 0 = not); `climb`: smoothed metres risen a second.
func move_refusal(_exhausted_seconds: float, _from: DragonState, _to: DragonState, _climb: float) -> String:
	return ""


## What animals and humans sense of it (FaunaSim's target entries): id,
## position, length, egg, centre, velocity.
func target_record() -> Dictionary:
	return {"id": net_id, "position": global_position, "length": 1.0, "egg": false,
			"centre": global_position, "velocity": velocity}


## Where blows land on it (blood, hit sounds).
func hit_centre() -> Vector3:
	return global_position


## How big it is for blood and sounds: 1 = an adult dragon.
func body_size() -> float:
	return 1.0
