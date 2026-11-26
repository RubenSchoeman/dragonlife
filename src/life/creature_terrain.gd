class_name CreatureTerrain
extends RefCounted
## What animals know of the ground: height and water depth at (x, z),
## worked out from the terrain formula (not voxels: the server has voxels
## only round the host's camera). This base class is flat dry ground at
## y = 0; WorldCreatureTerrain is the real one; tests make their own.


## Vector2(ground height, water depth above the ground) at (x, z).
func sample(x: float, z: float) -> Vector2:
	return Vector2(0.0 * x * z, 0.0)


## The ancient tree whose body may reach (x, z), or null (here: none).
func tree_at(_x: float, _z: float) -> AncientTreeSite:
	return null


## `tree` (CatClimb's) with its foot put on the ground here.
func grounded(tree: Dictionary) -> Dictionary:
	var foot: Vector3 = tree["foot"]
	foot.y = sample(foot.x, foot.z).x
	tree["foot"] = foot
	return tree


## A tree near `from` for a cat to rest in (CatClimb's tree), or {}
## (here: none).
func rest_tree(_from: Vector3) -> Dictionary:
	return {}


## As `sample`, for a creature at height `y`: where the land has a raised
## floor (an ancient tree's branches and crown), the first floor under `y`.
## Here: the same as `sample`.
func sample_near(x: float, z: float, _y: float) -> Vector2:
	return sample(x, z)
