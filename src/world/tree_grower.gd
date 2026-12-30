class_name TreeGrower
extends RefCounted
## Grows an ancient tree's skeleton from its `AncientTreeDef`: short tapered
## segments for a trunk (straight, tapering, a bottle swell if asked), buttress
## roots running out and down into the ground, a crotch at the great fork
## whose top is the crown floor, main limbs evenly round it, side limbs in
## tiers lower down (or a fir's leader with whorls), every limb forking in two
## down to thin tips. Natural rules: pipe-model radii (a parent's r^2.3 is
## its children's summed), fork planes turned by the golden angle each level
## (the crown fills evenly), a small bend up and out per step, a little
## seeded noise. Same def, same tree on every machine. Plain class.
## See docs/design/ancient_trees.md, "Phase 30b".

## Roots and pillar roots reach this far under the foot (m), so a tree on a
## slope has no gap under it.
const SINK := 6.0
## The crown floor's rim is rounded by this much at most (m).
const FLOOR_RIM := 3.0
## Limbs and the leader are drawn in steps of about this length (m).
const STEP := 7.0
## Pipe model exponent: r_parent^E = sum of r_child^E.
const PIPE := 2.3
## Fork planes turn by this much per level (the golden angle, radians).
const GOLDEN := 2.39996
## The first main limb leaves the fork turned this far (radians), so a tree
## does not point a limb along +x.
const TURN := 0.3

## Each part: [AncientTreeShape.Kind, a, b, r1, r2] (see AncientTreeShape).
var parts: Array = []
var def: AncientTreeDef
var _rng := RandomNumberGenerator.new()


static func grow(p_def: AncientTreeDef) -> Array:
	var g := TreeGrower.new()
	g.def = p_def
	g._grow()
	return g.parts


## Height of the crotch's middle (the fork) over the foot.
static func fork_y(p_def: AncientTreeDef) -> float:
	return p_def.crown_height - p_def.floor_thickness


## Rounding of the crown floor's rim (m): the floor is flat out to
## floor_radius minus this.
static func floor_rim(p_def: AncientTreeDef) -> float:
	return minf(FLOOR_RIM, p_def.floor_thickness)


## Trunk radius at height `y` over the foot (the leader's over the fork).
static func trunk_radius(p_def: AncientTreeDef, y: float) -> float:
	var top := fork_y(p_def)
	if y <= top:
		var t := clampf((y + SINK) / (top + SINK), 0.0, 1.0)
		return lerpf(p_def.trunk_radius, p_def.fork_radius, pow(t, 0.7)) * (1.0 + p_def.trunk_bulge * sin(t * PI))
	if p_def.leader_height <= top:
		return 0.0
	var u := clampf((y - top) / (p_def.leader_height - top), 0.0, 1.0)
	return lerpf(p_def.fork_radius, p_def.min_radius, u)


func _grow() -> void:
	parts.clear()
	_rng.seed = def.seed
	var top := fork_y(def)
	# Trunk. A capsule's end is a ball: without a leader the trunk stops a
	# fork's radius under the fork, so its rounded top ends in the crotch's
	# middle instead of bulging up through the crown floor.
	var leader := def.leader_height > top
	var trunk_top := top if leader else top - def.fork_radius
	var steps := 14
	var prev := Vector3(0, -SINK, 0)
	for i in range(1, steps + 1):
		var p := Vector3(0, lerpf(-SINK, trunk_top, float(i) / steps), 0)
		_capsule(prev, p, trunk_radius(def, prev.y), trunk_radius(def, p.y))
		prev = p
	# Buttress roots, evenly round, out and down into the ground.
	for i in def.root_count:
		var a := (i + 0.5 + _rng.randf_range(-0.15, 0.15)) * TAU / maxi(def.root_count, 1) + TURN
		var out := Vector3(cos(a), 0, sin(a))
		var start := Vector3(0, def.root_height, 0) + out * def.trunk_radius * 0.4
		var mid := out * (def.trunk_radius + def.root_reach * 0.45) + Vector3(0, def.root_height * 0.25, 0)
		var end := out * (def.trunk_radius + def.root_reach) + Vector3(0, -SINK - 2.0, 0)
		_capsule(start, mid, def.root_radius * 1.3, def.root_radius)
		_capsule(mid, end, def.root_radius, def.root_radius * 0.35)
	# The crotch: a flat-topped disc whose top is the crown floor, flat out to
	# its rim so any kind's nest fits (a dome left too little flat room round
	# a fir's leader).
	parts.append([AncientTreeShape.Kind.DISC, Vector3(0, top, 0),
			Vector3(def.floor_radius, def.floor_thickness, floor_rim(def)), 0.0, 0.0])
	# Main limbs round the fork (a fir's are its lowest whorl).
	var limb_r := def.fork_radius / pow(float(maxi(def.limbs, 1)), 1.0 / PIPE)
	if leader:
		limb_r *= 0.6  # the leader keeps most of the trunk going up
	var pillars_left := def.pillars
	for i in def.limbs:
		var a := (i + _rng.randf_range(-0.1, 0.1)) * TAU / def.limbs + TURN
		var out := Vector3(cos(a), 0, sin(a))
		var dir := _leaving(out, def.limb_rise)
		var start := Vector3(0, top - def.floor_thickness, 0) + out * def.fork_radius * 0.8
		if pillars_left > 0:
			pillars_left -= 1
			var hang := start + dir * def.limb_length * 0.6
			_capsule(Vector3(hang.x, -SINK, hang.z), hang, def.pillar_radius, def.pillar_radius * 0.8)
		_branch(start, dir, def.limb_length, limb_r, 0, a)
	# Side limbs lower down, between the main ones.
	for tier in def.side_tiers.size():
		var h: float = def.side_tiers[tier] * def.crown_height
		var r_here := trunk_radius(def, h)
		for i in def.limbs:
			var a := (i + 0.5 * (tier + 1) + _rng.randf_range(-0.12, 0.12)) * TAU / def.limbs + TURN
			var out := Vector3(cos(a), 0, sin(a))
			var start := Vector3(0, h, 0) + out * r_here * 0.5
			_branch(start, _leaving(out, def.side_rise), def.limb_length * def.side_length * (1.0 + 0.2 * tier), r_here * 0.42, 1, a)
	if leader:
		_leader(top)


## A fir's leader: the trunk going on up, whorls of level branches on it,
## shorter toward the top.
func _leader(top: float) -> void:
	var height := def.leader_height
	var n := maxi(2, int((height - top) / STEP))
	var prev := Vector3(0, top, 0)
	for i in range(1, n + 1):
		var p := Vector3(0, lerpf(top, height, float(i) / n), 0)
		_capsule(prev, p, trunk_radius(def, prev.y), trunk_radius(def, p.y))
		prev = p
	var y := def.crown_height + def.whorl_gap  # the first whorl clear over the crown floor
	var whorl := 1
	while y < height - def.whorl_gap * 0.5:
		var left := 1.0 - (y - top) / (height - top)
		var r_here := trunk_radius(def, y)
		for i in def.limbs:
			var a := (i + 0.5 * whorl + _rng.randf_range(-0.12, 0.12)) * TAU / def.limbs + TURN
			var out := Vector3(cos(a), 0, sin(a))
			_branch(Vector3(0, y, 0) + out * r_here * 0.5, _leaving(out, def.side_rise), def.limb_length * left,
					maxf(r_here * 0.5, def.min_radius), maxi(def.depth - 2, 0), a)
		y += def.whorl_gap
		whorl += 1


func _branch(start: Vector3, dir: Vector3, length: float, r0: float, level: int, phase: float) -> void:
	if length < STEP * 0.5:
		return
	var n := maxi(2, int(length / STEP))
	var p := start
	var r := r0
	var r_end := r0 * 0.82
	for i in n:
		var t := float(i + 1) / n
		var outward := Vector3(p.x, 0, p.z).normalized() * def.spread
		var noise := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-1, 1)) * 0.06
		dir = (dir + Vector3.UP * def.bend + outward + noise).normalized()
		var q := p + dir * (length / n)
		var rq := lerpf(r0, r_end, t)
		_capsule(p, q, r, rq)
		p = q
		r = rq
	if level >= def.depth or r_end < def.min_radius * 1.4:
		_capsule(p, p + dir * length * 0.35, r_end, maxf(def.min_radius, r_end * 0.6))
		return
	# Fork in two: a bigger and a lesser child, in a plane turned by the
	# golden angle each level.
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.1:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized().rotated(dir, phase + level * GOLDEN)
	var share := _rng.randf_range(0.55, 0.65)
	for k in 2:
		var w := share if k == 0 else 1.0 - share
		var ang := deg_to_rad(def.fork_angle) * (1.0 - w) * 2.0 * (1.0 if k == 0 else -1.0)
		_branch(p, dir.rotated(side, ang).normalized(), length * def.length_ratio * (0.9 + 0.2 * w),
				r_end * pow(w, 1.0 / PIPE), level + 1, phase + k * 1.3)


static func _leaving(out: Vector3, rise_deg: float) -> Vector3:
	var rise := deg_to_rad(rise_deg)
	return (out * cos(rise) + Vector3.UP * sin(rise)).normalized()


func _capsule(a: Vector3, b: Vector3, r1: float, r2: float) -> void:
	parts.append([AncientTreeShape.Kind.CAPSULE, a, b, r1, r2])
