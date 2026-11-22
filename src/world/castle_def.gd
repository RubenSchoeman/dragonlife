class_name CastleDef
extends Resource
## One style of human castle (`content/castles/<id>.tres`): its size, walls,
## towers, gate and keep, where it is built and who holds it. CastleLayout
## turns it into segments; CastleSites picks a style per site by the biome
## weights. See docs/design/castles.md.

@export var id: StringName
@export var display_name := ""
## Biome id -> weight of this style there. The biomes of all styles are the
## biomes castles are built in at all.
@export var biome_weights: Dictionary = {}

@export_group("Size")
## Side of the square footprint (m), the plinth included. At most
## CastleSites.FOOTPRINT (the site check's size).
@export var footprint := 48.0

@export_group("Walls")
@export var wall_height := 8.0
## Thick enough to land on and to walk along the top (m).
@export var wall_thickness := 3.0
## Long wall runs are cut into pieces at most this long (m), each with its
## own health (it breaks on its own).
@export var wall_piece := 12.0

@export_group("Towers")
## Square towers at the four corners, this wide and high (m).
@export var tower_size := 6.0
@export var tower_height := 12.0
## Extra towers along each side without the gate.
@export_range(0, 3) var side_towers := 0
## Two towers flanking the gate.
@export var gate_towers := false

@export_group("Gate")
## The opening (m). The gatehouse is as deep as a tower and 2 m over the wall.
@export var gate_width := 5.0
@export var gate_height := 5.0

@export_group("Keep")
## A square keep at the back of the courtyard, opposite the gate (m).
@export var keep_size := 12.0
@export var keep_height := 16.0
## Room left between the keep and the back wall (m).
@export var keep_gap := 2.0

@export_group("Health")
## Hit points of each segment of a kind.
@export var wall_health := 400.0
@export var tower_health := 700.0
@export var gate_health := 300.0
@export var keep_health := 1200.0
## Share of a dragon's claw damage its stone takes (Phase 20; breath and
## shots: AbilityDef.stone_ratio).
@export var claw_ratio := 0.5

@export_group("Garrison")
## Human role id (content/humans, Phase 16) -> how many live here at most.
@export var garrison: Dictionary = {}
## Catapults in the courtyard (Phase 17).
@export_range(0, 8) var catapults := 0
## Tame horses kept in the stable, an open shed in a courtyard corner
## (Phase 18). They are counted as the garrison role `horse`.
@export_range(0, 16) var stable := 0
## XP for clearing it (every human of it dead, Phase 20), to each player
## within GarrisonService.ENTER of it (times the world's XP ratio).
@export var clear_xp := 200.0

@export_group("Farms")
## How many farms it has round it (Phase 23): a seeded count in
## farms_min..farms_max, each FarmSites.NEAR..FAR m out, fewer where the
## ground allows no more.
@export_range(0, 3) var farms_min := 1
@export_range(0, 3) var farms_max := 2

@export_group("Raids")
## A built nest within this flat distance (m) of the castle's middle is
## raided (Phase 21, RaidRules; at most RaidRules.SEARCH).
@export var raid_range := 1500.0
## In-game days between raids on one nest, drawn between these.
@export var raid_days_min := 2.0
@export var raid_days_max := 4.0
## Raiders wanted: raid_base + raid_per_level x the owner's level, x the
## world's `raids` ratio...
@export var raid_base := 3.0
@export var raid_per_level := 0.25
## ...and this share of the humans left stays home (at least one goes).
@export_range(0.0, 1.0) var raid_keep := 0.25
## In-game hours before a raid that the nest's players hear the war horn.
@export var raid_warning := 1.0
## In-game hours a raid party stays at the nest before it turns for home
## (counted from when the first of it gets there; one that never gets
## there turns after twice this from the start).
@export var raid_time := 6.0

@export_group("Farms' defence")
## Most humans sent out when one of its farms raises the alarm (Phase 28,
## SallyRules; a home guard stays, as for a raid).
@export_range(0, 16) var sally_max := 4
## Units its store holds (Phase 28: its farms' farmers carry goods there).
@export var store_capacity := 300
## Coin in the castle's purse at the start (Phase 29; it pays its farms
## for their loads).
@export var start_coin := 400
## Days of its full garrison's food its store holds at the start (Phase 29,
## CastleFood.start_stock: in its farms' crops).
@export var start_food_days := 3.0

@export_group("Look")
@export var stone_color := Color(0.56, 0.54, 0.5)
@export var roof_color := Color(0.42, 0.22, 0.16)


static func by_id(p_id: StringName) -> CastleDef:
	return ContentRegistry.get_def("castles", p_id) as CastleDef


## Health of a segment of `kind` (&"wall", &"tower", &"gate", &"keep").
func health_of(kind: StringName) -> float:
	match kind:
		&"wall": return wall_health
		&"tower": return tower_health
		&"gate": return gate_health
		&"keep": return keep_health
	return 0.0


## The style for a site in `biome`: a weighted pick with `roll` (0..1) among
## `defs` that have a weight there, or null when none has.
static func pick(defs: Array, biome: StringName, roll: float) -> CastleDef:
	var total := 0.0
	for def: CastleDef in defs:
		total += maxf(float(def.biome_weights.get(biome, 0.0)), 0.0)
	if total <= 0.0:
		return null
	var left := roll * total
	var last: CastleDef = null
	for def: CastleDef in defs:
		var w := maxf(float(def.biome_weights.get(biome, 0.0)), 0.0)
		if w <= 0.0:
			continue
		last = def
		left -= w
		if left < 0.0:
			return def
	return last


## What is wrong with the numbers (empty when all is well).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	var what := "castle %s" % id
	if start_food_days < 0.0:
		out.append("%s: start_food_days must not be negative" % what)
	if store_capacity < 1:
		out.append("%s: store_capacity must be 1 or more" % what)
	if footprint > CastleSites.FOOTPRINT:
		out.append("%s: footprint %.0f is over CastleSites.FOOTPRINT (%.0f)" % [what, footprint, CastleSites.FOOTPRINT])
	for v: float in [footprint, wall_height, wall_thickness, wall_piece, tower_size, tower_height, gate_width, gate_height, keep_size, keep_height]:
		if v <= 0.0:
			out.append("%s: every size must be over 0" % what)
			break
	if wall_thickness > tower_size:
		out.append("%s: walls are thicker than the towers" % what)
	if gate_height >= wall_height + CastleLayout.GATEHOUSE_LIFT - 1.0:
		out.append("%s: the gate is as high as its gatehouse" % what)
	var run := footprint - 2.0 * tower_size
	var gate_span := gate_width + 2.0 * wall_thickness + (2.0 * tower_size if gate_towers else 0.0)
	if gate_span > run - 2.0:
		out.append("%s: the gate does not fit between the corner towers" % what)
	if side_towers * tower_size > run - 2.0:
		out.append("%s: the side towers do not fit between the corner towers" % what)
	var inside := footprint - tower_size - wall_thickness
	if keep_size + keep_gap > inside - 8.0:
		out.append("%s: the keep leaves no courtyard (at least 8 m)" % what)
	if keep_size > inside - 2.0 * (tower_size - wall_thickness) * 0.5 - 2.0:
		out.append("%s: the keep is too wide for the courtyard" % what)
	if biome_weights.is_empty():
		out.append("%s: no biome weights (never built)" % what)
	for biome_id: Variant in biome_weights:
		if float(biome_weights[biome_id]) <= 0.0:
			out.append("%s: biome '%s' has no weight" % [what, biome_id])
	if raid_range < 0.0 or raid_range > RaidRules.SEARCH:
		out.append("%s: raid_range must be 0..%.0f" % [what, RaidRules.SEARCH])
	if raid_days_min <= 0.0 or raid_days_max < raid_days_min:
		out.append("%s: raid days need 0 < raid_days_min <= raid_days_max" % what)
	if raid_base < 0.0 or raid_per_level < 0.0 or raid_keep < 0.0 or raid_keep >= 1.0:
		out.append("%s: raid_base and raid_per_level must not be negative, raid_keep 0..1" % what)
	if raid_warning < 0.0 or raid_warning >= raid_days_min * 24.0:
		out.append("%s: raid_warning must be 0 up to less than raid_days_min in hours" % what)
	if raid_time <= 0.0:
		out.append("%s: raid_time must be over 0" % what)
	if farms_min < 0 or farms_max < farms_min or farms_max > FarmSites.MAX_FARMS:
		out.append("%s: farms need 0 <= farms_min <= farms_max <= %d" % [what, FarmSites.MAX_FARMS])
	for role: Variant in garrison:
		if int(garrison[role]) < 0:
			out.append("%s: garrison '%s' below 0" % [what, role])
	return out
