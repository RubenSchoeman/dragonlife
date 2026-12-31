class_name FloraMeshes
extends RefCounted
## Builds the low-poly, flat-shaded flora meshes in code. Sizes are in metres
## at scale 1; the base of each mesh is at y = 0. Trees keep their trunk within
## FloraFinder.TRUNK_RADIUS: what dragons cling to and shots hit.

## Every `FloraDef.kind` there is a mesh for (an unknown one draws a bush).
const KINDS: Array[StringName] = [&"conifer", &"spruce", &"redwood", &"broadleaf", &"birch", &"dome", &"columnar",
	&"umbrella", &"vine_tree", &"willow", &"mangrove", &"palm", &"joshua", &"cactus", &"dead_tree", &"snag",
	&"bush", &"berry_bush", &"rock", &"crystal", &"reed"]


## What a triangle of a plant is, in its colour's alpha (never drawn):
## FloraLeaves hangs leaves on LEAF and VINE.
const LEAF := 1.0
const VINE := 0.5
const WOOD := 0.0


## The bare shape of a plant. Trees are drawn with FloraLeaves' meshes.
static func build(def: FloraDef) -> ArrayMesh:
	return _tool(def).commit()


## The surface arrays of the same (no mesh is made: safe on a worker thread).
static func arrays(def: FloraDef) -> Array:
	return _tool(def).commit_to_arrays()


static func _tool(def: FloraDef) -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	var leaf := Color(def.color_primary, LEAF)
	var wood := Color(def.color_secondary, WOOD)
	match def.kind:
		&"conifer":
			# The trunk runs up into the lowest branch layer.
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.4, 0.0), 0.28, 0.2, 5, wood)
			_cone(st, 1.2, 2.0, 3.0, 6, leaf)
			_cone(st, 2.9, 1.55, 2.7, 6, leaf.lightened(0.06))
			_cone(st, 4.5, 1.05, 2.4, 6, leaf.lightened(0.12))
		&"redwood":
			# A tall straight trunk, bare to nearly half way, a narrow crown.
			_prism(st, Vector3.ZERO, Vector3(0.0, 0.8, 0.0), 0.46, 0.38, 7, wood.darkened(0.08))
			_prism(st, Vector3(0.0, 0.8, 0.0), Vector3(0.0, 8.2, 0.0), 0.38, 0.12, 7, wood)
			_cone(st, 3.9, 1.15, 1.9, 6, leaf.darkened(0.06))
			_cone(st, 4.9, 1.05, 1.9, 6, leaf)
			_cone(st, 6.0, 0.85, 1.8, 6, leaf.lightened(0.05))
			_cone(st, 7.1, 0.58, 1.9, 6, leaf.lightened(0.1))
		&"spruce":
			# Narrower than a conifer, in many short layers.
			_prism(st, Vector3.ZERO, Vector3(0.0, 1.6, 0.0), 0.26, 0.2, 5, wood)
			for i in 5:
				_cone(st, 0.8 + 1.25 * i, 1.35 - 0.22 * i, 1.9, 6, leaf.lightened(0.07 * i))
		&"birch":
			# A slim pale trunk with dark rings, a light upright crown.
			_prism(st, Vector3.ZERO, Vector3(0.0, 4.6, 0.0), 0.2, 0.1, 5, wood)
			for y: float in [0.7, 1.5, 2.1]:
				_prism(st, Vector3(0.0, y, 0.0), Vector3(0.0, y + 0.13, 0.0), 0.215 - 0.02 * y, 0.21 - 0.02 * y, 5, wood.darkened(0.7))
			_blob(st, Vector3(0.0, 4.5, 0.0), Vector3(1.1, 1.7, 1.1), leaf, 71)
			_blob(st, Vector3(0.45, 3.4, 0.25), Vector3(0.95, 0.85, 0.95), leaf.darkened(0.08), 72)
		&"dome":
			# A forked trunk under a wide round crown.
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.0, 0.0), 0.34, 0.26, 5, wood)
			_prism(st, Vector3(0.0, 1.9, 0.0), Vector3(0.9, 3.5, 0.3), 0.2, 0.1, 4, wood)
			_prism(st, Vector3(0.0, 1.9, 0.0), Vector3(-0.8, 3.6, -0.3), 0.2, 0.1, 4, wood)
			_blob(st, Vector3(1.05, 3.9, 0.4), Vector3(1.6, 1.25, 1.6), leaf, 73)
			_blob(st, Vector3(-1.0, 3.9, -0.5), Vector3(1.65, 1.3, 1.65), leaf.darkened(0.08), 74)
			_blob(st, Vector3(0.0, 4.7, 0.1), Vector3(1.5, 1.1, 1.5), leaf.lightened(0.08), 75)
		&"columnar":
			_prism(st, Vector3.ZERO, Vector3(0.0, 1.8, 0.0), 0.24, 0.2, 5, wood)
			_blob(st, Vector3(0.0, 3.3, 0.0), Vector3(0.95, 2.2, 0.95), leaf, 76, 0.12)
			_blob(st, Vector3(0.0, 5.2, 0.0), Vector3(0.7, 2.0, 0.7), leaf.lightened(0.07), 77, 0.12)
		&"umbrella":
			# Branches fan out under a flat top.
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.6, 0.0), 0.28, 0.2, 5, wood)
			for i in 3:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0 + 0.4)
				_prism(st, Vector3(0.0, 2.5, 0.0), out * 1.5 + Vector3(0.0, 4.1, 0.0), 0.15, 0.08, 4, wood)
			_blob(st, Vector3(0.0, 4.5, 0.0), Vector3(2.7, 0.55, 2.7), leaf, 78, 0.07)
			_blob(st, Vector3(0.4, 4.95, -0.2), Vector3(1.6, 0.5, 1.6), leaf.lightened(0.07), 79, 0.1)
		&"joshua":
			# Thick arms ending in spiky tufts.
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.2, 0.0), 0.3, 0.24, 5, wood)
			var ends: Array[Vector3] = [Vector3(0.1, 3.7, 0.0), Vector3(1.1, 3.0, 0.4), Vector3(-1.0, 3.2, 0.3), Vector3(-0.1, 2.9, -1.0)]
			for i in ends.size():
				_prism(st, Vector3(0.0, 1.7 + 0.12 * i, 0.0), ends[i], 0.18, 0.15, 4, wood.lightened(0.04 * i))
				_blob(st, ends[i] + Vector3(0.0, 0.2, 0.0), Vector3(0.5, 0.55, 0.5), leaf.lightened(0.05 * (i % 2)), 80 + i, 0.4)
		&"mangrove":
			# Stands on stilt roots (it grows in shallow water).
			for i in 6:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0 + 0.3 * (i % 2))
				_prism(st, out * (1.0 + 0.25 * (i % 2)) + Vector3(0.0, -0.4, 0.0), Vector3(0.0, 1.5 + 0.15 * (i % 2), 0.0), 0.07, 0.11, 4, wood.darkened(0.05 * (i % 2)))
			_prism(st, Vector3(0.0, 0.9, 0.0), Vector3(0.0, 3.4, 0.0), 0.24, 0.16, 5, wood)
			_blob(st, Vector3(0.0, 3.8, 0.0), Vector3(1.9, 1.1, 1.9), leaf, 85)
			_blob(st, Vector3(0.9, 3.2, -0.5), Vector3(1.2, 0.8, 1.2), leaf.darkened(0.08), 86)
		&"willow":
			# A low dome with a curtain of drooping strands round it.
			_prism(st, Vector3.ZERO, Vector3(0.0, 3.4, 0.0), 0.38, 0.24, 5, wood)
			_blob(st, Vector3(0.0, 4.0, 0.0), Vector3(2.1, 1.3, 2.1), leaf, 87, 0.12)
			for i in 22:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 22.0)
				var r := 1.6 + 0.2 * (i % 3)
				_prism(st, out * r + Vector3(0.0, 4.0 - 0.1 * (i % 3), 0.0), out * (r + 0.2) + Vector3(0.0, 0.9 + 0.35 * (i * 5 % 4), 0.0),
						0.24, 0.05, 3, Color(leaf.darkened(0.05 * (i % 4)), VINE))
		&"vine_tree":
			# A broadleaf with vines hanging from its crown and one winding up it.
			_prism(st, Vector3.ZERO, Vector3(0.0, 4.0, 0.0), 0.38, 0.24, 5, wood)
			_blob(st, Vector3(0.0, 4.7, 0.0), Vector3(2.3, 1.5, 2.3), leaf, 88)
			_blob(st, Vector3(1.2, 4.1, 0.5), Vector3(1.4, 1.0, 1.4), leaf.darkened(0.08), 89)
			var vine := Color(leaf.lightened(0.16), VINE)
			for i in 11:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 11.0 + 0.2 * (i % 2))
				var r := 1.0 + 0.4 * (i % 3)
				var low := 0.5 + 0.6 * (i * 3 % 5)
				var bend := out * (r + 0.12) + Vector3(0.0, (4.3 + low) * 0.5, 0.0)
				_prism(st, out * r + Vector3(0.0, 4.3, 0.0), bend, 0.05, 0.08, 3, vine.darkened(0.05 * (i % 3)))
				_prism(st, bend, out * r + Vector3(0.0, low, 0.0), 0.08, 0.02, 3, vine.darkened(0.05 * (i % 3)))
			for i in 5:
				var from := Vector3.RIGHT.rotated(Vector3.UP, 1.5 * i) * (0.4 - 0.02 * i) + Vector3(0.0, 0.7 * i, 0.0)
				var to := Vector3.RIGHT.rotated(Vector3.UP, 1.5 * (i + 1)) * (0.38 - 0.02 * i) + Vector3(0.0, 0.7 * (i + 1), 0.0)
				_prism(st, from, to, 0.07, 0.07, 3, vine.darkened(0.12))
		&"snag":
			# A burnt conifer: a bare spike with broken branch stubs.
			_prism(st, Vector3.ZERO, Vector3(0.1, 6.6, 0.0), 0.3, 0.05, 5, wood)
			for i in 8:
				var out := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
				var y := 1.8 + 0.55 * i
				_prism(st, Vector3(0.0, y, 0.0), out * (1.25 - 0.12 * i) + Vector3(0.0, y - 0.25, 0.0), 0.08, 0.02, 3, wood.lightened(0.05 * (i % 2)))
		&"broadleaf":
			# The trunk runs well up into the crown (its lumps reach down to ~2.7 m).
			_prism(st, Vector3.ZERO, Vector3(0.0, 4.0, 0.0), 0.38, 0.24, 5, wood)
			_blob(st, Vector3(0.0, 4.6, 0.0), Vector3(2.4, 1.9, 2.4), leaf, 11)
			_blob(st, Vector3(1.3, 3.8, 0.4), Vector3(1.5, 1.2, 1.5), leaf.darkened(0.08), 12)
			_blob(st, Vector3(-1.1, 4.0, -0.7), Vector3(1.6, 1.3, 1.6), leaf.lightened(0.06), 13)
		&"palm":
			_prism(st, Vector3.ZERO, Vector3(0.5, 2.6, 0.0), 0.24, 0.2, 5, wood)
			_prism(st, Vector3(0.5, 2.6, 0.0), Vector3(1.3, 5.0, 0.0), 0.2, 0.15, 5, wood)
			for i in 6:
				var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0)
				var side := dir.cross(Vector3.UP) * 0.45
				var top := Vector3(1.3, 5.0, 0.0)
				_tri(st, top - side, top + side + Vector3(0.0, 0.1, 0.0), top + dir * 2.6 - Vector3(0.0, 0.9, 0.0), leaf)
		&"cactus":
			_prism(st, Vector3.ZERO, Vector3(0.0, 3.0, 0.0), 0.4, 0.34, 6, leaf)
			_prism(st, Vector3(0.0, 1.3, 0.0), Vector3(0.9, 1.5, 0.0), 0.2, 0.2, 5, leaf.darkened(0.06))
			_prism(st, Vector3(0.9, 1.4, 0.0), Vector3(0.9, 2.3, 0.0), 0.2, 0.17, 5, leaf.darkened(0.06))
			_prism(st, Vector3(0.0, 1.8, 0.0), Vector3(-0.8, 2.0, 0.2), 0.18, 0.18, 5, leaf.lightened(0.05))
			_prism(st, Vector3(-0.8, 1.9, 0.2), Vector3(-0.8, 2.7, 0.2), 0.18, 0.15, 5, leaf.lightened(0.05))
		&"dead_tree":
			_prism(st, Vector3.ZERO, Vector3(0.2, 3.4, 0.0), 0.32, 0.18, 5, wood)
			_prism(st, Vector3(0.2, 3.4, 0.0), Vector3(-0.3, 5.4, 0.3), 0.18, 0.05, 4, wood)
			_prism(st, Vector3(0.1, 2.4, 0.0), Vector3(1.5, 3.9, 0.4), 0.13, 0.04, 4, wood.lightened(0.08))
			_prism(st, Vector3(0.15, 2.9, 0.0), Vector3(-1.2, 4.0, -0.8), 0.12, 0.04, 4, wood.darkened(0.08))
		&"rock":
			_blob(st, Vector3(0.0, 0.35, 0.0), Vector3(1.0, 0.7, 0.85), leaf, 21, 0.3)
		&"crystal":
			# A low rock with pointed crystals (secondary colour) growing out.
			_blob(st, Vector3(0.0, 0.25, 0.0), Vector3(0.9, 0.5, 0.8), leaf, 61, 0.3)
			var tips: Array[Vector3] = [Vector3(0.1, 1.7, 0.0), Vector3(0.75, 1.1, 0.35), Vector3(-0.6, 1.2, -0.3), Vector3(-0.2, 0.95, 0.7), Vector3(0.45, 0.9, -0.6)]
			for i in tips.size():
				var root := Vector3(tips[i].x * 0.4, 0.3, tips[i].z * 0.4)
				var c := wood.lightened(0.08 * (i % 3))
				_prism(st, root, root.lerp(tips[i], 0.75), 0.17 - 0.015 * i, 0.15 - 0.015 * i, 5, c)
				_prism(st, root.lerp(tips[i], 0.75), tips[i], 0.15 - 0.015 * i, 0.0, 5, c.lightened(0.1))
		&"reed":
			for i in 5:
				var a := TAU * i / 5.0
				var base := Vector3(cos(a), 0.0, sin(a)) * 0.25
				var side := Vector3(-sin(a), 0.0, cos(a)) * 0.07
				_tri(st, base - side, base + side, base * 1.9 + Vector3(0.0, 1.5 + 0.25 * (i % 2), 0.0), leaf.lightened(0.05 * i))
		&"berry_bush":
			_blob(st, Vector3(0.0, 0.55, 0.0), Vector3(0.95, 0.7, 0.95), leaf, 41)
			_blob(st, Vector3(-0.55, 0.38, -0.3), Vector3(0.5, 0.4, 0.5), leaf.darkened(0.1), 42)
			# Berries: small dark-red lumps on the outside (secondary colour).
			var rng := RandomNumberGenerator.new()
			rng.seed = 43
			for i in 14:
				var a := rng.randf() * TAU
				var up := rng.randf_range(0.15, 0.95)
				var dir := Vector3(cos(a) * sqrt(1.0 - up * up), up, sin(a) * sqrt(1.0 - up * up))
				_blob(st, Vector3(0.0, 0.55, 0.0) + dir * Vector3(0.98, 0.72, 0.98), Vector3.ONE * 0.11, wood, 50 + i, 0.1)
		_:  # bush
			_blob(st, Vector3(0.0, 0.5, 0.0), Vector3(0.9, 0.65, 0.9), leaf, 31)
			_blob(st, Vector3(0.6, 0.35, 0.3), Vector3(0.55, 0.42, 0.55), leaf.darkened(0.1), 32)
	st.generate_normals()
	return st


## What is left of a tree of this kind after a fire: its bare wood, leaves
## and vines gone, broken off at the top. Shades of white: the drawer gives
## the black (FireView). Null for plants that leave nothing (bushes, reeds).
static func build_charred(def: FloraDef) -> ArrayMesh:
	if not def.climbable:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)
	var wood := Color.WHITE
	match def.kind:
		&"redwood":
			_prism(st, Vector3.ZERO, Vector3(0.0, 0.8, 0.0), 0.46, 0.38, 7, wood)
			_prism(st, Vector3(0.0, 0.8, 0.0), Vector3(0.0, 6.6, 0.0), 0.38, 0.17, 7, wood)
			_splinters(st, Vector3(0.0, 6.6, 0.0), 0.17)
			_stubs(st, 3.6, 6.2, 9, 0.85, 0.09)
		&"conifer":
			_prism(st, Vector3.ZERO, Vector3(0.0, 5.6, 0.0), 0.28, 0.08, 5, wood)
			_splinters(st, Vector3(0.0, 5.6, 0.0), 0.08)
			_stubs(st, 1.4, 5.0, 8, 0.9, 0.07)
		&"spruce":
			_prism(st, Vector3.ZERO, Vector3(0.0, 6.0, 0.0), 0.26, 0.06, 5, wood)
			_splinters(st, Vector3(0.0, 6.0, 0.0), 0.06)
			_stubs(st, 0.9, 5.4, 11, 0.7, 0.06)
		&"snag":
			# Burnt once already: only a broken half is left.
			_prism(st, Vector3.ZERO, Vector3(0.05, 3.2, 0.0), 0.3, 0.17, 5, wood)
			_splinters(st, Vector3(0.05, 3.2, 0.0), 0.17)
			_stubs(st, 1.8, 2.8, 3, 0.5, 0.07)
		&"birch":
			_prism(st, Vector3.ZERO, Vector3(0.0, 4.3, 0.0), 0.2, 0.09, 5, wood)
			_splinters(st, Vector3(0.0, 4.3, 0.0), 0.09)
			_limbs(st, 2.6, 4, 0.75, 1.1, 0.06)
		&"columnar":
			_prism(st, Vector3.ZERO, Vector3(0.0, 5.2, 0.0), 0.24, 0.07, 5, wood)
			_splinters(st, Vector3(0.0, 5.2, 0.0), 0.07)
			_limbs(st, 1.7, 6, 0.45, 1.4, 0.06)
		&"dome":
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.0, 0.0), 0.34, 0.26, 5, wood)
			for tip: Vector3 in [Vector3(0.9, 3.5, 0.3), Vector3(-0.8, 3.6, -0.3)]:
				_prism(st, Vector3(0.0, 1.9, 0.0), tip, 0.2, 0.1, 4, wood)
				_prism(st, tip * 0.98, tip + Vector3(tip.x * 0.5, 0.8, -tip.z), 0.1, 0.02, 3, wood.darkened(0.1))
				_prism(st, tip * 0.98, tip + Vector3(-tip.x * 0.3, 0.9, tip.z * 1.5), 0.09, 0.02, 3, wood)
		&"umbrella":
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.6, 0.0), 0.28, 0.2, 5, wood)
			for i in 3:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0 + 0.4)
				var tip := out * 1.5 + Vector3(0.0, 4.1, 0.0)
				_prism(st, Vector3(0.0, 2.5, 0.0), tip, 0.15, 0.08, 4, wood)
				_prism(st, tip, tip + out.rotated(Vector3.UP, 0.6) * 0.8 + Vector3(0.0, 0.25, 0.0), 0.07, 0.02, 3, wood)
				_prism(st, tip, tip + out.rotated(Vector3.UP, -0.7) * 0.7 + Vector3(0.0, 0.35, 0.0), 0.07, 0.02, 3, wood)
		&"joshua":
			_prism(st, Vector3.ZERO, Vector3(0.0, 2.2, 0.0), 0.3, 0.24, 5, wood)
			var ends: Array[Vector3] = [Vector3(0.1, 3.7, 0.0), Vector3(1.1, 3.0, 0.4), Vector3(-1.0, 3.2, 0.3), Vector3(-0.1, 2.9, -1.0)]
			for i in ends.size():
				_prism(st, Vector3(0.0, 1.7 + 0.12 * i, 0.0), ends[i], 0.18, 0.12, 4, wood)
				_splinters(st, ends[i], 0.12)
		&"mangrove":
			for i in 6:
				var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0 + 0.3 * (i % 2))
				_prism(st, out * (1.0 + 0.25 * (i % 2)) + Vector3(0.0, -0.4, 0.0), Vector3(0.0, 1.5 + 0.15 * (i % 2), 0.0), 0.07, 0.11, 4, wood)
			_prism(st, Vector3(0.0, 0.9, 0.0), Vector3(0.0, 3.2, 0.0), 0.24, 0.12, 5, wood)
			_splinters(st, Vector3(0.0, 3.2, 0.0), 0.12)
			_limbs(st, 2.3, 4, 1.0, 0.9, 0.09)
		&"palm":
			# The leaning trunk, its head of leaves gone.
			_prism(st, Vector3.ZERO, Vector3(0.5, 2.6, 0.0), 0.24, 0.2, 5, wood)
			_prism(st, Vector3(0.5, 2.6, 0.0), Vector3(1.1, 4.3, 0.0), 0.2, 0.15, 5, wood)
			_splinters(st, Vector3(1.1, 4.3, 0.0), 0.15)
		&"dead_tree":
			_prism(st, Vector3.ZERO, Vector3(0.2, 3.2, 0.0), 0.32, 0.18, 5, wood)
			_splinters(st, Vector3(0.2, 3.2, 0.0), 0.18)
			_prism(st, Vector3(0.1, 2.4, 0.0), Vector3(0.8, 3.15, 0.2), 0.13, 0.07, 4, wood)
			_prism(st, Vector3(0.15, 2.9, 0.0), Vector3(-0.5, 3.45, -0.4), 0.12, 0.07, 4, wood)
		_:  # broadleaf, vine_tree, willow: a thick trunk and bare limbs
			_prism(st, Vector3.ZERO, Vector3(0.0, 3.6, 0.0), 0.38, 0.22, 5, wood)
			_splinters(st, Vector3(0.0, 3.6, 0.0), 0.22)
			_limbs(st, 2.6, 5, 1.5, 1.5, 0.14)
	st.generate_normals()
	return st.commit()


## Charred wood: the jagged top of a trunk broken off at `at`, `radius` thick.
static func _splinters(st: SurfaceTool, at: Vector3, radius: float) -> void:
	for i in 3:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0) * radius * 0.5
		_prism(st, at + out - Vector3(0.0, radius * 0.5, 0.0), at + out * 1.3 + Vector3(0.0, radius * (1.6 + 0.9 * i), 0.0), radius * 0.62, 0.0, 4, Color.WHITE)


## Charred wood: `count` short drooping branch stubs round a straight trunk
## between two heights, `length` long at the bottom and less higher up.
static func _stubs(st: SurfaceTool, from_y: float, to_y: float, count: int, length: float, radius: float) -> void:
	for i in count:
		var k := float(i) / maxi(count - 1, 1)
		var out := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i)
		var y := lerpf(from_y, to_y, k)
		_prism(st, Vector3(0.0, y, 0.0), out * length * (1.0 - 0.6 * k) + Vector3(0.0, y - 0.15, 0.0), radius, radius * 0.3, 3, Color.WHITE.darkened(0.08 * (i % 3)))


## Charred wood: `count` bare limbs rising from the trunk from `from_y` up,
## each reaching `out_by` m out and `up` m up, with a twig.
static func _limbs(st: SurfaceTool, from_y: float, count: int, out_by: float, up: float, radius: float) -> void:
	for i in count:
		var out := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * i + 0.3)
		var y := from_y + 0.22 * i
		var tip := out * out_by * (1.0 - 0.1 * i) + Vector3(0.0, y + up, 0.0)
		var root := Vector3(0.0, y, 0.0)
		_prism(st, root, tip, radius, radius * 0.35, 4, Color.WHITE)
		_prism(st, root.lerp(tip, 0.6), root.lerp(tip, 0.6) + out.rotated(Vector3.UP, 0.9) * out_by * 0.4 + Vector3(0.0, up * 0.35, 0.0), radius * 0.5, 0.01, 3, Color.WHITE.darkened(0.1))


## True for kinds made of single flat triangles, which must be drawn two-sided.
static func is_two_sided(kind: StringName) -> bool:
	return kind == &"palm" or kind == &"reed"


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.set_color(color)
	st.add_vertex(b)
	st.set_color(color)
	st.add_vertex(c)


## Cone with its base ring at `base_y`, pointing up, closed underneath (seen
## from below, a branch layer is solid and the trunk meets it).
static func _cone(st: SurfaceTool, base_y: float, radius: float, height: float, sides: int, color: Color) -> void:
	var tip := Vector3(0.0, base_y + height, 0.0)
	var middle := Vector3(0.0, base_y, 0.0)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var pa := Vector3(cos(a) * radius, base_y, sin(a) * radius)
		var pb := Vector3(cos(b) * radius, base_y, sin(b) * radius)
		# Godot front faces are clockwise seen from outside.
		_tri(st, pa, pb, tip, color.darkened(0.05 * (i % 2)))
		_tri(st, middle, pb, pa, color.darkened(0.25))


## Tapered tube from `from` to `to`. No end caps.
static func _prism(st: SurfaceTool, from: Vector3, to: Vector3, r_from: float, r_to: float, sides: int, color: Color) -> void:
	var axis := (to - from).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.BACK).normalized()
	var v := axis.cross(u)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var da := u * cos(a) + v * sin(a)
		var db := u * cos(b) + v * sin(b)
		var shade := color.darkened(0.06 * (i % 2))
		_tri(st, from + da * r_from, to + da * r_to, to + db * r_to, shade)
		_tri(st, from + da * r_from, to + db * r_to, from + db * r_from, shade)


## Lumpy ball: an icosahedron stretched to `radii`, each corner pushed in or
## out by up to `jitter` (fixed by `shape_seed`, so the mesh is always the same).
static func _blob(st: SurfaceTool, center: Vector3, radii: Vector3, color: Color, shape_seed: int, jitter: float = 0.18) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var corners: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces := PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	var rng := RandomNumberGenerator.new()
	rng.seed = shape_seed
	for i in corners.size():
		corners[i] = center + corners[i].normalized() * radii * (1.0 + rng.randf_range(-jitter, jitter))
	for f in range(0, faces.size(), 3):
		# Godot front faces are clockwise: swap two corners of each CCW face.
		_tri(st, corners[faces[f]], corners[faces[f + 2]], corners[faces[f + 1]], color.darkened(0.12 * rng.randf()))
