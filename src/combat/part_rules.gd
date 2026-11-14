class_name PartRules
extends RefCounted
## Dragon parts on a dead dragon: what a whole body holds, where on the
## lying body each kind sits, which one a mouth tears off, and what the
## body has lost. Plain rules; CombatService applies them. See
## docs/design/npc_dragons.md "Dragon parts".


## The parts a whole dead dragon of `def` holds: part id -> how many. Parts
## the game does not know are left out, and so are horns of a hornless
## species.
static func whole(def: DragonDef) -> Dictionary:
	var out := {}
	for key: Variant in def.parts:
		var id := StringName(str(key))
		var part := PartDef.load_by_id(id)
		var count := int(def.parts[key])
		if part == null or count <= 0 or (part.shape == &"horn" and def.horn_length <= 0.0):
			continue
		out[id] = count
	return out


## How many parts are left in all.
static func count(left: Dictionary) -> int:
	var n := 0
	for id: Variant in left:
		n += maxi(int(left[id]), 0)
	return n


## Where parts of `shape` sit on a standing dragon (model space: origin on
## the ground under the body, forward -Z): horns on the head, claws at the
## toes, scales on the middle of the body.
static func places(def: DragonDef, shape: StringName) -> Array[Vector3]:
	var rig := DragonRig.new(def)
	var out: Array[Vector3] = []
	match shape:
		&"horn":
			out.append(rig.position_of(&"head"))
		&"claw":
			for leg in DragonRig.LEGS:
				out.append(rig.points[StringName("leg_%s_toe" % leg)])
		_:
			out.append(rig.position_of(&"hips").lerp(rig.position_of(&"chest"), 0.5))
	return out


## A model-space point of the standing dragon, moved to where it is on the
## dead one: rolled onto its side about the hips' height and lowered to the
## ground (DragonAnimator's dead pose, limbs taken as stiff).
static func lying(def: DragonDef, p: Vector3) -> Vector3:
	var q := (p - Vector3(0.0, def.leg_length, 0.0)).rotated(Vector3.BACK, DragonAnimator.DEAD_ROLL)
	return q + Vector3(0.0, def.body_radius * 1.1, 0.0)


## The same point in the world, for a body lying at `body` facing `yaw`,
## `size` times an adult.
static func world_point(def: DragonDef, p: Vector3, body: Vector3, yaw: float, size: float) -> Vector3:
	return body + (lying(def, p) * size).rotated(Vector3.UP, yaw)


## The part a mouth at `mouth` tears off the body: of the kinds still left
## (`left`: part id -> how many), the one that sits nearest the mouth over
## the ground. So
## the head gives horns, the feet claws, the flank scales, and when one
## kind is gone the next nearest. "" when nothing is left.
static func part_at(def: DragonDef, left: Dictionary, body: Vector3, yaw: float, size: float, mouth: Vector3) -> StringName:
	var best: StringName = &""
	var best_d := INF
	for key: Variant in left:
		var id := StringName(str(key))
		var part := PartDef.load_by_id(id)
		if part == null or int(left[key]) <= 0:
			continue
		for p in places(def, part.shape):
			# Over the ground: a mouth and a body are seldom at one height.
			var at := world_point(def, p, body, yaw, size)
			var d := Vector2(mouth.x - at.x, mouth.z - at.z).length()
			if d < best_d:
				best_d = d
				best = id
	return best


## What the body has lost, for drawing it: shape -> how many of the parts
## of that shape are gone.
static func missing(def: DragonDef, left: Dictionary) -> Dictionary:
	var out := {}
	var all := whole(def)
	for id: StringName in all:
		var gone := int(all[id]) - clampi(int(left.get(id, 0)), 0, int(all[id]))
		if gone > 0:
			var shape := PartDef.load_by_id(id).shape
			out[shape] = int(out.get(shape, 0)) + gone
	return out


## Weight (kg) of one loose part from a dragon `size` times an adult.
static func mass(part: PartDef, size: float) -> float:
	return part.mass * pow(size, 3.0)
