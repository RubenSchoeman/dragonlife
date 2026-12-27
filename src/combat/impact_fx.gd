class_name ImpactFx
extends Node
## Shows melee impacts on this machine (every machine, a child of the
## session): the attacker's lunge and hit-stop, the target's flinch and
## hit-stop, and the camera shake when this machine's own body struck or was
## struck. The server sends the events (`Session.impact`). Looks only.
## See docs/design/attack_anims.md.

enum Target { BODY, CREATURE }

var session: Session
## Counters, for tests: impacts shown, flinches started (dragons and
## animals), hit-stops started, camera shakes added.
var shown := 0
var flinches := 0
var stops := 0
var shakes := 0
## The last shake's trauma, and the last impact's (target kind, id), for tests.
var last_trauma := 0.0
var last_target := Vector2i(-1, 0)
## [seconds left, attacker id, target kind, target id, health lost].
var _pending: Array = []


func _init(p_session: Session = null) -> void:
	session = p_session


## An impact arrived: shown when the attacker's strike reaches contact
## (AttackPose.contact), at once if that has passed.
func add(attacker_id: int, target_kind: int, target_id: int, lost: float, strike: int) -> void:
	var wait := AttackPose.contact(strike)
	var attacker: Dragon = session.dragons.get(attacker_id) if session != null else null
	if attacker != null and attacker.model != null:
		var t := attacker.model.animator.bite_time() if strike == AttackPose.Kind.BITE else attacker.model.animator.claw_time()
		if t >= 0.0:
			wait = ImpactRules.delay(wait, t)
	if wait <= 0.0:
		_show(attacker_id, target_kind, target_id, lost)
	else:
		_pending.append([wait, attacker_id, target_kind, target_id, lost])


func _process(delta: float) -> void:
	if _pending.is_empty():
		return
	var due: Array = []
	for p: Array in _pending:
		p[0] = float(p[0]) - delta
		if float(p[0]) <= 0.0:
			due.append(p)
	for p: Array in due:
		_pending.erase(p)
		_show(p[1], p[2], p[3], p[4])


func _show(attacker_id: int, target_kind: int, target_id: int, lost: float) -> void:
	if session == null:
		return
	shown += 1
	last_target = Vector2i(target_kind, target_id)
	var attacker: PlayerBody = session.bodies.get(attacker_id)
	var body: PlayerBody = session.bodies.get(target_id) if target_kind == Target.BODY else null
	var view: CreatureView = null
	if target_kind == Target.CREATURE and session.world != null and session.world.fauna_layer != null:
		view = session.world.fauna_layer.views.get(target_id)
	var target_at := Vector3.INF
	if body != null:
		target_at = body.global_position
	elif view != null:
		target_at = view.global_position
	var away := Vector3.ZERO
	if attacker != null and target_at != Vector3.INF:
		away = target_at - attacker.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.01 else Vector3.ZERO
	var stop := ImpactRules.stop(lost)
	var hard := ImpactRules.flinch(lost)
	var striker := attacker as Dragon
	if striker != null:
		stops += 1
		if striker.model != null:
			striker.model.animator.impact_lunge(ImpactRules.lunge(lost))
			striker.model.animator.hold(stop)
	var struck := body as Dragon
	if struck != null and not struck.is_dead():
		flinches += 1
		stops += 1
		if struck.model != null:
			var local := away.rotated(Vector3.UP, -struck.motion.yaw) if away != Vector3.ZERO else Vector3.BACK
			struck.model.animator.flinch(local, hard)
			struck.model.animator.hold(stop)
	elif view != null and not view.lying():
		flinches += 1
		view.flinch(away, hard)
	var me := session.local_body
	if me != null and (me == body or me == attacker):
		_shake(ImpactRules.shake(lost, me == body))


func _shake(trauma: float) -> void:
	shakes += 1
	last_trauma = trauma
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam is DragonCamera:
		(cam as DragonCamera).add_trauma(trauma)
