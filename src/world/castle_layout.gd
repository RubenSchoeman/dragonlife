class_name CastleLayout
extends RefCounted
## The pieces of one castle, from its style (CastleDef) and the site's
## layout seed: corner towers, curtain wall pieces between them, side
## towers, the gatehouse (with flanking towers if the style has them) in the
## middle of one side, the keep at the back of the courtyard, and the open
## courtyard with spots for people and catapults. Everything in the castle's
## own frame (see CastleSegment). The same on every machine. Plain class.
## See docs/design/castles.md.

## The gatehouse stands this much higher than the walls (m).
const GATEHOUSE_LIFT := 2.0
## Courtyard spots lie on a grid this far apart (m)...
const SPOT_STEP := 4.0
## ...and at least this far from any wall, tower or the keep (m).
const SPOT_CLEARANCE := 1.5
## The stable's shed: its roof's height (m), at most this many spots under
## it, its edge this far round them (m); stable spots keep this far (m) from
## catapults and the gate.
const STABLE_HEIGHT := 3.2
const STABLE_ROOFED := 4
const STABLE_EDGE := 1.4
const STABLE_CLEAR := 6.0

var def: CastleDef
var segments: Array[CastleSegment] = []
## Side the gate is on (0 +z, 1 +x, 2 -z, 3 -x).
var gate_side := 0
## Middle of the gate opening at ground level, and the way out (unit, x z).
var gate := Vector3.ZERO
var gate_out := Vector3.ZERO
## The open ground inside the walls (y 0 .. 0), towers and keep not taken off.
var courtyard := AABB()
## Open courtyard spots (grid), and the catapults' spots among them.
var spots: Array[Vector3] = []
var catapult_spots: Array[Vector3] = []
## The middle of each wall piece's top, where archers stand.
var wall_walk: Array[Vector3] = []
## The stable (Phase 18): the open spots in a courtyard corner where tame
## horses stand (one per horse while there are spots, nearest the corner
## first), and the open shed over the first few (y 0 .. STABLE_HEIGHT; an
## empty AABB without a stable). Only a look: nothing collides with it.
var stable_spots: Array[Vector3] = []
var stable := AABB()

## Corner and wall-centre-line distance from the middle (m).
var _r := 0.0


static func build(p_def: CastleDef, layout_seed: int) -> CastleLayout:
	var l := CastleLayout.new()
	l.def = p_def
	l._build(layout_seed)
	return l


## Segments of a kind.
func of_kind(kind: StringName) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	for s in segments:
		if s.kind == kind:
			out.append(s)
	return out


## Whether a local point is inside any segment's solid boxes (grown by `margin`).
func is_solid(p: Vector3, margin: float = 0.0) -> bool:
	for s in segments:
		for b in s.boxes:
			if b.grow(margin).has_point(p):
				return true
	return false


## Every solid box of every segment (for collision and checks).
func all_boxes() -> Array[AABB]:
	var out: Array[AABB] = []
	for s in segments:
		out.append_array(s.boxes)
	return out


func _build(layout_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout_seed, 0xca57])
	gate_side = rng.randi_range(0, 3)
	var t := def.tower_size
	var w := def.wall_thickness
	_r = def.footprint * 0.5 - t * 0.5
	# Corner towers.
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_add(&"tower", _box(Vector3(c.x * _r, 0.0, c.y * _r), Vector3(t, def.tower_height, t)), -1)
	for side in 4:
		# Taken stretches along the side (u from -_r to _r): [from, to].
		var taken: Array[Vector2] = [Vector2(-_r, -_r + t * 0.5), Vector2(_r - t * 0.5, _r)]
		if side == gate_side:
			var gw := def.gate_width + 2.0 * w
			_add_gate(side, gw)
			taken.append(Vector2(-gw * 0.5, gw * 0.5))
			if def.gate_towers:
				for sgn: float in [-1.0, 1.0]:
					var u := sgn * (gw * 0.5 + t * 0.5)
					_add(&"tower", _side_box(side, u, t, t, def.tower_height), side)
					taken.append(Vector2(u - t * 0.5, u + t * 0.5))
		else:
			for i in def.side_towers:
				var u := -_r + 2.0 * _r * (i + 1) / float(def.side_towers + 1)
				_add(&"tower", _side_box(side, u, t, t, def.tower_height), side)
				taken.append(Vector2(u - t * 0.5, u + t * 0.5))
		taken.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		for i in taken.size() - 1:
			_add_walls(side, taken[i].y, taken[i + 1].x)
	_add_keep(rng)
	var inner := _r - w * 0.5
	courtyard = AABB(Vector3(-inner, 0.0, -inner), Vector3(inner * 2.0, 0.0, inner * 2.0))
	_find_spots(rng)
	_find_stable(layout_seed)


## A wall run from u = a to u = b on a side, cut into equal pieces.
func _add_walls(side: int, a: float, b: float) -> void:
	var length := b - a
	if length <= 0.05:
		return
	var n := maxi(1, ceili(length / def.wall_piece))
	var piece := length / n
	for i in n:
		var u := a + piece * (i + 0.5)
		var s := _add(&"wall", _side_box(side, u, piece, def.wall_thickness, def.wall_height), side)
		wall_walk.append(s.top_middle())


## The gatehouse: two pillars and a lintel over the opening, as deep as a tower.
func _add_gate(side: int, gw: float) -> void:
	var t := def.tower_size
	var h := def.wall_height + GATEHOUSE_LIFT
	var pillar := (gw - def.gate_width) * 0.5
	var whole := _side_box(side, 0.0, gw, t, h)
	var s := CastleSegment.new()
	s.kind = &"gate"
	s.side = side
	s.bounds = whole
	s.health = def.health_of(&"gate")
	for sgn: float in [-1.0, 1.0]:
		s.boxes.append(_side_box(side, sgn * (def.gate_width * 0.5 + pillar * 0.5), pillar, t, h))
	var lintel := _side_box(side, 0.0, def.gate_width, t, h - def.gate_height)
	lintel.position.y = def.gate_height
	s.boxes.append(lintel)
	s.index = segments.size()
	segments.append(s)
	gate = _side_point(side, 0.0, _r)
	gate_out = _normal(side)


## The keep: at the back (the side facing the gate's), shifted a little sideways.
func _add_keep(rng: RandomNumberGenerator) -> void:
	var k := def.keep_size
	var back := (gate_side + 2) % 4
	var depth := _r - def.wall_thickness * 0.5 - def.keep_gap - k * 0.5
	# Sideways: clear of the inward corners of the corner towers.
	var room := maxf(_r - def.tower_size * 0.5 - k * 0.5 - def.keep_gap, 0.0)
	var u := rng.randf_range(-0.5, 0.5) * room
	var c := _side_point(back, u, depth)
	_add(&"keep", _box(c, Vector3(k, def.keep_height, k)), -1)


## Open courtyard spots on a grid, and the catapults' among them (the open
## spots nearest the inner corners).
func _find_spots(rng: RandomNumberGenerator) -> void:
	var lo := courtyard.position
	var hi := courtyard.end
	var x := lo.x + SPOT_STEP * 0.5
	while x < hi.x:
		var z := lo.z + SPOT_STEP * 0.5
		while z < hi.z:
			var p := Vector3(x, 0.5, z)
			if not is_solid(p, SPOT_CLEARANCE):
				spots.append(Vector3(x, 0.0, z))
			z += SPOT_STEP
		x += SPOT_STEP
	if def.catapults <= 0 or spots.is_empty():
		return
	var corners: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append(Vector3(c.x * _r, 0.0, c.y * _r))
	# Start at a seeded corner; never in front of the gate.
	var first := rng.randi_range(0, 3)
	var taken := {}
	for i in def.catapults:
		var corner := corners[(first + i) % 4]
		var best := -1
		var best_d := INF
		for j in spots.size():
			if taken.has(j) or spots[j].distance_to(gate) < def.gate_width + 6.0:
				continue
			var d := spots[j].distance_to(corner)
			# Catapults keep 6 m apart.
			var near_other := false
			for q: int in taken:
				if spots[q].distance_to(spots[j]) < 6.0:
					near_other = true
					break
			if near_other:
				continue
			if d < best_d:
				best_d = d
				best = j
		if best < 0:
			break
		taken[best] = true
		catapult_spots.append(spots[best])


## The stable: a seeded courtyard corner without a catapult and away from
## the gate; the open spots nearest it (clear of catapults and the gate) are
## the horses', and the shed covers the nearest few that fit under one roof
## clear of every wall, tower and the keep. Its own random numbers, so the
## rest of the layout is as before stables.
func _find_stable(layout_seed: int) -> void:
	if def.stable <= 0 or spots.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([layout_seed, 0x57ab1e])
	var corners: Array[Vector3] = []
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var corner := Vector3(c.x * _r, 0.0, c.y * _r)
		if corner.distance_to(gate) < _r * 1.2:
			continue  # the two corners beside the gate
		var taken := false
		for p in catapult_spots:
			if p.distance_to(corner) < STABLE_CLEAR + def.tower_size:
				taken = true
		if not taken:
			corners.append(corner)
	if corners.is_empty():
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var corner := Vector3(c.x * _r, 0.0, c.y * _r)
			if corner.distance_to(gate) >= _r * 1.2:
				corners.append(corner)
	var corner := corners[rng.randi_range(0, corners.size() - 1)]
	var free: Array[Vector3] = []
	for p in spots:
		if p.distance_to(gate) < def.gate_width + STABLE_CLEAR:
			continue
		var near_engine := false
		for q in catapult_spots:
			if q.distance_to(p) < STABLE_CLEAR:
				near_engine = true
		if not near_engine:
			free.append(p)
	free.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(corner) < b.distance_to(corner))
	stable_spots = free.slice(0, mini(def.stable, free.size()))
	# The shed: grown spot by spot while the roof stays clear of the stone.
	var roofed := 0
	for p in stable_spots:
		if roofed >= STABLE_ROOFED:
			break
		var box := AABB(Vector3(p.x - STABLE_EDGE, 0.0, p.z - STABLE_EDGE), Vector3(STABLE_EDGE * 2.0, STABLE_HEIGHT, STABLE_EDGE * 2.0))
		var grown := box if roofed == 0 else stable.merge(box)
		if _hits_stone(grown):
			continue
		stable = grown
		roofed += 1


## Whether a box overlaps any segment's solid boxes.
func _hits_stone(box: AABB) -> bool:
	for seg in segments:
		for b in seg.boxes:
			if b.intersects(box):
				return true
	return false


func _add(kind: StringName, box: AABB, side: int) -> CastleSegment:
	var s := CastleSegment.new()
	s.index = segments.size()
	s.kind = kind
	s.side = side
	s.bounds = box
	s.boxes.append(box)
	s.health = def.health_of(kind)
	segments.append(s)
	return s


## A box standing on the plinth, centred on `c` (x z), of `size`.
static func _box(c: Vector3, size: Vector3) -> AABB:
	return AABB(Vector3(c.x - size.x * 0.5, 0.0, c.z - size.z * 0.5), size)


## A box on a side's centre line at u: `along` long, `across` thick, `h` high.
func _side_box(side: int, u: float, along: float, across: float, h: float) -> AABB:
	var c := _side_point(side, u, _r)
	if side % 2 == 0:
		return _box(c, Vector3(along, h, across))
	return _box(c, Vector3(across, h, along))


## The point u along a side, `n` out from the middle (0 +z, 1 +x, 2 -z, 3 -x).
static func _side_point(side: int, u: float, n: float) -> Vector3:
	match side:
		0: return Vector3(u, 0.0, n)
		1: return Vector3(n, 0.0, u)
		2: return Vector3(u, 0.0, -n)
	return Vector3(-n, 0.0, u)


static func _normal(side: int) -> Vector3:
	return _side_point(side, 0.0, 1.0)
