class_name NetPlayer
extends RefCounted
## Server-side record of one player in the game (the local one too).

var peer_id := 0
var player_name := ""
## What it plays (docs/design/human_player.md): a Dragon or a HumanBody.
var body: PlayerBody
## Its body if that is a dragon, else null. Dragon-only systems (growth,
## feeding, nests, abilities...) read this and skip players without one.
var dragon: Dragon:
	get:
		return body as Dragon
## What this player's client has been told about (unused for the local player).
var interest := Interest.new()
var move_check: MoveCheck
## Maps the client's tick numbers to server ticks.
var clock := RemoteClock.new()

## Number of the last correction sent; reports made before the client saw
## it carry an older number and are ignored.
var correction_seq := 0
## Last accepted move: state, client tick (-1 = none since the last
## correction) and server tick when it arrived.
var last_state: DragonState
var last_client_tick := -1
var last_server_tick := 0

## Server tick when its vitals ran out of stamina (-1 = not exhausted).
var exhausted_tick := -1
## Smoothed rate (m/s) its reported flight rises at (MoveCheck.smooth_climb).
var air_climb := 0.0
## A human player's movement mode last tick (a jump is GROUND -> AIR).
var last_mode: int = DragonMode.GROUND

## Watches for hard landings (fall damage).
var fall := FallTracker.new()
## Downward speed (m/s) of the last landing from the air, for tests.
var last_fall_impact := 0.0
## Server tick when a dead dragon comes back (-1 = alive).
var respawn_tick := -1
var deaths := 0
## Its line: 1 for a new egg, one more each time it lives on as one of its
## young (BloodlineRules). Saved.
var generation := BloodlineRules.FIRST
## The dragon type it chose to play (the start menu's; Phase 31): its
## dragon may be another species or a hybrid after living on as its young.
## A new line starts as this. Saved.
var chosen := &""
## XP last sent to its client (-1 = never) and the server tick it went.
var sent_xp := -1.0
var sent_xp_tick := 0
## Its upgrade ranks changed since they were last sent to its client.
var upgrades_dirty := true

var reports := 0
var rejected_moves := 0
## Why the last rejected move was rejected (for the `net` command and tests).
var last_rejection := ""

## Digging: tick when the next bite is due, bites taken, bites refused.
var dig_ready_tick := 0
var digs := 0
var refused_digs := 0
var last_dig_refusal := ""

## Biting and clawing: tick when the next is allowed, counts, last result.
var bite_ready_tick := 0
var claw_ready_tick := 0
var bites := 0
var claws := 0
var last_bite := ""
var last_claw := ""
## Tail sweeps: tick when the next is allowed, count, last result.
var tail_ready_tick := 0
var tails := 0
var last_tail := ""
## Wing gusts: tick when the next is allowed, count, last result.
var gust_ready_tick := 0
var gusts := 0
var last_gust := ""
## Server: a push on its body (a gust, a tail sweep) its moves may show on
## top of its own speed (m/s) until this tick (MoveCheck.wind_slack).
var push_slack := 0.0
var push_slack_until := 0
## Sweeps of its that levelled the ground.
var levels := 0
## Bites and claw strikes of its that reached another dragon.
var dragon_hits := 0
## Server: bites, claws, breath passes and shots of its dragon that hit a
## human player (tests).
var human_hits := 0
## Parts it tore off dead dragons.
var parts_torn := 0
## Abilities: tick when the next shot is allowed, shots, last shot result,
## seconds spent breathing.
var ability_ready_tick := 0
var shots := 0
var last_shot := ""
var breath_seconds := 0.0
## Server: hits this player's ability made (animals and dragons, counted
## once per hit pass), what the last pass hit, and dig bites boosted by it.
var ability_hits := 0
var last_ability_hit := ""
var boosted_digs := 0
## Server: burning on this player's body (the burn damage is the
## server's; slow and push are the owner's, Dragon.effects).
var effects := StatusEffects.new()
## A status copy that was not all clear went to its client last.
var status_sent := false
## What it carries in its mouth: a food item or corpse id, or a living
## animal id (0 = nothing).
var carried_item := 0
var held_creature := 0
## Until this tick a released grip does not drop (the remote dragon's state
## may still be from before the press).
var grip_grace_tick := 0

## What the dragon ate or drank last while eating ("food:<id>", "water",
## "nothing"), for the `net` command and tests.
var last_feed := ""


func _init(p_peer_id: int, p_name: String, p_body: PlayerBody) -> void:
	peer_id = p_peer_id
	player_name = p_name
	body = p_body
	move_check = MoveCheck.for_body(p_body)
