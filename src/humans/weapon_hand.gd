class_name WeaponHand
extends RefCounted
## What one human body holds and is doing with it: which weapon, a swing's
## timing, a bow's draw, a crossbow's reload, a block. Plain rules at a
## time `now` (seconds on one machine's clock); the server's hand of a
## player is the real one, the owner's own a prediction for its picture.
## See docs/design/human_player.md ("Part C").

## Seconds after a switch before the new weapon can attack.
const SWITCH_TIME := 0.5
## Seconds the attack pose shows after a shot (crossbow, bow loose).
const SHOT_POSE := 0.4

var weapons: Array[WeaponDef] = []
var index := 0
var blocking := false
## Crossbow: loaded and ready to shoot.
var loaded := true
## On a horse (Part D): only weapons usable there can be taken up.
var mounted := false
## A lance held couched (the attack key down).
var couched := false

## When the next attack may come.
var _ready_at := 0.0
## Bow: when the draw began (< 0: not drawing).
var _draw_from := -1.0
## Crossbow: loaded again at this time.
var _reload_at := 0.0
## The last attack's time and how long its pose shows.
var _attack_at := -100.0
var _attack_pose := 0.0
## The last time seen (for the state queries).
var _now := 0.0


func _init(p_weapons: Array[WeaponDef] = []) -> void:
	weapons = p_weapons


## The weapons of `ids` (unknown ones left out).
static func of(ids: Array[StringName]) -> WeaponHand:
	var list: Array[WeaponDef] = []
	for weapon_id in ids:
		var w := WeaponDef.by_id(weapon_id)
		if w != null:
			list.append(w)
	return WeaponHand.new(list)


## The weapon held (null: none carried).
func weapon() -> WeaponDef:
	return weapons[index] if index >= 0 and index < weapons.size() else null


## Moves the clock on (a crossbow loads).
func tick(now: float) -> void:
	_now = now
	if not loaded and now >= _reload_at:
		loaded = true


## Takes up weapon `i` (wraps; past one it cannot use now, to the next it
## can). Cancels a draw, a couch and a block.
func switch(i: int, now: float) -> void:
	tick(now)
	if weapons.is_empty():
		return
	i = usable_from(i)
	if i == index or i < 0:
		return
	index = i
	_draw_from = -1.0
	couched = false
	blocking = false
	_ready_at = maxf(_ready_at, now + SWITCH_TIME)
	var w := weapon()
	if w.reload and not loaded:
		_reload_at = maxf(_reload_at, now + w.draw_time)


## The first weapon from `i` on (wrapping) usable now (-1: none).
func usable_from(i: int) -> int:
	for k in weapons.size():
		var j := posmod(i + k, weapons.size())
		if weapons[j].usable(mounted):
			return j
	return -1


## Gets on or off a horse: a weapon it cannot use now is swapped for the
## next it can; a couch ends.
func set_mounted(on: bool, now: float) -> void:
	tick(now)
	mounted = on
	couched = false
	var w := weapon()
	if w != null and not w.usable(on):
		switch(index + 1, now)


## A couched lance struck: it comes up, and can be couched again after its swing time.
func lance_struck(now: float) -> void:
	tick(now)
	couched = false
	var w := weapon()
	_attacked(now, w.swing_time if w != null else 1.0, SHOT_POSE)


## The id of `weapon()`, or "" when none.
func weapon_id() -> StringName:
	var w := weapon()
	return w.id if w != null else &""


## The index of the weapon `p_id` (-1: not carried).
func find(p_id: StringName) -> int:
	for i in weapons.size():
		if weapons[i].id == p_id:
			return i
	return -1


## The attack key goes down: {"act": "swing" | "draw" | "shoot", "power"}
## or {"why": ...} when nothing happens.
func press(now: float) -> Dictionary:
	tick(now)
	var w := weapon()
	if w == null:
		return {"why": "no weapon"}
	if blocking:
		return {"why": "blocking"}
	if not w.usable(mounted):
		return {"why": "on a horse" if mounted else "on foot"}
	if now < _ready_at - 0.0001:
		return {"why": "too fast"}
	if w.couch:
		couched = true
		return {"act": "couch", "power": 1.0}
	if not w.is_ranged():
		_attacked(now, w.swing_time, w.swing_time)
		return {"act": "swing", "power": 1.0}
	if w.reload:
		if not loaded:
			return {"why": "reloading"}
		loaded = false
		_reload_at = now + w.draw_time
		_attacked(now, w.swing_time, SHOT_POSE)
		return {"act": "shoot", "power": 1.0}
	if _draw_from >= 0.0:
		return {"why": "drawing"}
	_draw_from = now
	return {"act": "draw", "power": 0.0}


## The attack key comes up: a bow looses ({"act": "shoot", "power":
## the draw share}) or {"why": ...}.
func release(now: float) -> Dictionary:
	tick(now)
	var w := weapon()
	if couched:
		couched = false
		return {"act": "raise"}
	if w == null or _draw_from < 0.0:
		return {"why": "not drawing"}
	var share := draw_share()
	_draw_from = -1.0
	if share + 0.0001 < w.min_draw:
		return {"why": "too short a draw"}
	_attacked(now, w.swing_time, SHOT_POSE)
	return {"act": "shoot", "power": share}


## Raises or lowers the guard. Returns whether it is blocking now.
func set_block(on: bool, now: float) -> bool:
	tick(now)
	var w := weapon()
	blocking = on and w != null and w.can_block() and _draw_from < 0.0
	return blocking


## Bow: how far it is drawn (0..1; 0 when not drawing).
func draw_share() -> float:
	var w := weapon()
	if _draw_from < 0.0 or w == null:
		return 0.0
	return clampf((_now - _draw_from) / maxf(w.draw_time, 0.01), 0.0, 1.0)


func is_drawing() -> bool:
	return _draw_from >= 0.0


## An attack's pose is showing.
func is_swinging() -> bool:
	return _now - _attack_at < _attack_pose


## Share (0..1) of the attack pose shown so far.
func swing_share() -> float:
	return clampf((_now - _attack_at) / maxf(_attack_pose, 0.01), 0.0, 1.0) if is_swinging() else 0.0


## Blocking or drawing: it walks, it does not run.
func slowed() -> bool:
	return blocking or is_drawing()


## Crossbow: seconds left to load (0: loaded).
func reload_left() -> float:
	return 0.0 if loaded else maxf(_reload_at - _now, 0.0)


## A line for the HUD: "Sword", "Bow: drawn 70 %", "Crossbow: reloading 2 s".
func describe() -> String:
	var w := weapon()
	if w == null:
		return "Unarmed"
	var text := w.display_name
	if blocking:
		text += ": blocking"
	elif couched:
		text += ": couched"
	elif not w.usable(mounted):
		text += " (on foot only)" if mounted else " (on a horse only)"
	elif is_drawing():
		text += ": drawn %d %%" % roundi(draw_share() * 100.0)
	elif w.reload:
		text += ": loaded" if loaded else ": reloading %.0f s" % ceilf(reload_left())
	return text


func _attacked(now: float, cooldown: float, pose: float) -> void:
	_ready_at = now + cooldown
	_attack_at = now
	_attack_pose = pose
