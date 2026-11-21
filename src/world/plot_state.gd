class_name PlotState
extends RefCounted
## One field plot's state (server state, saved and synced by the plot's
## index): its crop, stage (FieldRules), when that stage began, whether it
## was watered, how much a dragon has eaten of it, and how many times it has
## been sown. Plain class. See docs/design/farms.md, "Phase 26".

## Crop id (kept on stubble so it is drawn as that crop's stubble; cleared
## by ploughing).
var crop := &""
var stage := FieldRules.STUBBLE
## In-game hour the stage began; a stage that needs water times its growth
## from the watering.
var at := 0.0
var watered := false
## Portions a dragon has eaten.
var eaten := 0.0
## Sowings so far (seeds the next crop).
var cycle := 0


func copy() -> PlotState:
	var s := PlotState.new()
	s.from_save(to_save())
	return s


func equals(o: PlotState) -> bool:
	return crop == o.crop and stage == o.stage and is_equal_approx(at, o.at) \
		and watered == o.watered and is_equal_approx(eaten, o.eaten) and cycle == o.cycle


## [crop, stage, at, watered (0/1), eaten, cycle]
func to_save() -> Array:
	return [String(crop), stage, at, 1 if watered else 0, eaten, cycle]


func from_save(a: Array) -> void:
	if a.size() < 6:
		return
	crop = StringName(str(a[0]))
	stage = clampi(int(a[1]), FieldRules.STUBBLE, FieldRules.RIPE)
	at = float(a[2])
	watered = int(a[3]) != 0
	eaten = maxf(float(a[4]), 0.0)
	cycle = maxi(int(a[5]), 0)


func describe() -> String:
	return "%s %s" % [FieldRules.STAGE_NAMES[stage], crop if crop != &"" else "-"]
