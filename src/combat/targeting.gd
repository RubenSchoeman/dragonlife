class_name Targeting
extends Node
## The local dragon's target (R), on this machine only: a press picks the
## best living thing in a cone round the aim dot (TargetRules: angle and
## distance, dragons first), a press on the target goes
## on to the next best, a press at nothing (or on the target with nothing
## else near) clears it. Before the press a TargetMarker highlights what a
## press would pick (`preview_kind`, `preview_id`) and the HUD says "[R] Target ...". The target is kept
## until it dies, leaves this machine's knowledge or goes past TargetRules.keep_range of the dragon's target_range (Keen senses widens both). With a screen the TargetMarker
## makes it glow (and puts a circle on the screen's edge while it is off screen). Candidates: animals and NPC humans (the host's FaunaSim, a
## client's FaunaService.last_states; not siege engines) and every other
## body (NPC dragons, players' dragons, human players). T opens the
## call wheel on a targeted dragon, the radial menu of emotes
## (EmoteRules.menu by the relation EmoteService knows), and closes it
## again; the bite button sends the one the mouse points at (`emote`). Node `Session/Targeting` (`Session.targeting`).
## See docs/design/kin.md, "Part c — plan" and "Task c2 — plan".

const CREATURE := &"creature"
const BODY := &"body"

var session: Session
## What is targeted: CREATURE (a fauna id) or BODY (a body's net id); &"" = nothing.
var kind: StringName = &""
var id := 0
## Presses that picked something, presses that cleared, targets dropped (tests).
var picked_count := 0
var cleared_count := 0
var dropped_count := 0
## Why the last target went ("tap", "dead", "far", "gone", "console").
var last_drop := ""
## With a screen: the circle on the target and the ring on what a press of R
## would target.
var marker: TargetMarker
## What a press of R would target now (kind, id; &"" = none: a press would
## clear the target or do nothing). Updated every PREVIEW_EVERY ticks.
var preview_kind: StringName = &""
var preview_id := 0
## Presses that went on to the next candidate (tests).
var cycled_count := 0
## With a screen: the menu drawn and the icons over emoting dragons.
var menu: RadialMenu
var icons: EmoteIcons
## The radial menu: open, its emotes (first at the top, clockwise) and the
## mouse's offset from its centre (px; the sector it points at is chosen).
var menu_open := false
var menu_items: Array[StringName] = []
var menu_cursor := Vector2.ZERO
## Menus opened, emotes sent, mating calls that could not start (tests).
var menus_opened := 0
var emotes_sent := 0
var calls_failed := 0

var _was_pressed := false
var _was_wheel := false
var _was_choosing := false
## The dragon (net id) the radial menu was opened for.
var _menu_for := 0
## The candidates and their ranking at the press.
var _press := {}
## "kind:id" of the targets presses went through since the last fresh pick.
var _round: Array[String] = []
var _ticks := 0
## Physics ticks between updates of the preview.
const PREVIEW_EVERY := 6
## A mating call waiting for its display to start: the emote, the target's
## net id, ticks waited.
var _call: StringName = &""
var _call_target := 0
var _call_ticks := 0
## Ticks a mating call waits for the display to start.
const CALL_WAIT := 6
## Farthest the menu's cursor goes from its centre (px).
const CURSOR_MAX := 140.0


func _init(p_session: Session = null) -> void:
	session = p_session


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		menu = RadialMenu.new(self)
		add_child(menu)
		icons = EmoteIcons.new(self)
		add_child(icons)
		marker = TargetMarker.new(self)
		add_child(marker)


func has_target() -> bool:
	return kind != &""


func clear(why: String) -> void:
	if kind == &"":
		return
	kind = &""
	id = 0
	last_drop = why
	if why == "tap":
		cleared_count += 1
	else:
		dropped_count += 1


func set_target(p_kind: StringName, p_id: int) -> void:
	kind = p_kind
	id = p_id


func _physics_process(_delta: float) -> void:
	var d := session.local_dragon if session != null else null
	if d == null or d.is_dead():
		clear("dead" if d != null else "gone")
		_was_pressed = false
		_was_wheel = false
		_was_choosing = false
		close_menu()
		_end_call(d)
		return
	var pressed := d.input.target
	if pressed and not _was_pressed:
		_on_press(d)
	_was_pressed = pressed
	if d.input.choose and not _was_choosing and menu_open:
		choose()
	_was_choosing = d.input.choose
	if d.input.call_wheel and not _was_wheel:
		toggle_menu()
	_was_wheel = d.input.call_wheel
	_check(d)
	_ticks += 1
	if not pressed and _ticks % PREVIEW_EVERY == 0:
		_update_preview(d)
	if menu_open and (not is_dragon_target() or id != _menu_for):
		close_menu()
	_wait_call(d)


## A press of T: closes the radial menu (nothing is sent), or opens it on
## the dragon targeted (said on the HUD when none is).
func toggle_menu() -> void:
	if menu_open:
		close_menu()
	elif not open_menu():
		session.nesting.say(PackedStringArray(["Target a dragon first (%s), then press %s to call to it." % [
				InputDefaults.key_name("target"), InputDefaults.key_name("call_wheel")]]))


## Sends the emote the radial menu's cursor points at and closes the menu;
## in the centre it does nothing.
func choose() -> void:
	var chosen := menu_choice()
	if chosen == &"":
		return
	close_menu()
	emote(chosen)


## Opens the radial menu on the target when it is a dragon with emotes for it.
func open_menu() -> bool:
	if not is_dragon_target():
		return false
	var items := EmoteRules.menu(session.emotes.relation_to(target_body()))
	if items.is_empty():
		return false
	menu_items.assign(items)
	menu_cursor = Vector2.ZERO
	menu_open = true
	_menu_for = id
	menus_opened += 1
	return true


func close_menu() -> void:
	menu_open = false
	menu_cursor = Vector2.ZERO


## Moves the menu's cursor by a mouse motion (px).
func move_cursor(by: Vector2) -> void:
	menu_cursor = (menu_cursor + by).limit_length(CURSOR_MAX)


## The emote the menu's cursor points at, or &"".
func menu_choice() -> StringName:
	var i := EmoteRules.sector(menu_cursor, menu_items.size())
	return menu_items[i] if menu_open and i >= 0 else &""


## Sends `emote` to the targeted dragon. A mating call first starts the
## display on the local dragon and is sent once it runs (said on the HUD
## when it cannot start). Returns whether it is under way.
func emote(e: StringName) -> bool:
	var d := session.local_dragon
	var b := target_body()
	if d == null or not (b is Dragon):
		return false
	if e == EmoteRules.MATING_CALL:
		_end_call(d)
		_call = e
		_call_target = b.net_id
		_call_ticks = 0
		d.input.display = true
		return true
	session.request_emote(e, b.net_id)
	emotes_sent += 1
	return true


## A mating call waiting for its display: sent once the display runs; given
## up after CALL_WAIT ticks.
func _wait_call(d: Dragon) -> void:
	if _call == &"":
		return
	_call_ticks += 1
	if d.display_anim > 0.0:
		session.request_emote(_call, _call_target)
		emotes_sent += 1
		_end_call(d)
	elif _call_ticks > CALL_WAIT:
		calls_failed += 1
		_end_call(d)
		session.nesting.say(PackedStringArray(["You can call only standing on the ground, rested."]))


func _end_call(d: Dragon) -> void:
	if _call != &"" and d != null:
		d.input.display = false
	_call = &""


## Targets the best candidate round `d`'s aim dot (TargetRules.rank).
## Returns whether it found something.
func pick(d: Dragon) -> bool:
	return _pick_from(ranked(d))


func _pick_from(r: Dictionary) -> bool:
	var order: PackedInt32Array = r["ranked"]
	if order.is_empty():
		return false
	_take(r["c"], order[0])
	_round = [_key(kind, id)]
	return true


## A press of R: on the target already held (in the cone) it goes on to the
## next; else the best candidate is targeted, or with none the target is
## cleared.
func _on_press(d: Dragon) -> void:
	_press = ranked(d)
	var order: PackedInt32Array = _press["ranked"]
	var current := index_of(_press["c"], kind, id)
	if has_target() and current >= 0 and order.has(current):
		_cycle()
	elif not _pick_from(_press):
		clear("tap")


## A press on the target held: the next candidate of the press (TargetRules.next),
## or none left (it clears).
func _cycle() -> void:
	var c: Dictionary = _press["c"]
	var order: PackedInt32Array = _press["ranked"]
	var n := TargetRules.next(order, index_of(c, kind, id), _visited(c))
	if n < 0:
		clear("tap")
		return
	var key_n := _key(c["kinds"][n], c["ids"][n])
	if _round.has(key_n):
		_round = [_key(kind, id)]  # round again
	_take(c, n)
	_round.append(key_n)
	cycled_count += 1


func _take(c: Dictionary, i: int) -> void:
	set_target(c["kinds"][i], c["ids"][i])
	picked_count += 1


## What a press of R would target now: the best candidate, or the next one
## when the dot is near the target held.
func _update_preview(d: Dragon) -> void:
	preview_kind = &""
	preview_id = 0
	var r := ranked(d)
	var c: Dictionary = r["c"]
	var order: PackedInt32Array = r["ranked"]
	if order.is_empty():
		return
	var n := order[0]
	var current := index_of(c, kind, id)
	if has_target() and current >= 0 and order.has(current):
		n = TargetRules.next(order, current, _visited(c))
		if n < 0:
			return
	preview_kind = c["kinds"][n]
	preview_id = c["ids"][n]


## The candidates round `d`'s aim dot: {"c": candidates, "ranked": their
## indices in the cone, best first}. No line-of-sight test: the marker
## shows what a press would pick, and a small rise grazed by the look must
## not hide what the player sees.
func ranked(d: Dragon) -> Dictionary:
	var ray := d.aim_ray()
	var c := candidates(d)
	var kinds: Array = c["kinds"]
	var ids: PackedInt32Array = c["ids"]
	var dragons := PackedByteArray()
	dragons.resize(kinds.size())
	for i in kinds.size():
		dragons[i] = 1 if kinds[i] == BODY and session.bodies.get(ids[i]) is Dragon else 0
	return {"c": c, "ranked": TargetRules.rank(ray, ray[0], c["centres"], c["radii"], dragons, d.def.target_range)}


## The index of (kind, id) among candidates `c`, or -1.
static func index_of(c: Dictionary, p_kind: StringName, p_id: int) -> int:
	if p_kind == &"":
		return -1
	var kinds: Array = c["kinds"]
	var ids: PackedInt32Array = c["ids"]
	for i in kinds.size():
		if kinds[i] == p_kind and ids[i] == p_id:
			return i
	return -1


## The indices among candidates `c` of the targets this round went through.
func _visited(c: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for key in _round:
		var parts := key.split(":")
		var i := index_of(c, StringName(parts[0]), int(parts[1]))
		if i >= 0:
			out.append(i)
	return out


static func _key(p_kind: StringName, p_id: int) -> String:
	return "%s:%d" % [p_kind, p_id]


## Targets the nearest living thing within the dragon's target range (console).
func pick_nearest(d: Dragon) -> bool:
	var c := candidates(d)
	var best := -1
	var best_dist := d.def.target_range
	var centres: PackedVector3Array = c["centres"]
	for i in centres.size():
		var dist := d.global_position.distance_to(centres[i])
		if dist < best_dist:
			best = i
			best_dist = dist
	if best < 0:
		return false
	set_target(c["kinds"][best], c["ids"][best])
	picked_count += 1
	return true


## Everything `d` could target: {kinds, ids, centres, radii}.
func candidates(d: Dragon) -> Dictionary:
	var kinds: Array[StringName] = []
	var ids := PackedInt32Array()
	var centres := PackedVector3Array()
	var radii := PackedFloat32Array()
	var fauna := session.fauna
	if fauna != null and fauna.sim != null:
		for c: Creature in fauna.sim.creatures.values():
			if c.def.behaviour == FaunaDef.SIEGE:
				continue
			kinds.append(CREATURE)
			ids.append(c.id)
			centres.append(CombatRules.centre(c))
			radii.append(CombatRules.radius(c))
	elif fauna != null:
		for cid: int in fauna.last_states:
			var def: FaunaDef = fauna.known.get(cid)
			if def == null or def.behaviour == FaunaDef.SIEGE:
				continue
			kinds.append(CREATURE)
			ids.append(cid)
			centres.append(_state_centre(cid, def))
			radii.append(def.length * 0.4 * _creature_scale(cid))
	for b: PlayerBody in session.bodies.values():
		if b == d or not is_instance_valid(b) or b.is_dead():
			continue
		kinds.append(BODY)
		ids.append(b.net_id)
		centres.append(body_centre(b))
		radii.append(body_radius(b))
	return {"kinds": kinds, "ids": ids, "centres": centres, "radii": radii}


## Drops the target when it is dead, gone or too far.
func _check(d: Dragon) -> void:
	if kind == &"":
		return
	var at := target_centre()
	if at == Vector3.INF:
		clear("gone")
	elif not TargetRules.keeps(d.global_position, at, target_alive(),
			TargetRules.keep_range(TargetRules.reach_to(is_dragon_target(), d.def.target_range))):
		clear("dead" if not target_alive() else "far")


## The body targeted (a Dragon or HumanBody), or null.
func target_body() -> PlayerBody:
	if kind != BODY:
		return null
	var b: PlayerBody = session.bodies.get(id)
	return b if is_instance_valid(b) else null


func is_dragon_target() -> bool:
	return target_body() is Dragon


func target_alive() -> bool:
	if kind == BODY:
		var b := target_body()
		return b != null and not b.is_dead()
	return kind == CREATURE and target_centre() != Vector3.INF


## The middle of the target's body, or INF when it is gone. `drawn`: where
## this machine draws it (smoothed, for the line), else where it is.
func target_centre(drawn: bool = false) -> Vector3:
	return centre_of(kind, id, drawn)


## The middle of the body (kind, id) as `target_centre`.
func centre_of(p_kind: StringName, p_id: int, drawn: bool = false) -> Vector3:
	if p_kind == BODY:
		var b: PlayerBody = session.bodies.get(p_id)
		return body_centre(b) if is_instance_valid(b) else Vector3.INF
	if p_kind != CREATURE:
		return Vector3.INF
	var fauna := session.fauna
	if fauna == null:
		return Vector3.INF
	var view := _view(p_id) if drawn else null
	if fauna.sim != null:
		var c: Creature = fauna.sim.creatures.get(p_id)
		if c == null:
			return Vector3.INF
		if view != null:
			return view.global_position + (CombatRules.centre(c) - c.position)
		return CombatRules.centre(c)
	var def: FaunaDef = fauna.known.get(p_id)
	if def == null or not fauna.last_states.has(p_id):
		return Vector3.INF
	if view != null:
		return view.global_position + Vector3.UP * _lift(def, view.creature_scale)
	return _state_centre(p_id, def)


## What the HUD calls the target ("Deer", a dragon's name or species), or "".
func target_name() -> String:
	return name_of(kind, id)


## What the HUD calls a candidate (kind, id), or "".
func name_of(p_kind: StringName, p_id: int) -> String:
	if p_kind == BODY:
		var b: PlayerBody = session.bodies.get(p_id)
		if not is_instance_valid(b):
			return ""
		if b is Dragon:
			var dr := b as Dragon
			var what := HybridRules.name_of(dr.species, dr.elements)
			return "%s (%s)" % [dr.player_name, what] if dr.owner_peer != 0 else what
		return b.player_name if b != null else ""
	if p_kind == CREATURE and session.fauna != null:
		var def: FaunaDef = session.fauna.known.get(p_id)
		if def == null and session.fauna.sim != null and session.fauna.sim.creatures.has(p_id):
			def = (session.fauna.sim.creatures[p_id] as Creature).def
		if def != null:
			return def.display_name if not def.display_name.is_empty() else String(def.id).capitalize()
	return ""


static func body_centre(b: PlayerBody) -> Vector3:
	if b is Dragon:
		var dr := b as Dragon
		return CombatRules.dragon_centre(dr.def, dr.global_position)
	if b is HumanBody:
		return (b as HumanBody).hit_centre()
	return b.global_position + Vector3.UP


static func body_radius(b: PlayerBody) -> float:
	if b is Dragon:
		return CombatRules.dragon_radius((b as Dragon).def)
	if b is HumanBody:
		return (b as HumanBody).hit_radius()
	return 0.5


## The drawn animal or human of creature `cid` on this machine, or null.
func view_of(cid: int) -> CreatureView:
	return _view(cid)


func _view(cid: int) -> CreatureView:
	var layer := session.fauna.layer() if session.fauna != null else null
	if layer == null:
		return null
	var v: CreatureView = layer.views.get(cid)
	return v if is_instance_valid(v) else null


func _creature_scale(cid: int) -> float:
	var v := _view(cid)
	return v.creature_scale if v != null else 1.0


static func _lift(def: FaunaDef, s: float) -> float:
	return 0.0 if def.behaviour == FaunaDef.FISH else def.height * 0.5 * s


func _state_centre(cid: int, def: FaunaDef) -> Vector3:
	var st: CreatureState = session.fauna.last_states[cid]
	return st.position + Vector3.UP * _lift(def, _creature_scale(cid))
