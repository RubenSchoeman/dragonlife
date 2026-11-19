class_name HumanBody
extends PlayerBody
## A human a player plays: a soldier on foot who walks, runs, jumps and
## swims (HumanMotion), with vitals like a dragon's (HumanPlayerDef). Thin
## wrapper: drawn as a garrison human of its `look` (a CreatureView fed
## its own state). Origin on the ground under the feet; forward is −Z.
## See docs/design/human_player.md ("Part B").

const LAYER_TERRAIN := 1
const LAYER_CREATURES := 2
const FLOOR_SNAP := 0.4
## Size next to an adult dragon (blood, sounds).
const SIZE := 0.3
## How long it is to an animal (FaunaSim's dragon length).
const LENGTH := 0.5

var def: HumanPlayerDef
var motion: HumanMotion
## Its weapons and what it does with them (Part C). The server's is the
## real one; its owner's a prediction for the picture.
var hand: WeaponHand
## Attack, block and switch requests from its input, for WeaponService:
## {"do": "press" | "release" | "block" | "switch", "on", "index"}.
var weapon_intents: Array[Dictionary] = []
## Another client's puppet: shows the weapon state it receives instead of
## its own hand's.
var shows_states := false
## The view of the weapon held (null on a headless server).
var view: CreatureView
## One view per carried weapon (its look with that weapon).
var views: Array[CreatureView] = []

var _puppet_dead := false
var _no_input := DragonInput.new()
var _shown := DragonState.new()
var _attack_held := false
var _block_held := false
var _switch_held := false


func _init(p_def: HumanPlayerDef = null, p_world: World = null) -> void:
	def = p_def if p_def != null else HumanPlayerDef.default_def()
	world = p_world
	motion = HumanMotion.new(def)
	vitals = Vitals.new(def)
	hand = WeaponHand.of(def.weapons)


## This machine's clock for weapon timing (s).
static func clock() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON if World.has_visuals() else Node.PHYSICS_INTERPOLATION_MODE_OFF
	collision_layer = LAYER_CREATURES
	collision_mask = LAYER_TERRAIN
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = FLOOR_SNAP
	var capsule := CapsuleShape3D.new()
	capsule.radius = def.radius
	capsule.height = def.height
	var shape := CollisionShape3D.new()
	shape.name = "Body"
	shape.shape = capsule
	shape.position.y = def.height * 0.5
	add_child(shape)
	if World.has_visuals():
		var look := HumanDef.by_id(def.look)
		if look != null:
			var looks: Array[HumanDef] = []
			for w in hand.weapons:
				looks.append(armed_look(look, w))
			if looks.is_empty():
				looks.append(look)
			for i in looks.size():
				var v := CreatureView.new(looks[i])
				v.name = "Model" if i == 0 else "Model%d" % i
				v.attached = true
				v.visible = i == 0
				v.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				add_child(v)
				views.append(v)
			view = views[0]


## Its look holding weapon `w`: the mesh in the hand, a shield or not, the
## missile (a bow's draw pose) and the swing's length.
static func armed_look(look: HumanDef, w: WeaponDef) -> HumanDef:
	var h := look.duplicate() as HumanDef
	# Its own id: meshes are cached by id (CreatureMeshBuilder).
	h.id = StringName("%s+%s" % [look.id, w.id])
	h.weapon = w.held
	h.foot_weapon = &""
	h.shield = w.shield
	h.missile = w.missile
	h.attack_interval = w.swing_time
	return h


func _physics_process(delta: float) -> void:
	if not simulated:
		return
	var dead := vitals.dead
	_read_weapon_keys(dead)
	motion.sprint_allowed = not vitals.exhausted and not dead and not hand.slowed()
	if not is_terrain_ready():
		return
	motion.step(_no_input if dead else input, is_on_floor(), submersion(), delta)
	rotation.y = motion.yaw
	velocity = motion.velocity
	floor_snap_length = FLOOR_SNAP if motion.mode == DragonMode.GROUND else 0.0
	move_and_slide()
	motion.velocity = velocity


## Edges of the attack (Mouse 1), block (Mouse 2) and switch keys become
## weapon intents (the body its owner moves).
func _read_weapon_keys(dead: bool) -> void:
	var attack := input.bite and not dead
	var block := input.claw and not dead
	if attack != _attack_held:
		weapon_intents.append({"do": "press" if attack else "release"})
		_attack_held = attack
	if block != _block_held:
		weapon_intents.append({"do": "block", "on": block})
		_block_held = block
	if input.switch_weapon and not _switch_held and not dead:
		weapon_intents.append({"do": "switch", "index": hand.index + 1})
	_switch_held = input.switch_weapon


## The weapon state it shows: its hand's, or a puppet's received one.
func weapon_look() -> DragonState:
	if shows_states:
		return _shown
	hand.tick(clock())
	var s := DragonState.new()
	s.weapon = hand.index
	s.biting = hand.is_swinging()
	s.grip = hand.blocking
	s.breathing = hand.is_drawing()
	return s


func _process(_delta: float) -> void:
	if views.is_empty():
		return
	var look := weapon_look()
	var i := clampi(look.weapon, 0, views.size() - 1)
	if views[i] != view:
		view.visible = false
		view = views[i]
		view.visible = true
	var w := hand.weapons[i] if i < hand.weapons.size() else null
	var s := CreatureState.new()
	s.id = net_id
	s.speed = motion.horizontal_speed()
	s.state = Creature.State.SWIM if motion.mode == DragonMode.SWIM else Creature.State.WANDER
	view.hold_attack = -1.0
	view.guard = look.grip and not is_dead()
	if w != null and not is_dead() and motion.mode != DragonMode.SWIM:
		if look.breathing:
			# A bow drawn: the shot pose held at the draw.
			s.state = Creature.State.SHOOT
			view.hold_attack = BipedPose.BOW_RELEASE * (hand.draw_share() if not shows_states else 1.0)
		elif look.biting:
			s.state = Creature.State.SHOOT if w.is_ranged() else Creature.State.ATTACK
			if w.is_ranged():
				view.hold_attack = BipedPose.BOW_RELEASE + BipedPose.BOW_SNAP * 0.5
	s.health = 0.0 if is_dead() else 1.0
	view.push(s, Time.get_ticks_msec() / 1000.0)


## Standing on loaded ground.
func is_grounded() -> bool:
	return _ready_ticks >= READY_TICKS and motion.mode == DragonMode.GROUND and is_on_floor()


func is_dead() -> bool:
	return vitals.dead or (not simulated and _puppet_dead)


## Where its blows start from (the chest).
func chest() -> Vector3:
	return global_position + Vector3.UP * def.height * 0.68


## Where a shot leaves: before the eyes, a little forward along the look.
func shot_origin() -> Vector3:
	return global_position + Vector3.UP * def.height * 0.88 + WeaponRules.aim_direction(input.look_yaw, input.look_pitch) * 0.5


## Hands at the ground a step in front (picking food up, scooping water).
func mouth() -> Vector3:
	return global_position + Vector3(-sin(motion.yaw), 0.0, -cos(motion.yaw)) * 0.5 + Vector3.UP * 0.3


# --- PlayerBody ---------------------------------------------------------------

func body_kind() -> StringName:
	return KIND_HUMAN


func capture_state(id: int) -> DragonState:
	var s := DragonState.new()
	s.id = id
	s.position = global_position
	s.velocity = motion.velocity
	s.yaw = motion.yaw
	s.look_yaw = input.look_yaw
	s.look_pitch = input.look_pitch
	s.mode = motion.mode
	s.flapping = motion.jumped
	s.eating = input.eat and not is_dead()
	s.dead = is_dead()
	var look := weapon_look()
	s.weapon = look.weapon
	s.biting = look.biting
	s.grip = look.grip
	s.breathing = look.breathing
	return s


func apply_state(s: DragonState, _delta: float) -> void:
	global_position = s.position
	rotation.y = s.yaw
	motion.velocity = s.velocity
	motion.yaw = s.yaw
	motion.mode = s.mode
	_puppet_dead = s.dead
	_shown.weapon = s.weapon
	_shown.biting = s.biting
	_shown.grip = s.grip
	_shown.breathing = s.breathing
	input.look_yaw = s.look_yaw
	input.look_pitch = s.look_pitch


func apply_correction(s: DragonState) -> void:
	teleport(s.position, s.yaw)
	motion.mode = s.mode
	motion.velocity = s.velocity


func teleport(pos: Vector3, p_yaw: float = NAN) -> void:
	if is_nan(p_yaw):
		p_yaw = motion.yaw
	global_position = pos
	motion.velocity = Vector3.ZERO
	motion.yaw = p_yaw
	rotation.y = p_yaw
	velocity = Vector3.ZERO
	_ready_ticks = 0
	waiting_ticks = 0
	reset_physics_interpolation()


func heading() -> float:
	return motion.yaw


func fastest_speed() -> float:
	return HumanMotion.fastest_speed(def)


## Half its height up from the feet.
func buried_point(at: Vector3) -> Vector3:
	return at + Vector3.UP * def.height * 0.5


## Animals see a small body; castle humans see a friend (`human`).
func target_record() -> Dictionary:
	return {"id": net_id, "position": global_position, "length": LENGTH, "egg": false,
			"centre": hit_centre(), "velocity": motion.velocity, "human": true}


func hit_centre() -> Vector3:
	return global_position + Vector3.UP * def.height * 0.55


func body_size() -> float:
	return SIZE
