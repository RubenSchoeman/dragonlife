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
## Radius (m) of the ball a human on foot is hit as.
const HIT_RADIUS := 0.45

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
## The horse it rides (Part D; null: on foot), its size and health (the
## server's are real; the owner's copy comes with RideService.mounted).
var horse: FaunaDef
var horse_scale := 1.0
var horse_health := 0.0
## In-game days since it last came back (server; whole days give XP).
var days := 0.0
## The use key went down (RideService takes it).
var ride_pressed := false
## The horse drawn under it (null: on foot or no screen).
var horse_view: CreatureView

var _puppet_dead := false
## Another machine's body: seen lying knocked down (DragonState.down).
var _shown_down := false
var _no_input := DragonInput.new()
var _shown := DragonState.new()
var _attack_held := false
var _block_held := false
var _switch_held := false
var _use_held := false
var _shape: CollisionShape3D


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
	_shape = CollisionShape3D.new()
	_shape.name = "Body"
	_shape.shape = CapsuleShape3D.new()
	add_child(_shape)
	_fit_shape()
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
	if horse != null:
		_show_horse()


## Its capsule: a person's, or (mounted) one tall and wide enough for the horse.
func _fit_shape() -> void:
	if _shape == null:
		return
	var capsule := _shape.shape as CapsuleShape3D
	capsule.radius = RideRules.RADIUS if horse != null else def.radius
	capsule.height = horse.height * horse_scale + RideRules.RIDER_HEIGHT if horse != null else def.height
	_shape.position.y = capsule.height * 0.5


# --- Riding (Part D) ----------------------------------------------------------

func is_mounted() -> bool:
	return horse != null


## The horse's full health.
func horse_max() -> float:
	return horse.health_for(horse_scale) if horse != null else 0.0


## Gets on a horse of `p_def` (`health` < 0: full).
func mount_horse(p_def: FaunaDef, p_scale: float = 1.0, health: float = -1.0) -> void:
	horse = p_def
	horse_scale = p_scale
	horse_health = horse_max() if health < 0.0 else health
	motion.horse = p_def
	hand.set_mounted(true, clock())
	_fit_shape()
	_show_horse()


## Gets off (the horse is the caller's to put back).
func dismount_horse() -> void:
	horse = null
	horse_health = 0.0
	motion.horse = null
	hand.set_mounted(false, clock())
	_fit_shape()
	_show_horse()


## The horse's view under it and the riders' seats.
func _show_horse() -> void:
	if not is_inside_tree() or views.is_empty():
		return
	if horse_view != null and (horse == null or horse_view.def != horse):
		horse_view.queue_free()
		horse_view = null
	if horse != null and horse_view == null:
		horse_view = CreatureView.new(horse, horse_scale)
		horse_view.name = "Horse"
		horse_view.attached = true
		horse_view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(horse_view)
	var seat := RideRules.saddle_height(horse, horse_scale) if horse != null else 0.0
	for v in views:
		v.position.y = seat


## Raises the camera's orbit point (m) while mounted.
func camera_lift() -> float:
	return RideRules.saddle_height(horse, horse_scale) * 0.8 if horse != null else 0.0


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
	h.mounted = w.held == &"lance"
	return h


func _physics_process(delta: float) -> void:
	if not simulated:
		return
	var dead := vitals.dead
	_read_weapon_keys(dead or motion.is_down())
	motion.sprint_allowed = not vitals.exhausted and not dead and not hand.slowed()
	if not is_terrain_ready():
		return
	motion.step(_no_input if dead else input, is_on_floor(), submersion(), delta, wood())
	rotation.y = motion.yaw
	var knock := motion.knock_velocity()
	velocity = motion.velocity + knock
	floor_snap_length = FLOOR_SNAP if motion.mode == DragonMode.GROUND and knock == Vector3.ZERO else 0.0
	if horse != null:
		_refuse_deep_water()
	_shape.disabled = motion.hauling
	if motion.hauling:
		# Through the branches: no collision (ClimbRules.hauls).
		global_position += velocity * delta
		return
	move_and_slide()
	motion.velocity = velocity - knock


## A horse does not walk into water deeper than it wades.
func _refuse_deep_water() -> void:
	if world == null:
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 0.1:
		return
	var ahead := global_position + flat.normalized() * 1.5
	var deep := world.shape.water_depth_at(ahead.x, ahead.z)
	if deep > RideRules.wade_depth(horse, horse_scale) and deep > world.shape.water_depth_at(global_position.x, global_position.z):
		velocity.x = 0.0
		velocity.z = 0.0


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
	# The use key (the dig action: a human does not dig) gets on or off a horse.
	if input.dig and not _use_held and not dead:
		ride_pressed = true
	_use_held = input.dig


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
	s.clawing = hand.couched
	s.ride = RideRules.kind_index(horse)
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
	if is_knocked_down() and not is_dead():
		s.effects = StatusEffects.DOWN
	s.riding = horse != null and not is_dead()
	if s.riding and look.clawing:
		# A couched lance: the knights' charge pose.
		s.state = Creature.State.CHASE
		s.speed = maxf(s.speed, BipedPose.COUCH_SPEED + 0.1)
	var now := Time.get_ticks_msec() / 1000.0
	if horse_view != null:
		var hs := CreatureState.new()
		hs.id = net_id
		hs.speed = motion.horizontal_speed()
		hs.state = Creature.State.WANDER
		hs.health = 0.0 if is_dead() else 1.0
		horse_view.push(hs, now)
		if is_dead():
			s.riding = false
	view.push(s, now)


## Lying knocked down (a wing gust): its own motion's time where it is
## moved here, else what its owner last reported.
func is_knocked_down() -> bool:
	return motion.is_down() if simulated else _shown_down


## Standing on loaded ground.
func is_grounded() -> bool:
	return _ready_ticks >= READY_TICKS and motion.mode == DragonMode.GROUND and is_on_floor()


func is_dead() -> bool:
	return vitals.dead or (not simulated and _puppet_dead)


## Where its blows start from (the chest; in the saddle, above it).
func chest() -> Vector3:
	if horse != null:
		return global_position + Vector3.UP * (RideRules.saddle_height(horse, horse_scale) + RideRules.CHEST)
	return global_position + Vector3.UP * def.height * 0.68


## Its eyes (aiming).
func eye() -> Vector3:
	var up := def.height * 0.88
	if horse != null:
		up = RideRules.saddle_height(horse, horse_scale) + RideRules.CHEST + 0.25
	return global_position + Vector3.UP * up


## Where a shot leaves: before the eyes, a little forward along the look.
func shot_origin() -> Vector3:
	return eye() + WeaponRules.aim_direction(input.look_yaw, input.look_pitch) * 0.5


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
	s.clawing = look.clawing
	s.ride = look.ride
	s.down = is_knocked_down()
	return s


func apply_state(s: DragonState, _delta: float) -> void:
	global_position = s.position
	rotation.y = s.yaw
	motion.velocity = s.velocity
	motion.yaw = s.yaw
	motion.mode = s.mode
	_puppet_dead = s.dead
	_shown_down = s.down
	_shown.weapon = s.weapon
	_shown.biting = s.biting
	_shown.grip = s.grip
	_shown.breathing = s.breathing
	_shown.clawing = s.clawing
	_shown.ride = s.ride
	if shows_states and s.ride != RideRules.kind_index(horse):
		# Another's body: the horse it is seen on.
		var kind := RideRules.kind_of(s.ride)
		if kind == null:
			dismount_horse()
		else:
			mount_horse(kind)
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
	return HumanMotion.fastest_speed(def, horse)


## Half its height up from the feet.
## The ancient tree's wood near the body's middle, for climbing
## (AncientTreeSite.surface_at; empty: none near, or no world).
func wood() -> Dictionary:
	if world == null:
		return {}
	var mid := global_position + Vector3.UP * def.height * 0.5
	var tree := world.ancient_trees().covering(mid.x, mid.z)
	if tree == null:
		return {}
	return tree.surface_at(mid, def.radius)


## A climber rising faster than any tree allows is refused
## (ClimbRules.rate_ok; `climb`: smoothed metres risen a second).
## May be inside the ground: climbing in an ancient tree's haul zone
## (hauling up through its branches).
func may_be_inside(s: DragonState) -> bool:
	if s.mode != DragonMode.CLING or world == null:
		return false
	var tree := world.ancient_trees().covering(s.position.x, s.position.z)
	return tree != null and tree.in_haul_zone(buried_point(s.position))


func move_refusal(_exhausted_seconds: float, from: DragonState, to: DragonState, climb: float) -> String:
	if from.mode == DragonMode.CLING and to.mode == DragonMode.CLING and not ClimbRules.rate_ok(climb):
		return "climbing too fast"
	return ""


func buried_point(at: Vector3) -> Vector3:
	return at + Vector3.UP * def.height * 0.5


## Animals see a small body; castle humans see a friend (`human`).
func target_record() -> Dictionary:
	var length := horse.length * horse_scale if horse != null else LENGTH
	return {"id": net_id, "position": global_position, "length": length, "egg": false,
			"centre": hit_centre(), "velocity": motion.velocity, "human": true}


func hit_centre() -> Vector3:
	if horse != null:
		return global_position + Vector3.UP * horse.height * horse_scale * 0.6
	return global_position + Vector3.UP * def.height * 0.55


## Radius (m) of the ball a dragon's blows, breath and shots hit it as:
## its own on foot; mounted, the horse's (as an animal is hit).
func hit_radius() -> float:
	if horse != null:
		return horse.length * 0.4 * horse_scale
	return HIT_RADIUS


func body_size() -> float:
	return SIZE
