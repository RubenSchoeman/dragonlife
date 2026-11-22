class_name FarmDef
extends Resource
## A style of farm (content/farms/*.tres): where it is built, its yard and
## buildings, the animals in its pens, its fields and its people. Each farm
## site (FarmSites) picks a style by its biome. See docs/design/farms.md and
## docs/ADDING_CONTENT.md.

@export var id: StringName
@export var display_name := ""
## Biome id -> weight: farms stand only in biomes some style has a weight
## for; each farm picks a style by these weights.
@export var biome_weights: Dictionary = {}

@export_group("Yard")
## Side of the square yard on its terrace (m), at most FarmSites.YARD.
@export var yard := 32.0
## The fence round the yard: height (m); the gate opening in its front
## (facing the castle) is `gate_width` wide.
@export var fence_height := 1.3
@export var gate_width := 4.0

@export_group("Buildings")
## Farmhouse and barn: width (x), wall height (y), depth (z) in m. The barn
## is the farm's store (Phase 27).
@export var house_size := Vector3(8.0, 3.0, 6.0)
@export var barn_size := Vector3(12.0, 4.5, 8.0)
## Most units of goods the barn's store holds (FarmStore).
@export var store_capacity := 120
## Coin in the store's purse at the start (Phase 29).
@export var start_coin := 60
## Coin it pays its castle each in-game day at Rent.RENT_HOUR (Phase 29).
@export var rent := 10

@export_group("Pens")
## Animal kind (a fauna id, Phase 25) -> head count; one fenced pen each.
@export var pens: Dictionary = {}
## Animal kind -> ground per head (m²); kinds not listed get
## `default_pen_area`. A pen is at least FarmLayout.PEN_MIN wide.
@export var pen_area: Dictionary = {}
@export var default_pen_area := 8.0

@export_group("Fields")
## Field plots wanted round the yard (fewer where the ground is too steep).
@export_range(0, 40) var plots := 8
## Side of a square plot (m).
@export var plot_size := 8.0
## Steepest slope a plot may have (degrees).
@export var max_field_slope := 15.0
## Crop id (CropDef) -> weight: what its fields are sown with.
@export var crop_weights: Dictionary = {}

@export_group("People")
## Farmers living here (Phase 26).
@export_range(0, 12) var farmers := 3

@export_group("Health")
## Full health per building kind (Phase 27: every elemental attack hurts
## every building, by the ability's `wood_ratio`).
@export var house_health := 300.0
@export var barn_health := 400.0
@export var well_health := 150.0
@export var fence_health := 60.0
## Share of a dragon's claw damage its timber takes.
@export var claw_ratio := 0.6

@export_group("Look")
@export var wood_color := Color(0.45, 0.32, 0.2)
@export var wall_color := Color(0.82, 0.78, 0.66)
@export var roof_color := Color(0.72, 0.6, 0.3)
@export var stone_color := Color(0.52, 0.5, 0.46)
@export var soil_color := Color(0.36, 0.26, 0.17)


static func by_id(p_id: StringName) -> FarmDef:
	return ContentRegistry.get_def("farms", p_id) as FarmDef


## Full health of a segment of `kind` (FarmLayout's kinds).
func health_of(kind: StringName) -> float:
	match kind:
		&"house": return house_health
		&"barn": return barn_health
		&"well": return well_health
		&"fence", &"pen_fence", &"pen_gate": return fence_health
	return 0.0


## Ground per head for an animal kind (m²).
func area_per_head(kind: StringName) -> float:
	return float(pen_area.get(kind, default_pen_area))


## The style for a farm in `biome`: a weighted pick with `roll` (0..1) among
## `defs` that have a weight there, or null when none has.
static func pick(defs: Array, biome: StringName, roll: float) -> FarmDef:
	var total := 0.0
	for def: FarmDef in defs:
		total += maxf(float(def.biome_weights.get(biome, 0.0)), 0.0)
	if total <= 0.0:
		return null
	var left := roll * total
	var last: FarmDef = null
	for def: FarmDef in defs:
		var w := maxf(float(def.biome_weights.get(biome, 0.0)), 0.0)
		if w <= 0.0:
			continue
		last = def
		left -= w
		if left < 0.0:
			return def
	return last


## What is wrong with the numbers (empty when all is well). Whether
## everything fits in the yard is checked by building it (test_farm_layout).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "farm %s" % id
	if yard > FarmSites.YARD or yard < 16.0:
		out.append("%s: yard must be 16..%.0f m" % [what, FarmSites.YARD])
	for v: Vector3 in [house_size, barn_size]:
		if v.x <= 0.0 or v.y <= 0.0 or v.z <= 0.0:
			out.append("%s: building sizes must be over 0" % what)
		elif maxf(v.x, v.z) > yard * 0.5:
			out.append("%s: a building wider than half the yard" % what)
	if fence_height <= 0.0 or gate_width < 2.0 or gate_width > yard * 0.5:
		out.append("%s: fence_height over 0, gate_width 2 m up to half the yard" % what)
	if plot_size < 4.0 or plot_size > 16.0:
		out.append("%s: plot_size must be 4..16 m" % what)
	if max_field_slope <= 0.0 or max_field_slope >= 45.0:
		out.append("%s: max_field_slope must be 0..45 degrees" % what)
	if plots > 0 and crop_weights.is_empty():
		out.append("%s: fields but no crop weights" % what)
	if default_pen_area <= 0.0:
		out.append("%s: default_pen_area must be over 0" % what)
	for kind: Variant in pens:
		if int(pens[kind]) < 1:
			out.append("%s: pen '%s' needs at least 1 head" % [what, kind])
	for kind: Variant in pen_area:
		if float(pen_area[kind]) <= 0.0:
			out.append("%s: pen_area '%s' must be over 0" % [what, kind])
	for weights: Dictionary in [biome_weights, crop_weights]:
		for key: Variant in weights:
			if float(weights[key]) <= 0.0:
				out.append("%s: weight '%s' must be over 0" % [what, key])
	if biome_weights.is_empty():
		out.append("%s: no biome weights (never built)" % what)
	for h: float in [house_health, barn_health, well_health, fence_health]:
		if h <= 0.0:
			out.append("%s: every health must be over 0" % what)
			break
	if store_capacity < 1:
		out.append("%s: store_capacity must be 1 or more" % what)
	if claw_ratio < 0.0:
		out.append("%s: claw_ratio must not be negative" % what)
	return out
