extends GutTest
## Phase 26 task 2: FarmWorkService (fields kept current near players,
## only touched farms saved, merged with the pens' records), the farm state
## record, a client's work-out matching the server's, and the drawn plants
## (FieldMeshes, FieldView, FarmLayer). See docs/design/farms.md, "Phase 26".

var _shape: TerrainShape
var _sites: FarmSites
var _farm: FarmSite


func before_all() -> void:
	_shape = TerrainShape.new(1)
	var castles := CastleSites.new(_shape, BiomeSet.load_content())
	_sites = FarmSites.new(castles)
	_farm = _sites.nearest(Vector3.ZERO)


func test_service_keeps_near_farms_current_and_saves_touched_ones() -> void:
	var fw := FarmWorkService.new(_sites)
	fw.update([_farm.centre], 8.0)
	assert_true(fw.works.has(_farm.id), "a farm near a player is looked at")
	var w := fw.work_of(_farm)
	assert_eq(w.plots.size(), _sites.plots_of(_farm).size())
	var v := w.version
	fw.update([_farm.centre], 8.0 + 24.0 * 3.0)
	assert_gt(w.version, v, "three days on: the plots moved and the version with them")
	var out := {}
	fw.add_to_save(out)
	assert_eq(out, {}, "untouched (only the clock moved it): nothing saved")
	w.set_plot(0, FieldRules.RIPE, &"wheat", 90.0)
	w.work(0, FieldRules.HARVEST, 90.5)
	out = {String(_farm.id): {"pens": {"cow": 1}}}
	fw.add_to_save(out)
	var rec: Dictionary = out[String(_farm.id)]
	assert_eq(int(rec["pens"]["cow"]), 1, "the pens' keys kept")
	assert_true(rec.has("plots") and rec.has("store") and rec.has("farmers"), str(rec.keys()))
	# Loaded before a look, applied on the first.
	var saved := JSON.parse_string(JSON.stringify(out)) as Dictionary
	var fresh := FarmWorkService.new(_sites)
	fresh.from_save(saved)
	assert_false(fresh.works.has(_farm.id))
	var again := {}
	fresh.add_to_save(again)
	assert_eq(JSON.stringify(again[String(_farm.id)]["plots"]), JSON.stringify(saved[String(_farm.id)]["plots"]), "kept as saved until looked at")
	var back := fresh.work_of(_farm)
	assert_eq(back.look_key(), w.look_key())
	assert_eq(int(back.store.units(&"wheat")), int(w.store.units(&"wheat")))
	# A pens-only record does not touch the fields.
	var other := FarmWorkService.new(_sites)
	other.from_save({String(_farm.id): {"pens": {"cow": 1}}})
	assert_false(other.work_of(_farm).differs())


func test_record_holds_pens_and_fields() -> void:
	var herds := FarmHerds.of(_farm)
	var w := FarmWork.of(_farm, 4)
	var r := EntitySync.farm_record(_farm.id, herds, w)
	assert_eq(r[0], String(_farm.id))
	assert_true((r[1] as Dictionary).has("pens") and (r[1] as Dictionary).has("plots"))
	assert_eq(int(r[2]), herds.version + w.version)
	var only := EntitySync.farm_record(_farm.id, null, w)
	assert_false((only[1] as Dictionary).has("pens"))


func test_a_client_works_out_what_the_server_has() -> void:
	var server := FarmWorkService.new(_sites)
	var t := 8.0
	while t < 8.0 + 24.0 * 5.0:
		t += 1.0  # the server: once an hour
		server.update([_farm.centre], t)
	var client := FarmWork.of(_farm, _sites.plots_of(_farm).size())
	client.advance(t)  # the client: in one go
	assert_eq(client.look_key(), server.work_of(_farm).look_key())


func test_a_clump_for_every_crop_and_stage() -> void:
	for crop: CropDef in ContentRegistry.all("crops"):
		for stage in FieldRules.STAGE_NAMES.size():
			var m := FieldMeshes.clump(crop, stage)
			if stage == FieldRules.PLOUGHED:
				assert_null(m, "ploughed: only the furrows")
				continue
			assert_not_null(m, "%s %s" % [crop.id, FieldRules.STAGE_NAMES[stage]])
			var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			assert_between(v.size() / 3, 2, 200, "%s %d: small" % [crop.id, stage])
			var top := 0.0
			for p in v:
				top = maxf(top, p.y)
			assert_lte(top, crop.height * 1.2 + 0.01, "%s %d: no taller than the crop" % [crop.id, stage])


func test_clumps_stand_on_their_plot_and_thin_when_eaten() -> void:
	var plots := _sites.plots_of(_farm)
	var wheat := CropDef.by_id(&"wheat")
	var p := plots[0]
	var full := FieldMeshes.spots(_farm, p, wheat, 0.0, _shape)
	assert_eq(full.size(), FieldMeshes.GRAIN_GRID * FieldMeshes.GRAIN_GRID)
	var xf := _farm.transform()
	for t in full:
		var o := t.origin
		assert_lte(maxf(absf(o.x - p.local.x), absf(o.z - p.local.z)), p.size * 0.5, "on the plot")
		var w := xf * o
		assert_almost_eq(o.y, _shape.height_at(w.x, w.z) - _farm.base + FarmMeshes.PLOT_LIFT, 0.01, "on the ground")
	var half := FieldMeshes.spots(_farm, p, wheat, 0.5, _shape)
	assert_between(half.size(), full.size() / 4, full.size() * 3 / 4, "half eaten: about half")
	assert_eq(FieldMeshes.spots(_farm, p, wheat, 1.0, _shape).size(), 0)


func test_field_view_rebuilds_only_on_change() -> void:
	var plots := _sites.plots_of(_farm)
	var view := FieldView.new(_farm, plots, _shape)
	add_child_autofree(view)
	var w := FarmWork.of(_farm, plots.size())
	for i in plots.size():
		w.set_plot(i, FieldRules.RIPE, &"wheat", 10.0)
	w.set_plot(1, FieldRules.PLOUGHED, &"", 10.0)
	view.show_states(w.plots)
	assert_eq(view.builds, 1)
	assert_eq(view.count_of(&"wheat", FieldRules.RIPE), (plots.size() - 1) * 49)
	view.show_states(w.plots)
	assert_eq(view.builds, 1, "the same look: nothing rebuilt")
	w.set_plot(0, FieldRules.SOWN, &"cabbage", 11.0)
	view.show_states(w.plots)
	assert_eq(view.builds, 2)
	assert_eq(view.count_of(&"cabbage", FieldRules.SOWN), 25)
	assert_eq(view.layer_count(), 2)


func test_layer_draws_the_fields_it_is_given() -> void:
	var layer := FarmLayer.new(_sites, _shape, true)
	add_child_autofree(layer)
	var w := FarmWork.of(_farm, _sites.plots_of(_farm).size())
	for i in w.plots.size():
		w.set_plot(i, FieldRules.GROWING, &"carrot", 10.0)
	layer.fields = func(_site: FarmSite) -> Array[PlotState]: return w.plots
	layer.update([], _farm.centre + Vector3(0, 30, 0))
	var view := layer.view_of(_farm.id)
	assert_not_null(view.fields)
	assert_eq(view.fields.count_of(&"carrot", FieldRules.GROWING), w.plots.size() * 25)
