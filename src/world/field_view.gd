class_name FieldView
extends Node3D
## The plants on one farm's field plots (machines that draw): one
## MultiMeshInstance3D per crop and stage the farm's plots show, rebuilt only
## when the plots' look (crop, stage, eaten) changes. A child of the farm's
## FarmView, so in the farm's own frame. See docs/design/farms.md,
## "Phase 26".

var site: FarmSite
var plots: Array[FarmPlot] = []
var shape: TerrainShape
## The look it shows (FarmWork.look_key of the states drawn).
var shown_key := ""
## Rebuilds so far (tests).
var builds := 0
## "crop:stage" -> MultiMeshInstance3D
var _layers := {}


func _init(p_site: FarmSite, p_plots: Array[FarmPlot], p_shape: TerrainShape) -> void:
	site = p_site
	plots = p_plots
	shape = p_shape
	name = "Fields"


## Shows the plots in `states` (by plot index); does nothing when they look
## as they did.
func show_states(states: Array[PlotState]) -> void:
	var parts := PackedStringArray()
	for s in states:
		parts.append(FarmWork.key_of(s))
	var key := ",".join(parts)
	if key == shown_key:
		return
	shown_key = key
	builds += 1
	var groups := {}  # "crop:stage" -> Array[Transform3D]
	for i in mini(states.size(), plots.size()):
		var s := states[i]
		var crop := CropDef.by_id(s.crop)
		if crop == null or not FieldMeshes.drawn(s.stage):
			continue
		var share := 0.0
		if s.eaten > 0.0 and crop.portions > 0.0:
			share = s.eaten / crop.portions
		var k := "%s:%d" % [crop.id, s.stage]
		if not groups.has(k):
			groups[k] = []
		(groups[k] as Array).append_array(FieldMeshes.spots(site, plots[i], crop, share, shape))
	for k: String in _layers.keys():
		if not groups.has(k):
			(_layers[k] as Node).queue_free()
			_layers.erase(k)
	for k: String in groups:
		var parts_k := k.split(":")
		var mesh := FieldMeshes.clump(CropDef.by_id(StringName(parts_k[0])), int(parts_k[1]))
		var xs: Array = groups[k]
		var mmi: MultiMeshInstance3D = _layers.get(k)
		if mmi == null:
			mmi = MultiMeshInstance3D.new()
			mmi.name = k.replace(":", "_")
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			_layers[k] = mmi
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xs.size()
		for j in xs.size():
			mm.set_instance_transform(j, xs[j])
		mmi.multimesh = mm


## Instances drawn of crop `crop` at `stage` (tests).
func count_of(crop: StringName, stage: int) -> int:
	var mmi: MultiMeshInstance3D = _layers.get("%s:%d" % [crop, stage])
	return mmi.multimesh.instance_count if mmi != null and mmi.multimesh != null else 0


func layer_count() -> int:
	return _layers.size()
