class_name LightningView
extends Node3D
## Draws lightning strikes the server sent (client only): the bolt
## (LightningBolt, camera-facing ribbons, unshaded white) flickering
## for BOLT_SECONDS, a flash of the sky and ambient light (SkyRig.flash; no
## real light: a new light hitches the frame while its shaders compile), and thunder after distance / SPEED_OF_SOUND: a crack near,
## a rolling rumble far, quieter with distance. See docs/design/storms.md.

const BOLT_SECONDS := 0.35
## Times (s) the bolt is drawn: on, off, on, off, ... (a flicker).
const FLICKER: Array[float] = [0.0, 0.07, 0.11, 0.19, 0.23, BOLT_SECONDS]
const SPEED_OF_SOUND := 343.0
## Thunder is a crack within this (m), a rumble beyond.
const CRACK_RANGE := 1200.0
## Nothing is heard beyond this (m).
const HEAR_RANGE := 14000.0
## The sky flashes fully within this (m), not at all beyond FLASH_RANGE.
const FLASH_NEAR := 1500.0
const FLASH_RANGE := 9000.0
## The cloud base bolts come from (m above sea level).
const CLOUD_BASE := 450.0

var world: World
var cues: SoundCues
## Strikes drawn, and thunder sounds played (tests, console).
var drawn := 0
var thunders := 0
## Seconds until the last strike's thunder is heard (-1: none waiting).
var last_thunder_delay := -1.0

var _material := StandardMaterial3D.new()
var _bolts: Array[Dictionary] = []  # {node, age}
var _thunder: Array[Dictionary] = []  # {at: seconds left, id, loudness}


func _init(p_world: World = null, p_cues: SoundCues = null) -> void:
	world = p_world
	cues = p_cues
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.albedo_color = Color(0.94, 0.96, 1.0)
	_material.disable_fog = true


func _process(delta: float) -> void:
	for b: Dictionary in _bolts.duplicate():
		b["age"] = float(b["age"]) + delta
		b["frames"] = int(b["frames"]) + 1
		var age: float = b["age"]
		var node: MeshInstance3D = b["node"]
		# Seen for at least its first frames, however long a frame takes.
		var on := int(b["frames"]) <= 2
		for i in range(0, FLICKER.size() - 1, 2):
			on = on or (age >= FLICKER[i] and age < FLICKER[i + 1])
		node.visible = on
		if age > BOLT_SECONDS:
			node.queue_free()
			_bolts.erase(b)
	if world != null and world.sky != null:
		world.sky.flash = move_toward(world.sky.flash, 0.0, delta * 4.0)
	for t: Dictionary in _thunder.duplicate():
		t["at"] = float(t["at"]) - delta
		if float(t["at"]) <= 0.0:
			_thunder.erase(t)
			if cues != null and cues.play_flat(t["id"], t["loudness"]):
				thunders += 1


func bolts_showing() -> int:
	return _bolts.size()


## A strike came down at `at`: draw it and send its thunder on its way.
func strike(at: Vector3, bolt_seed: int) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam != null else at
	var dist := eye.distance_to(at)
	drawn += 1
	if dist <= HEAR_RANGE:
		var id := &"thunder_crack" if dist < CRACK_RANGE else &"thunder_rumble"
		var loud := clampf(1.0 - dist / HEAR_RANGE, 0.0, 1.0)
		last_thunder_delay = dist / SPEED_OF_SOUND
		_thunder.append({"at": last_thunder_delay, "id": id, "loudness": sqrt(loud)})
	if world != null and world.sky != null:
		var f := 1.0 - smoothstep(FLASH_NEAR, FLASH_RANGE, dist)
		world.sky.flash = maxf(world.sky.flash, f)
	if cam == null or dist > CloudLayer.FADE_END + 2000.0:
		return
	var node := MeshInstance3D.new()
	node.mesh = _bolt_mesh(LightningBolt.points(bolt_seed, at, maxf(CLOUD_BASE, at.y + 120.0)), eye)
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_bolts.append({"node": node, "age": 0.0, "frames": 0})


## Ribbons along the lines, turned to face `eye`, wide enough to be seen
## from afar (the main channel twice as wide as a fork).
static func _bolt_mesh(lines: Array[PackedVector3Array], eye: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for li in lines.size():
		var line := lines[li]
		var base := 2.0 if li == 0 else 1.0
		for i in line.size() - 1:
			var a := line[i]
			var b := line[i + 1]
			var along := (b - a).normalized()
			var mid := (a + b) * 0.5
			var side := along.cross((eye - mid).normalized()).normalized()
			var w := maxf(base, eye.distance_to(mid) * 0.004 * base)
			# Forks thin out toward their ends.
			if li > 0:
				w *= 1.0 - float(i) / line.size()
			var sa := side * w * 0.5
			st.add_vertex(a - sa)
			st.add_vertex(a + sa)
			st.add_vertex(b + sa)
			st.add_vertex(a - sa)
			st.add_vertex(b + sa)
			st.add_vertex(b - sa)
	return st.commit()
