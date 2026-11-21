class_name FarmSite
extends RefCounted
## Where one farm stands: worked out by FarmSites from the seed and its
## castle, the same on every machine (never sent or saved; a farm's state is
## saved by its `id`). See docs/design/farms.md.

## The castle it belongs to (CastleSite.id) and its number there (0, 1, 2).
var castle_id := &""
var index := 0
## Save and network key: "<castle id>/<index>" ("4_-2/1").
var id := &""
## The middle of the yard, on its timber plinth's top (x, z; y = `base`).
var centre := Vector3.ZERO
## Turn of the whole farm about the up axis (rad). The yard's front (local
## -z) faces its castle.
var yaw := 0.0
## Side of the square yard (m): FarmSites.YARD.
var footprint := 0.0
## Lowest and highest ground under the yard (m); the plinth's top is `base`.
var ground_low := 0.0
var ground_high := 0.0
var base := 0.0
## Biome under the middle.
var biome := &""
## Flat distance from its castle's middle (m).
var distance := 0.0
## Seeds the farm's layout and stock.
var layout_seed := 0
## Its style, picked by the biome's weights.
var def: FarmDef
## Its field plots (FarmSites.plots_of lays them on first ask).
var plots: Array[FarmPlot] = []
var plots_laid := false
## Broken buildings and fences (segment index -> true; Phase 27 breaks
## them, the console's `farm fence break` for now). Change it through
## `set_broken` so `broken_version` moves (FarmGround rebuilds its grid).
var broken := {}
var broken_version := 0
var _layout: FarmLayout


## Its yard: fence, buildings, pens, well (worked out on first use).
func layout() -> FarmLayout:
	if _layout == null and def != null:
		_layout = FarmLayout.build(def, layout_seed)
	return _layout


## Marks segment `index` broken (or whole again).
func set_broken(index: int, is_broken: bool = true) -> void:
	if is_broken == broken.has(index):
		return
	if is_broken:
		broken[index] = true
	else:
		broken.erase(index)
	broken_version += 1


## The ramp from the gate down the terrace's front: its length and fall (m).
## It falls to the lowest ground under the yard (sinking into higher ground),
## RAMP_SLOPE m down a metre out, RAMP_MIN..RAMP_MAX long.
const RAMP_SLOPE := 0.6
const RAMP_MIN := 2.0
const RAMP_MAX := 12.0


func ramp_size() -> Vector2:
	var drop := maxf(base - ground_low, 0.0)
	return Vector2(clampf(drop / RAMP_SLOPE, RAMP_MIN, RAMP_MAX), drop)


## Whether local (x, z) is on the gate ramp, widened by `margin` (m).
func on_ramp(local: Vector2, margin: float = 0.0) -> bool:
	if def == null:
		return false
	var half := footprint * 0.5
	return absf(local.x) <= def.gate_width * 0.5 + margin and local.y <= -half + margin \
			and local.y >= -half - ramp_size().x - margin


## Yaw that turns the local front (-z) towards world direction `dir` (x, z).
static func yaw_facing(dir: Vector2) -> float:
	return atan2(dir.x, -dir.y)


## The farm's frame in the world (as CastleSite.transform: local x and z
## turned by `yaw`, a turn of -yaw about the up axis).
func transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -yaw), centre)


## World point -> the farm's own frame.
func to_local(p: Vector3) -> Vector3:
	return transform().affine_inverse() * p


## Whether (x, z) lies inside the yard, widened by `margin` (m) each way.
func covers(x: float, z: float, margin: float = 0.0) -> bool:
	var local := Vector2(x - centre.x, z - centre.z).rotated(-yaw)
	var half := footprint * 0.5 + margin
	return absf(local.x) <= half and absf(local.y) <= half


func describe() -> String:
	return "%s %s at (%.0f, %.0f, %.0f), %.0f m from its castle, %s, ground %.1f..%.1f" % [
			def.id if def != null else &"farm", id, centre.x, centre.y, centre.z, distance, biome, ground_low, ground_high]
