class_name HuntService
extends Node
## The hunt sense (H). Server: each player's sense (when it started, how
## long and far, the charge left after it), started on its request or
## refused, stopped on its request. This machine (with a screen): a press of
## the local dragon starts its own sense at once and asks the server; a
## press while it is on stops it, and what is left of it charges back
## slowly (owner request 2026-11-26; HuntRules.charge). While it lasts the animals and
## the NPC dragons that are not family within reach glow through the land
## (a shared overlay material). Nothing is sent to other players.
## Node `Session/Hunting` (`Session.hunting`). See docs/design/hunting.md.

## Glow colours: animals, dragons.
const ANIMAL_TINT := Color(1.0, 0.65, 0.2)
const DRAGON_TINT := Color(1.0, 0.2, 0.15)
## Seconds between looks for what is in reach (the glow itself is per frame).
const SCAN_EVERY := 0.25
## Seconds between the server's marking of animals in reach.
const SERVER_SCAN_EVERY := 0.5

const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, cull_back, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.65, 0.2, 1.0);
uniform float strength = 1.0;
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.95, 0.8), rim * rim * 0.6);
	ALPHA = clamp((0.55 + 0.45 * rim) * strength, 0.0, 1.0);
}
"""

static var _shader: Shader
static var _animal_material: ShaderMaterial
static var _dragon_material: ShaderMaterial

var session: Session
## Server: peer -> {started, seconds, reach, left, since} (server seconds;
## `left`: the charge held at `since`, after the sense; HuntRules.charge).
var senses := {}
## Server: peer -> {creature id: server seconds its mark lasts until}.
var marks := {}
## Senses started (server), for scenarios.
var started_count := 0
var refused_count := 0
var stopped_count := 0
var last_refusal := ""

## This machine's own sense (local seconds): when it started, how long and
## far, the charge it left and from when; -INF = none yet (fully charged).
var local_started := -INF
var local_seconds := 0.0
var local_reach := 0.0
var local_kept := 0.0
var local_since := -INF
## What glows now: creature id -> CreatureView, dragon net id -> Dragon.
var lit_animals := {}
var lit_dragons := {}
var _was_pressed := false
var _scan_in := 0.0
var _server_scan_in := 0.0


func _init(p_session: Session = null) -> void:
	session = p_session


## Seconds of game time on this machine (the local sense and its glow):
## physics ticks, so it keeps step with the server's sense under
## `--fixed-fps` and while the game hitches.
static func local_now() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


static func animal_material() -> ShaderMaterial:
	if _animal_material == null:
		_animal_material = make_glow_material(ANIMAL_TINT)
	return _animal_material


static func dragon_material() -> ShaderMaterial:
	if _dragon_material == null:
		_dragon_material = make_glow_material(DRAGON_TINT)
	return _dragon_material


## A new see-through glow overlay in `tint` (strength 0; the targeting
## highlight uses it too, TargetMarker).
static func make_glow_material(tint: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = GLOW_SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("strength", 0.0)
	return m


# --- Server -------------------------------------------------------------------

## Starts the sense of `peer`'s dragon ("" = started, else why not).
func try_start(peer: int, ignore_rest: bool = false) -> String:
	var player: NetPlayer = session.players.get(peer)
	if player == null or player.dragon == null:
		return "No dragon"
	var d := player.dragon
	var now := session.server_seconds()
	var s: Dictionary = senses.get(peer, {})
	var full := d.def.hunt_seconds
	var rate := HuntRules.refill_rate(full, d.def.hunt_cooldown)
	var have := full if ignore_rest else charge_of(s, now, full, rate)
	var why := HuntRules.refusal(d.is_egg(), d.is_dead(), have, full, rate)
	if why != "":
		refused_count += 1
		last_refusal = why
		return why
	senses[peer] = {"started": now, "seconds": have, "reach": d.def.hunt_range, "left": 0.0, "since": now + have}
	started_count += 1
	_server_scan_in = 0.0
	return ""


## Seconds of sense charged in the record `s` at `now` (no record: full).
static func charge_of(s: Dictionary, now: float, full: float, rate: float) -> float:
	if s.is_empty():
		return full
	return HuntRules.charge(now, s["started"], s["seconds"], s["left"], s["since"], full, rate)


## Stops `peer`'s sense if it is on (server): what is left of it stays and
## charges back from now.
func stop(peer: int) -> void:
	var s: Dictionary = senses.get(peer, {})
	if s.is_empty():
		return
	var now := session.server_seconds()
	var cut := HuntRules.stop(now, s["started"], s["seconds"])
	if float(cut[1]) <= 0.0:
		return
	s["seconds"] = cut[0]
	s["left"] = cut[1]
	s["since"] = now
	stopped_count += 1


## Whether `peer`'s sense is on now (server).
func is_hunting(peer: int) -> bool:
	var s: Dictionary = senses.get(peer, {})
	return not s.is_empty() and HuntRules.active(session.server_seconds(), s["started"], s["seconds"])


func forget(peer: int) -> void:
	senses.erase(peer)
	marks.erase(peer)


## Server: marks the animals within reach of every hunting player and drops
## marks that ran out (a few times a second).
func server_scan() -> void:
	var now := session.server_seconds()
	var sim := session.fauna.sim if session.fauna != null else null
	for peer: int in senses:
		var s: Dictionary = senses[peer]
		var player: NetPlayer = session.players.get(peer)
		if sim == null or player == null or player.dragon == null:
			continue
		if not HuntRules.active(now, s["started"], s["seconds"]):
			continue
		var until := HuntRules.mark_until(s["started"], s["seconds"])
		var from := player.body.global_position
		var mine: Dictionary = marks.get(peer, {})
		for c: Creature in sim.creatures.values():
			if c.health > 0.0 and not c.def.is_siege() and HuntRules.in_range(from, c.position, s["reach"]):
				mine[c.id] = until
		marks[peer] = mine
	for peer: int in marks:
		var mine: Dictionary = marks[peer]
		for id: int in mine.keys():
			if not HuntRules.marked(now, mine[id]):
				mine.erase(id)


## Server: whether `peer`'s hunt sense marked the animal `id`; the mark is
## used up (a kill counts once).
func take_mark(peer: int, id: int) -> bool:
	var mine: Dictionary = marks.get(peer, {})
	if not mine.has(id):
		return false
	var ok := HuntRules.marked(session.server_seconds(), mine[id])
	mine.erase(id)
	return ok


## Server: the peer that plays the dragon `net_id` (0 = none).
func peer_of_dragon(net_id: int) -> int:
	var d: Dragon = session.dragons.get(net_id)
	return d.owner_peer if d != null else 0


@rpc("any_peer", "call_remote", "reliable")
func request_hunt() -> void:
	if session.is_server():
		var peer := multiplayer.get_remote_sender_id()
		hunt_answer.rpc_id(peer, try_start(peer))


@rpc("any_peer", "call_remote", "reliable")
func request_stop_hunt() -> void:
	if session.is_server():
		stop(multiplayer.get_remote_sender_id())


## Client: the server refused (the local sense stops) or agreed ("").
@rpc("authority", "call_remote", "reliable")
func hunt_answer(why: String) -> void:
	if why != "":
		_refused_here(why)


# --- This machine -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if session != null and session.is_server() and not senses.is_empty():
		_server_scan_in -= delta
		if _server_scan_in <= 0.0:
			_server_scan_in = SERVER_SCAN_EVERY
			server_scan()
	var d := session.local_dragon if session != null else null
	if d == null:
		_was_pressed = false
		return
	var pressed := d.input.hunt
	if pressed and not _was_pressed:
		if local_active():
			stop_local()
		else:
			start_local(false)
	_was_pressed = pressed


## Starts this machine's own sense (a press of H, or the console with
## `ignore_rest`) and tells the server. Returns why not ("" = started).
func start_local(ignore_rest: bool) -> String:
	var d := session.local_dragon
	if d == null:
		return "No dragon"
	var now := local_now()
	var full := d.def.hunt_seconds
	var rate := HuntRules.refill_rate(full, d.def.hunt_cooldown)
	var have := full if ignore_rest else local_charge_seconds()
	var why := HuntRules.refusal(d.is_egg(), d.is_dead(), have, full, rate)
	if why != "":
		session.nesting.say(PackedStringArray([why]))
		return why
	if session.is_server():
		why = try_start(multiplayer.get_unique_id(), ignore_rest)
		if why != "":
			session.nesting.say(PackedStringArray([why]))
			return why
	else:
		request_hunt.rpc_id(1)
	local_started = now
	local_seconds = have
	local_reach = d.def.hunt_range
	local_kept = 0.0
	local_since = now + have
	_scan_in = 0.0
	return ""


## Stops this machine's sense (a second press of H) and tells the server;
## what is left of it charges back slowly.
func stop_local() -> void:
	var now := local_now()
	var cut := HuntRules.stop(now, local_started, local_seconds)
	if float(cut[1]) <= 0.0:
		return
	local_seconds = cut[0]
	local_kept = cut[1]
	local_since = now
	if session.is_server():
		stop(multiplayer.get_unique_id())
	else:
		request_stop_hunt.rpc_id(1)
	_clear()


## Seconds of sense charged on this machine now.
func local_charge_seconds() -> float:
	var d := session.local_dragon if session != null else null
	if d == null:
		return 0.0
	if local_started == -INF:
		return d.def.hunt_seconds
	var full := d.def.hunt_seconds
	return HuntRules.charge(local_now(), local_started, local_seconds, local_kept, local_since, full,
			HuntRules.refill_rate(full, d.def.hunt_cooldown))


## Share of a full sense charged now (0..1).
func local_charge() -> float:
	var d := session.local_dragon if session != null else null
	if d == null:
		return 0.0
	return clampf(local_charge_seconds() / maxf(d.def.hunt_seconds, 0.01), 0.0, 1.0)


func _refused_here(why: String) -> void:
	local_started = -INF
	session.nesting.say(PackedStringArray([why]))
	_clear()


func glow_now() -> float:
	return HuntRules.glow(local_now(), local_started, local_seconds)


## Whether this machine's sense is on.
func local_active() -> bool:
	return HuntRules.active(local_now(), local_started, local_seconds)


## [seconds of the sense left, seconds until one may start] on this machine.
func local_left() -> Array:
	var now := local_now()
	var on := maxf(local_started + local_seconds - now, 0.0) if local_active() else 0.0
	var d := session.local_dragon if session != null else null
	if on > 0.0 or d == null:
		return [on, 0.0]
	var full := d.def.hunt_seconds
	var rate := HuntRules.refill_rate(full, d.def.hunt_cooldown)
	return [0.0, maxf(full * HuntRules.MIN_START - local_charge_seconds(), 0.0) / maxf(rate, 0.001)]


func _process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(delta)
	PerfStats.since(&"hunt", t)


func _do_process(delta: float) -> void:
	var d := session.local_dragon if session != null else null
	var strength := HuntRules.glow(local_now(), local_started, local_seconds)
	if d == null or strength <= 0.0 or d.is_dead():
		if not lit_animals.is_empty() or not lit_dragons.is_empty():
			_clear()
		return
	animal_material().set_shader_parameter("strength", strength)
	dragon_material().set_shader_parameter("strength", strength)
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = SCAN_EVERY
		_scan(d)


## Lights what is within reach now and puts out what left it.
func _scan(d: Dragon) -> void:
	var from := d.global_position
	var animals := {}
	var layer := session.fauna.layer() if session.fauna != null else null
	if layer != null:
		for id: int in layer.views:
			var v: CreatureView = layer.views[id]
			if is_instance_valid(v) and HuntRules.in_range(from, v.global_position, local_reach) and not v.lying():
				animals[id] = v
	for id: int in lit_animals:
		if not animals.has(id) and is_instance_valid(lit_animals[id]):
			(lit_animals[id] as CreatureView).set_overlay(null)
	for id: int in animals:
		if not lit_animals.has(id):
			(animals[id] as CreatureView).set_overlay(animal_material())
	lit_animals = animals

	var dragons := {}
	var nest := session.nesting.nest_of(d.player_name)
	for other: Dragon in session.dragons.values():
		if other == d or other.owner_peer != 0 or other.model == null or other.is_dead():
			continue
		if not HuntRules.in_range(from, other.global_position, local_reach):
			continue
		if HuntRules.is_family(other.player_name, other.species.id, d.player_name, d.species.id, nest):
			continue
		dragons[other.net_id] = other
	for id: int in lit_dragons:
		var o: Dragon = lit_dragons[id]
		if not dragons.has(id) and is_instance_valid(o) and o.model != null:
			o.model.mesh_instance.material_overlay = null
	for id: int in dragons:
		if not lit_dragons.has(id):
			(dragons[id] as Dragon).model.mesh_instance.material_overlay = dragon_material()
	lit_dragons = dragons


func _clear() -> void:
	for v: Variant in lit_animals.values():
		if is_instance_valid(v):
			(v as CreatureView).set_overlay(null)
	for o: Variant in lit_dragons.values():
		if is_instance_valid(o) and (o as Dragon).model != null:
			(o as Dragon).model.mesh_instance.material_overlay = null
	lit_animals = {}
	lit_dragons = {}
