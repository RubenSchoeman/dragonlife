class_name MoveLog
extends Node
## Debug: writes the local dragon's movement every drawn frame to a CSV file
## (`user://movelog.csv`), to find movement glitches the owner sees in play
## (fix/movement-smoothness: the 180° spin running uphill). Started with
## `--movelog` on the command line or the console command `movelog on`.
## Columns: see HEADER. Angles in radians; the drawn heading/pitch are the
## model's body pivot as drawn (interpolated body × the animator's pose).

const PATH := "user://movelog.csv"
const HEADER := "t,frame,tick,x,y,z,vx,vy,vz,mode,on_floor,yaw,drawn_yaw,drawn_pitch,drawn_up_y,look_yaw,look_pitch,cam_yaw,cam_level,move_x,move_y,sprint,flap,turn_rate,body_pitch,body_roll,cling,surf_nx,surf_ny,surf_nz,surf_gap,surf_step,surf_step_rise,surf_ledge,climb_nx,climb_ny,climb_nz,mantling,cooldown"

var dragon: Dragon
var camera: DragonCamera
var _file: FileAccess
var _start_usec := 0


func _init(p_dragon: Dragon = null, p_camera: DragonCamera = null) -> void:
	dragon = p_dragon
	camera = p_camera


func _ready() -> void:
	_file = FileAccess.open(PATH, FileAccess.WRITE)
	if _file == null:
		push_error("movelog: cannot write %s" % PATH)
		return
	_file.store_line(HEADER)
	_start_usec = Time.get_ticks_usec()
	print("[movelog] writing %s" % ProjectSettings.globalize_path(PATH))


func _exit_tree() -> void:
	if _file != null:
		_file.flush()
		_file = null


func _process(_delta: float) -> void:
	if _file == null or dragon == null or not is_instance_valid(dragon):
		return
	var m := dragon.motion
	var p := dragon.global_position
	var v := m.velocity
	var drawn_yaw := NAN
	var drawn_pitch := NAN
	var drawn_up := NAN
	var body_pitch := NAN
	var body_roll := NAN
	var cling := NAN
	if dragon.model != null:
		var a := dragon.model.animator
		var b := dragon.get_global_transform_interpolated().basis * dragon.model.transform.basis * dragon.model.pivot.basis
		var f := -b.z
		drawn_yaw = atan2(-f.x, -f.z)
		drawn_pitch = asin(clampf(f.normalized().y, -1.0, 1.0))
		drawn_up = b.y.normalized().y
		body_pitch = a.body_pitch
		body_roll = a.body_roll
		cling = a._cling
	var s := m.surface
	var sn: Vector3 = s.get("normal", Vector3.ZERO) if not s.is_empty() else Vector3.ZERO
	var cn := m.climb_normal
	var cols := [
		"%.3f" % ((Time.get_ticks_usec() - _start_usec) / 1000000.0), Engine.get_process_frames(), Engine.get_physics_frames(),
		"%.2f" % p.x, "%.2f" % p.y, "%.2f" % p.z, "%.2f" % v.x, "%.2f" % v.y, "%.2f" % v.z,
		DragonMode.NAMES[m.mode], int(dragon.is_on_floor()),
		"%.3f" % m.yaw, "%.3f" % drawn_yaw, "%.3f" % drawn_pitch, "%.3f" % drawn_up,
		"%.3f" % dragon.input.look_yaw, "%.3f" % dragon.input.look_pitch,
		"%.3f" % (camera.yaw if camera != null else NAN), int(camera.frame.is_level()) if camera != null else -1,
		"%.2f" % dragon.input.move.x, "%.2f" % dragon.input.move.y, int(dragon.input.sprint), int(dragon.input.flap),
		"%.3f" % m.turn_rate, "%.3f" % body_pitch, "%.3f" % body_roll, "%.2f" % cling,
		"%.3f" % sn.x, "%.3f" % sn.y, "%.3f" % sn.z, "%.2f" % float(s.get("gap", NAN)),
		"%.2f" % float(s.get("step", NAN)), "%.2f" % float(s.get("step_rise", NAN)), int(bool(s.get("ledge", false))),
		"%.3f" % cn.x, "%.3f" % cn.y, "%.3f" % cn.z, int(m.mantling()), "%.2f" % m._climb_cooldown,
	]
	_file.store_line(",".join(cols.map(func(c: Variant) -> String: return str(c))))


## Console `movelog [on|off]` on `main` (the local dragon and camera).
static func register(main: Main) -> void:
	DebugConsole.register("movelog", func(a: PackedStringArray) -> String:
		var on := a.is_empty() or a[0] != "off"
		var old := main.get_node_or_null("MoveLog")
		if old != null:
			old.queue_free()
		if not on:
			return "Movement log stopped"
		var d := main.controller.dragon if main.controller != null else null
		if d == null:
			return "No dragon to log"
		start(main, d, main.dragon_camera)
		return "Logging movement to %s" % ProjectSettings.globalize_path(PATH),
		"movelog [on|off]: write the dragon's movement every frame to user://movelog.csv")


static func start(main: Node, d: Dragon, cam: DragonCamera) -> MoveLog:
	var log := MoveLog.new(d, cam)
	log.name = "MoveLog"
	main.add_child(log)
	return log
