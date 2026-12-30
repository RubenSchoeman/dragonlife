class_name Dragon
extends PlayerBody
## A dragon in the world. Thin wrapper: the rules are in DragonMotion, the
## look in DragonModel. Origin is on the ground under the body; forward is -Z.
## Whoever controls it writes `input` every physics tick.

## Physics layers: 1 = terrain, 2 = creatures.
const LAYER_TERRAIN := 1
const LAYER_CREATURES := 2
const FLOOR_SNAP := 0.6
## Seconds the bite, claw and tail flags stay up (long enough for a
## snapshot to carry them; the animator runs each strike's whole course).
const BITE_ANIM := 0.3
const CLAW_ANIM := 0.35
const TAIL_ANIM := 0.4
const GUST_ANIM := 0.45
## Seconds a courtship display lasts (it stands still meanwhile), and
## seconds after one before the next may start.
const DISPLAY_ANIM := 1.6
const DISPLAY_REST := 0.5

## Its numbers grown to its stage (GrowthRules.grown_def; same id as the
## species) with its upgrades (UpgradeRules.apply). Everything that moves,
## feeds or fights reads this.
var def: DragonDef
## The species as written in content (an adult).
var species: DragonDef
## Its life stage (server decides; see docs/design/life_cycle.md).
var stage: GrowthStageDef
## In-game days since its egg was laid (advanced by the server).
var age_days := 0.0
## Its species' ability (from `def.ability`; null = none). The `ability`
## command can change it for tests.
var ability: AbilityDef
## Its elements (Phase 31): one (its species', a pure dragon) or two (a
## hybrid; LineageRules). See docs/design/kin.md.
var elements: Array[StringName] = []
var motion: DragonMotion
## Slowed or pushed by another dragon's ability. The owner's machine moves
## the dragon, so it keeps these (the server sends them hits it decides);
## burning is the server's (NetPlayer.effects).
var effects := StatusEffects.new()
## The slow of the ground patch it stands in (1 = none) and whether that
## patch chills (frozen on the HUD), as of its last tick.
var patch_slow := 1.0
var patch_cold := false
## The HUD's predicted cooldown sweeps for bite, claw and a projectile
## ability (owner's machine; docs/design/rpg_hud.md).
var cooldowns := ActionCooldowns.new()
## Null on a headless server, and while it is an egg.
var model: DragonModel
## Its eyes' glow in the dark (only with a screen).
var eyes: DragonEyes
## The local player's night vision (Main sets it; null for other dragons).
var night_vision: NightVision
## Drawn instead of `model` while it is an egg (null on a headless server).
var egg_model: EggModel
## An egg being rocked (movement keys held; puppets: the network flag).
var wobbling := false
## Its body sounds (null without a screen unless a scenario added them).
var sounds: DragonSounds

## A test autopilot (console `circle`): while set, it flies the dragon and
## the flight rules are skipped. Null = flown by its input as usual.
var autopilot: CircleFlight = null
## Biting the terrain this tick (drives the dig animation; sent to others).
var digging := false
## Head down eating or drinking this tick (sent to others; the server
## decides what, if anything, is eaten).
var eating := false
## Seconds left of the bite / claw animation (set on a press; puppets from
## the network state).
var bite_anim := 0.0
var claw_anim := 0.0
var tail_anim := 0.0
var gust_anim := 0.0
## Seconds left of a courtship display (simulated dragons: started on a
## press of the display key; puppets: the network flag; NPCs: their
## service).
var display_anim := 0.0
## This tick a display began (simulated dragons).
var display_pressed := false
## This tick the bite / claw key went down (simulated dragons; the Session
## turns them into requests to the server).
var bite_pressed := false
var claw_pressed := false
var tail_pressed := false
## This tick the tail key went down while resting on a surface or asleep:
## it sleeps or wakes instead of sweeping (DragonSleep; the server decides).
var sleep_pressed := false
var gust_pressed := false
## Breathing its breath ability this tick (ability key held, alive, bar not
## empty as far as this machine knows; puppets: the network flag).
var breathing := false
## This tick the ability key went down (simulated dragons; a projectile
## ability turns it into a request to the server).
var ability_pressed := false
## Times the key was pressed with too little in the bar (the owner's screen
## shows a puff).
var fizzles := 0
## Whether there is an animal or food in reach to bite, and the plain tree
## trunk nearest a point within a reach (FloraFinder.nearest_trunk's record;
## empty: none), to climb (set by the Session; plain functions of this dragon).
var has_bite_target: Callable
var find_trunk: Callable
## Climbs steep surfaces when walked or flown into (a player's dragon; NPC
## pilots do not climb yet). See docs/design/climbing.md.
var climbs := false
## The wall the body was pressed against in the last move (zero: none).
var _wall_normal := Vector3.ZERO
## Puppets: the normal of the surface it is seen climbing (posing only).
var _puppet_climb_normal := Vector3.ZERO
var _ceiling_normal := Vector3.ZERO
## Climbing: the spots the surface rays hit last tick ({point, normal}),
## measured again this tick (Dragon._climb_surface).
var _last_hits: Array[Dictionary] = []
## Topping out: how far the body has tipped onto the ledge (0..1).
var _mantle_tip := 0.0
## Another player's dragon: resting / asleep, from its network state.
var _puppet_resting := false
var _puppet_asleep := false

## Puppets only: the last network state said this dragon is dead.
var _puppet_dead := false
## What a dead dragon is "asked" to do: nothing.
var _no_input := DragonInput.new()
var _bite_was := false
var _claw_was := false
var _tail_was := false
var _gust_was := false
## Seconds into the drawn gust last frame (its dust goes at the contact).
var _gust_seen := -1.0
var _ability_was := false
var _display_was := false
var _display_rest := 0.0
## The key was held with (too) little in the bar: no breath until it is let
## go, so a held key does not sputter on the bar's slow trickle back.
var _breath_spent := false
## The egg drawn here was seen dead (its broken shell has been left).
var _egg_broken := false


## The storm's wind on it this tick (m/s; zero on the ground or outside a
## storm). See docs/design/storms.md, "Wind and turbulence".
var storm_gust := Vector3.ZERO


func _init(p_def: DragonDef = null, p_world: World = null, p_stage: GrowthStageDef = null) -> void:
	species = p_def if p_def != null else DragonDef.new()
	elements = [species.element_id()]
	stage = p_stage if p_stage != null else GrowthRules.adult()
	def = _grown()
	world = p_world
	motion = DragonMotion.new(def)
	vitals = Vitals.new(def)
	_refresh_ability()


## The ability for its species and stage (none for a stage that cannot use
## it). The `ability` command may still swap it for tests.
func _refresh_ability() -> void:
	var id := HybridRules.ability_id(species, elements)
	var base := AbilityDef.load_by_id(id) if id != &"" else null
	ability = UpgradeRules.apply_ability(GrowthRules.grown_ability(base, stage), experience.upgrades)


## Its species' numbers for its stage and upgrades.
func _grown() -> DragonDef:
	var d := UpgradeRules.apply(GrowthRules.grown_def(species, stage), experience.upgrades)
	HybridRules.tint(d, elements)
	return d


## Becomes a dragon of body `new_species` with `new_elements` (Phase 31: a
## hybrid, or a player taking over its young): numbers, ability and look.
func set_kind(new_species: DragonDef, new_elements: Array[StringName]) -> void:
	if new_species == null:
		return
	var els: Array[StringName] = new_elements.duplicate() if not new_elements.is_empty() else [new_species.element_id()]
	if new_species == species and els == elements:
		return
	species = new_species
	elements = els
	def = _grown()
	motion.def = def
	vitals.resize(def)
	_refresh_ability()
	if is_inside_tree():
		_build_body()


## Whether it is a hybrid (two elements).
func is_hybrid() -> bool:
	return elements.size() > 1


## Recomputes its numbers and ability after its upgrades changed (bars keep
## their share); an upgrade that changes its size (Tough hide) rebuilds
## its collision and model.
func regrow() -> void:
	var old_scale := def.model_scale
	def = _grown()
	motion.def = def
	vitals.resize(def)
	_refresh_ability()
	if not is_equal_approx(old_scale, def.model_scale) and is_inside_tree():
		_build_body()


## Grows (or shrinks) to `new_stage`: grown numbers, collision, look and
## bars (each keeps its share). Does nothing if it is already that stage.
func set_stage(new_stage: GrowthStageDef) -> void:
	if new_stage == null or (stage != null and new_stage.id == stage.id):
		return
	var hatched := stage != null and stage.is_egg and not new_stage.is_egg
	stage = new_stage
	def = _grown()
	motion.def = def
	vitals.resize(def)
	_refresh_ability()
	if is_inside_tree():
		if hatched and World.has_visuals():
			_leave_shells()
		_build_body()


## Still an egg (cannot move, eat, bite, dig or use its ability).
func is_egg() -> bool:
	return stage != null and stage.is_egg


## Hatched: the two shell halves stay on the ground for a while (visual).
## `broken`: the egg was killed, its pieces lie there instead.
func _leave_shells(broken: bool = false) -> void:
	var shells := EggShells.new(species, broken)
	shells.name = "BrokenShells" if broken else "EggShells"
	get_parent().add_child(shells)
	shells.global_position = global_position
	shells.rotation.y = motion.yaw


## Collision capsule and model for the current def.
func _build_body() -> void:
	var old_shape := get_node_or_null("Body")
	if old_shape != null:
		remove_child(old_shape)
		old_shape.free()
	# One upright capsule around the torso; neck, tail and wings do not collide.
	# An egg: a capsule round the egg.
	var capsule := CapsuleShape3D.new()
	if is_egg():
		capsule.radius = EggModel.radius_of(species)
		capsule.height = EggModel.height_of(species)
	else:
		capsule.radius = def.body_radius * 1.4
		capsule.height = def.leg_length + def.body_radius * 1.6
	var shape := CollisionShape3D.new()
	shape.name = "Body"
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)
	if not World.has_visuals():
		return
	if model != null:
		remove_child(model)
		model.queue_free()
		model = null
	if egg_model != null:
		remove_child(egg_model)
		egg_model.queue_free()
		egg_model = null
	if is_egg():
		egg_model = EggModel.new(species)
		egg_model.name = "Egg"
		egg_model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(egg_model)
		return
	model = DragonModel.new(def)
	model.name = "Model"
	# Posed every drawn frame, on top of the interpolated body.
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(model)


## How big it is next to an adult of its species: the stage's size, times
## what its upgrades add (Tough hide).
func size() -> float:
	if species != null and def != null and species.model_scale > 0.0:
		return def.model_scale / species.model_scale
	return stage.size if stage != null else 1.0


func _ready() -> void:
	# The dragon moves in physics ticks; interpolation keeps it smooth on
	# screen. Without a screen it must be off: there the interpolated
	# transform (which the voxel viewer on a server's dragon reads) only
	# moves on teleports, so terrain stopped loading round flying players.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON if World.has_visuals() else Node.PHYSICS_INTERPOLATION_MODE_OFF
	collision_layer = LAYER_CREATURES
	collision_mask = LAYER_TERRAIN
	floor_max_angle = deg_to_rad(55.0)
	floor_snap_length = FLOOR_SNAP
	_build_body()
	if World.has_visuals():
		ensure_sounds()
		add_to_group(GrassLayer.PUSHER_GROUP)
		eyes = DragonEyes.new(self)
		eyes.name = "Eyes"
		add_child(eyes)


## Adds its body sounds if it has none (made by itself with a screen;
## headless scenarios call it to test sounds).
func ensure_sounds() -> DragonSounds:
	if sounds == null:
		sounds = DragonSounds.new(self)
		add_child(sounds)
	return sounds


func _physics_process(delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_physics_process(delta)
	PerfStats.since(&"dragon_physics", t)


func _do_physics_process(delta: float) -> void:
	if not simulated:
		return
	# Out of stamina (or dead): no wing beats, no running. The server's
	# vitals decide; a client holds the copy it was sent.
	var dead := vitals.dead
	# An egg only rocks: its keys do nothing else.
	var egg := is_egg()
	var inert := dead or egg
	# Asleep: no key does anything but the tail key, which wakes it.
	var asleep := vitals.asleep and not inert
	wobbling = egg and not dead and (input.move != Vector2.ZERO or input.flap or input.descend)
	var tired := vitals.exhausted or dead
	motion.flap_allowed = not tired and stage.can_fly
	motion.sprint_allowed = not tired
	motion.climb_allowed = climbs and not tired and not egg
	motion.limp = dead
	if dead:
		effects.clear()
	effects.step(delta)
	motion.speed_factor = effects.speed_factor() * _patch_slow()
	digging = input.dig and input.dig_target != Vector3.INF and not tired and not egg
	eating = input.eat and not inert
	bite_anim = maxf(bite_anim - delta, 0.0)
	claw_anim = maxf(claw_anim - delta, 0.0)
	tail_anim = maxf(tail_anim - delta, 0.0)
	gust_anim = maxf(gust_anim - delta, 0.0)
	bite_pressed = input.bite and not _bite_was and not inert and not asleep
	claw_pressed = input.claw and not _claw_was and not inert and not asleep
	tail_pressed = input.tail and not _tail_was and not inert
	gust_pressed = input.gust and not _gust_was and not inert and not asleep
	sleep_pressed = tail_pressed and DragonSleep.takes_tail_key(motion.resting(), asleep)
	if sleep_pressed:
		tail_pressed = false
	_bite_was = input.bite
	_claw_was = input.claw
	_tail_was = input.tail
	_gust_was = input.gust
	_update_ability(inert or asleep)
	_update_display(inert or tired or asleep, delta)
	cooldowns.step(delta)
	if bite_pressed:
		bite_anim = BITE_ANIM
		cooldowns.press(ActionCooldowns.BITE, def.bite_cooldown)
		_try_cling()
	if claw_pressed:
		claw_anim = CLAW_ANIM
		cooldowns.press(ActionCooldowns.CLAW, def.claw_cooldown)
	# A sweep takes long enough that a press still cooling (which the server
	# refuses) is not shown as a swing.
	if tail_pressed and cooldowns.press(ActionCooldowns.TAIL, def.tail_cooldown):
		tail_anim = TAIL_ANIM
	if gust_pressed and cooldowns.press(ActionCooldowns.GUST, def.gust_cooldown):
		gust_anim = GUST_ANIM
	if ability_pressed and not ability.is_breath() and vitals.energy.value >= ability.energy_per_use:
		cooldowns.press(ActionCooldowns.ABILITY, ability.cooldown)
	if not is_terrain_ready():
		# Frozen while terrain loads: no wing beats (reports must not say so).
		motion.flapping = false
		return
	# Dead or an egg: the input is ignored (look direction kept for the
	# head). Displaying, it stands where it is.
	var still := inert or asleep or display_anim > 0.0
	if still:
		_no_input.look_yaw = input.look_yaw
		_no_input.look_pitch = input.look_pitch
	if autopilot != null and not still:
		motion.mode = DragonMode.AIR
		motion.flapping = true
		motion.velocity = autopilot.velocity_at(global_position, world.shape.height_at(global_position.x, global_position.z) if world != null else 0.0)
		motion.yaw = CircleFlight.yaw_of(motion.velocity, motion.yaw)
	else:
		var step_input := _no_input if still else input
		motion.surface = _climb_surface(step_input.move) if climbs and DragonClimb.wants_probe(motion.mode, step_input.move) and not inert else {}
		motion.step(step_input, is_on_floor(), submersion(), delta)
		_tip_over_ledge()
	rotation.y = motion.yaw
	var knock := effects.knock_velocity()
	# A storm's wind shoves a flier about (the same on client and server).
	storm_gust = world.storm.wind_at(global_position, world.clock.seconds) if world != null and motion.mode == DragonMode.AIR else Vector3.ZERO
	velocity = motion.velocity + knock + storm_gust
	floor_snap_length = FLOOR_SNAP if motion.mode == DragonMode.GROUND and knock == Vector3.ZERO else 0.0
	move_and_slide()
	_wall_normal = get_wall_normal() if is_on_wall() else Vector3.ZERO
	_ceiling_normal = _ceiling_hit() if is_on_ceiling() else Vector3.ZERO
	motion.velocity = velocity - knock - storm_gust


## The normal of the roof the body was pushed against in its last move
## (over its centre, not the ground under its feet seen from behind:
## DragonClimb.is_roof).
func _ceiling_hit() -> Vector3:
	var centre_y := global_position.y + _capsule().y
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if DragonClimb.is_roof(c.get_normal(), c.get_position().y - centre_y):
			return c.get_normal()
	return Vector3.ZERO


## The slow of the ground patches its feet are in (this machine's copy of
## them; not while flying). 1 = none.
func _patch_slow() -> float:
	patch_cold = false
	if world == null or world.patches == null or motion.mode == DragonMode.AIR or world.patches.patches.is_empty():
		patch_slow = 1.0
		return 1.0
	var f := 1.0
	for spot: PatchSpot in world.patches.at(global_position + Vector3.UP * 0.3, minf(CombatRules.dragon_radius(def), PatchField.SLACK)):
		if spot.def.slow < f:
			f = spot.def.slow
			patch_cold = spot.def.chills
	patch_slow = f
	return f


func _process(_delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(_delta)
	PerfStats.since(&"dragon_anim", t)


func _do_process(_delta: float) -> void:
	if egg_model != null:
		# A killed egg is gone: its broken shell lies there (every machine
		# leaves its own when it sees the death).
		var dead := is_dead()
		if dead and not _egg_broken:
			_leave_shells(true)
		_egg_broken = dead
		egg_model.visible = not dead
		egg_model.wobbling = wobbling and not dead
	if model == null:
		return
	var anim := model.animator
	anim.mode = motion.mode
	# Climbing: the legs crawl the way it moves over the surface.
	var held := _climb_normal()
	var heading := _climb_heading(held)
	anim.climb_move = ClimbPose.motion_on(motion.velocity, held, motion.forward(), heading)
	anim.climb_reach = _climb_reach(held)
	if held != Vector3.ZERO:
		# Each foot finds the surface under it; the body lies on their
		# normals facing its heading (gecko_climb.md), in the node's frame
		# (the node only turns by the yaw).
		var body_n := _climb_feet(anim, held, heading)
		anim.climb_basis = Basis(Vector3.UP, motion.yaw).inverse() * ClimbPose.body_basis(body_n, heading)
		anim.has_climb_basis = true
	else:
		anim.climb_feet.clear()
		anim.climb_bend = 0.0
	anim.speed = anim.climb_move.length() if motion.mode == DragonMode.CLING else motion.horizontal_speed()
	anim.vertical_speed = motion.velocity.y
	anim.ground_pitch = _ground_pitch() if motion.mode == DragonMode.GROUND else 0.0
	anim.climb_pitch = DragonClimb.pitch_of(held) if held != Vector3.ZERO else (PI * 0.5 if motion.mode == DragonMode.CLING else 0.0)
	anim.turn_rate = motion.turn_rate
	anim.flapping = motion.flapping
	anim.tucked = motion.tucked
	anim.digging = digging
	anim.eating = eating
	anim.dead = is_dead()
	anim.biting = bite_anim > 0.0
	anim.gripping = input.bite
	anim.clawing = claw_anim > 0.0
	anim.tailing = tail_anim > 0.0
	anim.gusting = gust_anim > 0.0
	var gt := anim.gust_time()
	if gt >= AttackPose.GUST_CONTACT and (_gust_seen < 0.0 or _gust_seen < AttackPose.GUST_CONTACT) and world != null and world.gust_fx != null:
		world.gust_fx.burst(chest(), GustRules.axis(motion.yaw, motion.mode == DragonMode.AIR), def.gust_reach)
		if world.forest_fog != null:
			world.forest_fog.gust(chest(), GustRules.axis(motion.yaw, motion.mode == DragonMode.AIR), def.gust_reach)
	_gust_seen = gt
	anim.breathing = breathing
	anim.displaying = display_anim > 0.0
	anim.mantling = motion.mantling()
	anim.resting = is_resting()
	anim.sleeping = is_asleep()
	# The head turns toward the aim from the drawn body, however it lies
	# (on a wall, under a roof, banking): docs/design/gecko_climb.md.
	var look := DragonAnimator.look_in(Basis(Vector3.UP, motion.yaw) * anim.pose_basis(),
			CameraFrame.dir(input.look_yaw, input.look_pitch))
	anim.look_yaw = look.x
	anim.look_pitch = look.y


## How steep the ground is along the heading (rad, + uphill): the ground
## under the front legs against the ground under the hind legs (visual).
func _ground_pitch() -> float:
	var forward := Vector3(-sin(motion.yaw), 0.0, -cos(motion.yaw))
	var half := def.body_length * 0.5
	var front := _ground_height(global_position + forward * half)
	var back := _ground_height(global_position - forward * half)
	if is_nan(front) or is_nan(back):
		return 0.0
	return slope_pitch(front, back, half * 2.0)


## Pitch (rad) of a body whose front feet stand at height `front` and hind
## feet at `back`, `span` metres apart; never steeper than 0.7 rad.
static func slope_pitch(front: float, back: float, span: float) -> float:
	return clampf(atan2(front - back, maxf(span, 0.01)), -0.7, 0.7)


## Terrain height under a point near the feet, or NAN.
func _ground_height(at: Vector3) -> float:
	var reach := maxf(def.leg_length, 0.5) * 2.0 + 1.0
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * reach, at + Vector3.DOWN * reach, LAYER_TERRAIN)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else NAN


## The ability key: breathe while held and the bar lasts; a projectile
## ability snaps the head on the press (the server decides the shot).
func _update_ability(dead: bool) -> void:
	var held := input.ability and not dead and ability != null
	# Held while digging, an ability with a dig boost digs harder instead.
	ability_pressed = held and not _ability_was and not (input.dig and ability.dig_boost > 1.0)
	_ability_was = input.ability
	var has_energy := vitals.energy.value >= AbilityRules.BREATH_MIN
	if held and not has_energy:
		_breath_spent = true
	if not input.ability:
		_breath_spent = false
	breathing = held and ability.is_breath() and has_energy and not _breath_spent
	if not ability_pressed:
		return
	if ability.is_breath():
		if not has_energy:
			fizzles += 1
	elif vitals.energy.value < ability.energy_per_use:
		fizzles += 1
	else:
		bite_anim = BITE_ANIM


## Seconds until a display may start again: the one going on and its rest
## (the HUD's sweep).
func display_cooldown() -> float:
	return display_anim + DISPLAY_REST if display_anim > 0.0 else _display_rest


## The ability can be used now as far as the bar goes (the HUD dims its
## icon otherwise): a breath needs a little and the key let go after it ran
## dry, a shot its cost.
func ability_usable() -> bool:
	if ability == null or vitals.dead:
		return false
	if ability.is_breath():
		return vitals.energy.value >= AbilityRules.BREATH_MIN and not (_breath_spent and input.ability)
	return vitals.energy.value >= ability.energy_per_use


## The display key: a press on the ground, rested and not displaying
## already, starts a display (the server charges its stamina when it sees
## it begin).
func _update_display(unable: bool, delta: float) -> void:
	var was_displaying := display_anim > 0.0
	display_anim = maxf(display_anim - delta, 0.0)
	if was_displaying and display_anim == 0.0:
		_display_rest = DISPLAY_REST
	_display_rest = maxf(_display_rest - delta, 0.0)
	var pressed := input.display and not _display_was
	_display_was = input.display
	display_pressed = pressed and not unable and display_anim == 0.0 and _display_rest == 0.0 \
			and motion.mode == DragonMode.GROUND
	if display_pressed:
		display_anim = DISPLAY_ANIM


## Bite pressed with nothing to bite in reach: climb a tree trunk near the
## chest, if there is one. Decided here for the player's own dragon (trees
## are the same on every machine).
func _try_cling() -> void:
	if is_egg() or motion.mode == DragonMode.SWIM or motion.mode == DragonMode.CLING or not find_trunk.is_valid():
		return
	if not motion.climb_allowed:
		return
	if has_bite_target.is_valid() and has_bite_target.call():
		return
	if not (find_trunk.call(chest(), def.cling_reach) as Dictionary).is_empty():
		motion.start_cling()


## The body capsule's radius and half its height (m).
func _capsule() -> Vector2:
	var shape := get_node_or_null("Body") as CollisionShape3D
	var capsule := shape.shape as CapsuleShape3D if shape != null else null
	if capsule == null:
		return Vector2(def.body_radius * 1.4, (def.leg_length + def.body_radius * 1.6) * 0.5)
	return Vector2(capsule.radius, capsule.height * 0.5)


## The surface to climb beside the body (DragonClimb's dictionary; empty:
## none). Rays from the capsule's centre at the terrain layer (voxels,
## ancient trees, buildings): forward, and while climbing toward the held
## surface and a little above and below it; plain trunks from `find_trunk`.
## Climbing up, `ledge` says a floor lies just over the top within reach.
## See docs/design/climbing.md.
func _climb_surface(move: Vector2) -> Dictionary:
	var cap := _capsule()
	var centre := global_position + Vector3.UP * cap.y
	var climbing := motion.mode == DragonMode.CLING
	var space := get_world_3d().direct_space_state
	var fwd := motion.forward()
	var found: Array[Dictionary] = []
	var hits: Array[Dictionary] = []
	var n := motion.climb_normal
	var rays: Array[Vector3] = [fwd]
	var lower := Vector3.ZERO
	if climbing and n != Vector3.ZERO:
		# Toward the surface, a little up, down and to each side of it (round
		# a corner), and along the heading (onto a roof or wall ahead).
		# docs/design/gecko_climb.md.
		var u := DragonClimb.up_along(n, fwd)
		var side := (-n).cross(u).normalized()
		lower = (-n - u * 0.6).normalized()
		rays = [-n, (-n + u * 0.6).normalized(), lower, (-n + side * 0.6).normalized(), (-n - side * 0.6).normalized(), fwd]
		if motion.climb_heading != Vector3.ZERO:
			rays.append(motion.climb_heading)
	if not climbing and motion.velocity.y > DragonClimb.ROOF_GRAB_SPEED:
		rays.append(Vector3.UP)  # flying or jumping up into a roof
	for dir in rays:
		# From the capsule's surface along the ray: a roof over its top is as
		# near as a wall at its side.
		var extent := DragonClimb.capsule_extent(dir, cap.x, cap.y)
		var reach := extent + (DragonClimb.LOSE if climbing else DragonClimb.GRAB) + 0.2
		var hit := _terrain_ray(space, centre, centre + dir * reach)
		if hit.is_empty():
			continue
		var s := DragonClimb.ray_surface(centre, hit["position"], hit["normal"], extent)
		if dir == lower and DragonClimb.is_floor(s):
			continue  # the ground at the foot of the wall, not a way on
		found.append(s)
		hits.append({"point": hit["position"], "normal": hit["normal"]})
	# Last tick's spots too, from where the body is now. Round an edge the
	# rays (aimed by the held normal) find one face one tick and the other
	# the next; with both in every tick's set the held normal blends between
	# them instead of shaking (owner play-test 2026-12-28).
	if climbing:
		for h: Dictionary in _last_hits:
			var to: Vector3 = (h["point"] as Vector3) - centre
			if to.length() < 0.01:
				continue
			var extent := DragonClimb.capsule_extent(to.normalized(), cap.x, cap.y)
			var s := DragonClimb.ray_surface(centre, h["point"], h["normal"], extent)
			if float(s["gap"]) <= DragonClimb.LOSE and not DragonClimb.is_floor(s):
				found.append(s)
	_last_hits = hits if climbing else ([] as Array[Dictionary])
	# Pressed against it: the body touches it (where the rays may miss, as at
	# the curved foot of a wall). Climbing, only when the rays find nothing:
	# going round an edge the body bumps each face in turn, and those touches
	# flicked the held normal between them (owner play-test 2026-12-28).
	var touch := not climbing or found.is_empty()
	if _wall_normal != Vector3.ZERO and touch:
		found.append({"gap": 0.0, "normal": _wall_normal, "at_y": centre.y, "top": INF})
	if _ceiling_normal != Vector3.ZERO and touch:
		# Pressed up against a roof (flying or jumping into it).
		found.append({"gap": 0.0, "normal": _ceiling_normal, "at_y": centre.y, "top": INF, "pressed": true})
	var best := DragonClimb.blended(found)
	var reach := cap.x + (DragonClimb.LOSE if climbing else DragonClimb.GRAB) + 0.2
	if find_trunk.is_valid():
		var t: Dictionary = find_trunk.call(centre, reach)
		if not t.is_empty():
			var scale := float(t["scale"])
			best = DragonClimb.nearer(best, DragonClimb.trunk_surface(centre, t["position"], scale,
					(t["def"] as FloraDef).trunk_height * scale, cap.x))
	if climbing and n != Vector3.ZERO and move.y > DragonClimb.FORWARD and float(best.get("top", INF)) == INF:
		# A ledge: looking down just past the wall's face from above the head.
		var ledge := _ledge_over(space, centre, cap, n)
		if not ledge.is_empty():
			if best.is_empty():
				best = {"gap": DragonClimb.LOSE, "normal": n, "at_y": centre.y, "top": INF}
			best["ledge"] = true
			motion.mantle_rise = maxf(ledge["rise"], 0.0)
			motion.mantle_floor_y = ledge["floor_y"]
	elif not climbing and move.y > DragonClimb.FORWARD and not best.is_empty() \
			and not DragonClimb.is_floor(best) and float(best.get("top", INF)) == INF:
		# Not climbing yet: a face with a floor just over it is maybe only a
		# step (DragonClimb.is_step), to step up rather than grab.
		var ledge := _ledge_over(space, centre, cap, best["normal"], maxf(float(best["gap"]) - DragonClimb.HOLD, 0.0))
		if not ledge.is_empty():
			var along: Vector3 = (ledge["point"] as Vector3) - global_position
			var under := _terrain_ray(space, global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * def.leg_length)
			var ground: Vector3 = under["normal"] if not under.is_empty() else Vector3.ZERO
			best["step"] = maxf(DragonClimb.step_height(ledge["rise"], along, ground), 0.0)
			best["step_rise"] = maxf(ledge["rise"], 0.0)
	return best


## The floor just over the face with normal `n` (looking down past it from
## above the head): {rise: m over the feet, floor_y, point}, or empty if none
## within reach. `ahead`: how much further off the face is than when held.
func _ledge_over(space: PhysicsDirectSpaceState3D, centre: Vector3, cap: Vector2, n: Vector3, ahead := 0.0) -> Dictionary:
	var into := Vector3(-n.x, 0.0, -n.z)
	if into.length() <= 0.2:
		return {}
	var start := centre + into.normalized() * (cap.x + DragonClimb.HOLD + 0.6 + ahead) + Vector3.UP * cap.y
	var hit := _terrain_ray(space, start, start + Vector3.DOWN * cap.y * 2.0)
	if hit.is_empty() or (hit["normal"] as Vector3).y <= DragonClimb.FLOOR_Y:
		return {}
	var rise := (hit["position"] as Vector3).y - global_position.y
	if rise <= -0.2 or rise >= cap.y * 2.0:
		return {}
	return {"rise": rise, "floor_y": (hit["position"] as Vector3).y, "point": hit["position"]}


func _terrain_ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, LAYER_TERRAIN)
	query.hit_back_faces = false
	query.hit_from_inside = false
	return space.intersect_ray(query)


## The normal of the surface it climbs (for the animator; zero when not
## climbing): the held surface's; a puppet looks for it with one ray
## forward.
func _climb_normal() -> Vector3:
	if motion.mode != DragonMode.CLING:
		return Vector3.ZERO
	if simulated or motion.climb_normal != Vector3.ZERO:
		return motion.climb_normal  # a puppet's comes in its network state
	var cap := _capsule()
	var centre := global_position + Vector3.UP * cap.y
	var hit := _terrain_ray(get_world_3d().direct_space_state, centre, centre + motion.forward() * (cap.x + DragonClimb.LOSE))
	# A plain trunk has no collision: it faces into it.
	_puppet_climb_normal = hit["normal"] if not hit.is_empty() else -motion.forward()
	return _puppet_climb_normal


## Topping out over a ledge: the held normal tips from the wall onto the
## ledge's floor as the body rises past the lip (ClimbPose.mantle_tip), so
## the body lies forward onto it with its front feet on the floor instead of
## standing up on its hind legs. It goes out in the network state, so others
## see it too.
func _tip_over_ledge() -> void:
	if not motion.mantling() or not is_finite(motion.mantle_floor_y) or motion.mantle_wall == Vector3.ZERO:
		_mantle_tip = 0.0
		return
	_mantle_tip = ClimbPose.mantle_tip(global_position.y + def.leg_length, motion.mantle_floor_y, def.body_length, def.leg_length)
	motion.climb_normal = DragonClimb.ease_toward(motion.mantle_wall, Vector3.UP, _mantle_tip)


## The way the climbing body faces along the surface with `normal` (for
## the animator): the held heading, or up the surface.
func _climb_heading(normal: Vector3) -> Vector3:
	if normal == Vector3.ZERO:
		return Vector3.ZERO
	if motion.climb_heading != Vector3.ZERO:
		return DragonClimb.heading_on(normal, motion.climb_heading)
	return DragonClimb.up_along(normal, motion.forward())


## A ray along -normal under each foot's place (visual, every machine):
## sets the animator's `climb_feet` (m the surface there lies further than
## the flat plane through the held one) and `climb_bend` (the front pair's
## normal against the hind pair's, about the body's right); returns the
## body's normal, the held one blended with the feet's.
func _climb_feet(anim: DragonAnimator, normal: Vector3, heading: Vector3) -> Vector3:
	if not is_inside_tree() or anim.climb_reach <= 0.0:
		return normal
	var body := ClimbPose.body_basis(normal, heading)
	var pivot := global_position + Vector3.UP * def.leg_length
	var space := get_world_3d().direct_space_state
	var above := def.leg_length
	var sum := normal * 2.0
	var front := Vector3.ZERO
	var hind := Vector3.ZERO
	for leg: StringName in DragonRig.LEGS:
		var side := 1.0 if leg == &"fr" or leg == &"hr" else -1.0
		var fore := leg == &"fl" or leg == &"fr"
		var spot := pivot + body * Vector3(side * def.body_radius * 1.2, 0.0, def.body_length * (-0.3 if fore else 0.3))
		var start := spot + normal * above
		var hit := _terrain_ray(space, start, start - normal * (above + anim.climb_reach + def.leg_length))
		if hit.is_empty():
			# Nothing under it: past an edge. The foot reaches on round the
			# edge, toward the face beyond, rather than standing on air
			# (owner play-test 2026-12-28).
			anim.climb_feet[leg] = ClimbPose.EDGE_REACH * def.leg_length
			continue
		var depth := (start - (hit["position"] as Vector3)).dot(normal) - above
		anim.climb_feet[leg] = clampf(depth - anim.climb_reach, -ClimbPose.EDGE_REACH * def.leg_length, ClimbPose.EDGE_REACH * def.leg_length)
		var n: Vector3 = hit["normal"]
		sum += n
		if fore:
			front += n
		else:
			hind += n
	anim.climb_bend = 0.0
	if front != Vector3.ZERO and hind != Vector3.ZERO:
		anim.climb_bend = clampf(hind.normalized().signed_angle_to(front.normalized(), body.x), -ClimbPose.BEND_MAX, ClimbPose.BEND_MAX)
	return sum.normalized()


## How far the held surface is from the drawn body's pivot (m, the animator's
## `climb_reach`): a ray from the pivot along -normal (a roof is up the
## capsule, a wall beside it); the capsule's radius and the hold if none.
func _climb_reach(normal: Vector3) -> float:
	var cap := _capsule()
	var fallback := cap.x + DragonClimb.HOLD
	if normal == Vector3.ZERO or not is_inside_tree():
		return fallback
	if motion.mantling() and is_finite(motion.mantle_floor_y):
		# Over a ledge: from the wall beside it to the floor under it.
		var over := global_position.y + def.leg_length - motion.mantle_floor_y
		return lerpf(fallback, maxf(over, def.body_radius + ClimbPose.BELLY_GAP), _mantle_tip)
	var pivot := global_position + Vector3.UP * def.leg_length
	var hit := _terrain_ray(get_world_3d().direct_space_state, pivot, pivot - normal * (cap.y * 2.0 + DragonClimb.LOSE))
	if hit.is_empty():
		return fallback
	return pivot.distance_to(hit["position"])


## Lying dead: the vitals say so (the server's real ones, or the owner's
## copy), or for another player's dragon, the last network state.
func is_dead() -> bool:
	return vitals.dead or (not simulated and _puppet_dead)


## Puppets: whether the network says this dragon is dead.
func set_puppet_dead(value: bool) -> void:
	_puppet_dead = value


func set_puppet_rest(resting: bool, asleep: bool) -> void:
	_puppet_resting = resting
	_puppet_asleep = asleep


## Resting still on a surface (docs/design/gecko_climb.md): its own rules,
## or for another player's dragon, its network state.
func is_resting() -> bool:
	return motion.resting() if simulated else _puppet_resting


## Asleep: the vitals say so (the server's, or the owner's copy), or for
## another player's dragon, its network state.
func is_asleep() -> bool:
	return vitals.asleep or (not simulated and _puppet_asleep)


## Where the head should look, relative to the body: x = yaw (positive left),
## y = pitch (positive up), radians. The body itself only turns to move.
func look_relative() -> Vector2:
	return Vector2(angle_difference(motion.yaw, input.look_yaw), input.look_pitch)


## The ray through its player's crosshair (CombatRules.aim_ray): from the
## camera's orbit point, or from the eye in first person.
func aim_ray() -> Array[Vector3]:
	var eye := Vector3.INF
	if input.first_person and not is_egg():
		eye = AimRules.eye(def, global_position, FirstPersonRules.view_yaw(motion.yaw, input.look_yaw))
	return CombatRules.aim_ray(global_position, size(), input.look_yaw, input.look_pitch, eye)


## True when the dragon stands on loaded ground.
func is_grounded() -> bool:
	return _ready_ticks >= READY_TICKS and motion.mode == DragonMode.GROUND and is_on_floor()


## Where the mouth is with the head lowered (eating, drinking).
func mouth() -> Vector3:
	return FeedRules.mouth(def, global_position, motion.yaw)


## Where something carried in the mouth hangs.
func carry_point() -> Vector3:
	return mouth() + Vector3.UP * def.leg_length * 0.5


## The frame something carried in the mouth is drawn in: the drawn jaw's
## (DragonModel.mouth_transform) while there is a model, else at
## carry_point facing the heading. Drawing only; the server uses carry_point.
func carry_transform() -> Transform3D:
	if model != null and model.is_inside_tree() and model.skeleton != null:
		return model.mouth_transform()
	return Transform3D(Basis(Vector3.UP, motion.yaw), carry_point())


## Front of the chest, where digging reaches from.
func chest() -> Vector3:
	return DigRules.chest(def, global_position, motion.yaw)


## The terrain surface point within reach on the way from the chest toward
## `aim` (any world point), or INF if nothing is in reach.
func dig_target_toward(aim: Vector3) -> Vector3:
	var from := chest()
	var dir := (aim - from).normalized()
	if dir == Vector3.ZERO or not is_inside_tree():
		return Vector3.INF
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * def.dig_reach, 1 << (LAYER_TERRAIN - 1))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return Vector3.INF if hit.is_empty() else hit["position"]


## Moves the dragon at once, standing still, facing `p_yaw` (NAN = as it
## faces).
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


# --- PlayerBody ---------------------------------------------------------------

func body_kind() -> StringName:
	return KIND_DRAGON


func capture_state(id: int) -> DragonState:
	return DragonState.capture(self, id)


func apply_state(s: DragonState, delta: float) -> void:
	s.apply_to_puppet(self, delta)


func apply_correction(s: DragonState) -> void:
	teleport(s.position, s.yaw)
	motion.mode = s.mode
	motion.velocity = s.velocity
	motion.flapping = false


func heading() -> float:
	return motion.yaw


func fastest_speed() -> float:
	return MoveCheck.fastest_speed(def)


## The body centre: legs and half the body up from the feet.
func buried_point(at: Vector3) -> Vector3:
	return at + Vector3.UP * (def.leg_length + def.body_radius)


## A dragon out of stamina may not flap (MoveCheck.flap_ok).
func move_refusal(exhausted_seconds: float, from: DragonState, to: DragonState, climb: float) -> String:
	if not MoveCheck.flap_ok(def, exhausted_seconds, from, to, climb):
		return "flapping while exhausted"
	if not MoveCheck.climb_ok(exhausted_seconds, from, to, climb):
		return "climbing while exhausted"
	return ""


## An egg is the smallest dragon to a predator, and nothing to the rest.
func target_record() -> Dictionary:
	return {"id": net_id, "position": global_position, "length": def.body_length, "egg": is_egg(),
			"centre": CombatRules.dragon_centre(def, global_position), "velocity": motion.velocity}


func hit_centre() -> Vector3:
	return CombatRules.dragon_centre(def, global_position)


func body_size() -> float:
	return size()
