extends GutTest
## SoundDef recipes, SoundSynth and SoundBank: every recipe in content
## renders within the peak, takes are deterministic and differ, streams
## are 16-bit mono.


func _def(layers: Array, length := 0.2) -> SoundDef:
	var d := SoundDef.new()
	d.id = &"test"
	d.layers = layers
	d.length = length
	return d


func _peak(s: PackedFloat32Array) -> float:
	var p := 0.0
	for x in s:
		p = maxf(p, absf(x))
	return p


func test_every_sound_in_content_is_well_made() -> void:
	var defs := ContentRegistry.all("sounds")
	assert_gt(defs.size(), 10)
	# Rendered on the worker pool (render is plain and static), checked here.
	var renders := []
	renders.resize(defs.size())
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void:
		renders[i] = SoundSynth.render(defs[i], 0), defs.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	for k in defs.size():
		var def: SoundDef = defs[k]
		assert_eq(def.problems(), PackedStringArray(), "%s has no problems" % def.id)
		var s: PackedFloat32Array = renders[k]
		assert_eq(s.size(), int(def.length * SoundSynth.MIX_RATE), "%s length" % def.id)
		assert_almost_eq(_peak(s), SoundSynth.PEAK, 0.001, "%s is normalised" % def.id)
		if not def.loop:
			assert_almost_eq(s[s.size() - 1], 0.0, 0.0001, "%s ends in silence" % def.id)


func test_every_body_cue_has_a_sound() -> void:
	for cue in DragonSoundCues.ALL:
		if cue == DragonSoundCues.BREATH:
			continue  # each ability names its own (checked by the registry)
		assert_true(SoundDef.exists(cue), "content/sounds/%s.tres" % cue)


func test_takes_are_deterministic_and_differ() -> void:
	var def := SoundDef.load_by_id(&"footstep")
	assert_eq(SoundSynth.render(def, 1), SoundSynth.render(def, 1))
	assert_ne(SoundSynth.render(def, 0), SoundSynth.render(def, 1))
	assert_eq(SoundSynth.variant_pitch(def, 0), 1.0)
	assert_almost_eq(SoundSynth.variant_pitch(def, 2), 1.0, def.variant_spread)


func test_sine_has_its_frequency() -> void:
	# 100 Hz for 0.5 s: 100 upward zero crossings (within one).
	var s := SoundSynth.render(_def([{"wave": "sine", "freq": 100.0, "attack": 0.001, "decay": 5.0}], 1.0))
	var ups := 0
	for i in range(1, int(0.5 * SoundSynth.MIX_RATE)):
		if s[i - 1] < 0.0 and s[i] >= 0.0:
			ups += 1
	assert_almost_eq(ups, 50, 1)


func test_decay_and_delay() -> void:
	var s := SoundSynth.render(_def([{"wave": "square", "freq": 200.0, "attack": 0.001, "decay": 0.05, "delay": 0.1}], 0.4))
	var rate := SoundSynth.MIX_RATE
	assert_eq(_peak(s.slice(0, int(0.099 * rate))), 0.0, "silent before the delay")
	assert_gt(_peak(s.slice(int(0.1 * rate), int(0.12 * rate))), 0.5, "loud just after")
	assert_lt(_peak(s.slice(int(0.25 * rate), int(0.39 * rate))), 0.01, "faded after its decay")


func test_low_pass_quietens_noise() -> void:
	var open := SoundSynth.render(_def([{"wave": "noise", "attack": 0.001, "decay": 5.0}, {"wave": "sine", "freq": 50.0, "decay": 5.0, "volume": 0.5}]))
	var shut := SoundSynth.render(_def([{"wave": "noise", "cutoff": 100.0, "attack": 0.001, "decay": 5.0}, {"wave": "sine", "freq": 50.0, "decay": 5.0, "volume": 0.5}]))
	# Sample-to-sample change: noise jumps, filtered noise does not.
	var jump := func(s: PackedFloat32Array) -> float:
		var sum := 0.0
		for i in range(1, s.size()):
			sum += absf(s[i] - s[i - 1])
		return sum
	assert_lt(jump.call(shut), jump.call(open) * 0.3)


func test_problems_are_reported() -> void:
	var d := _def([{"wave": "kazoo", "decay": 0.0, "colour": 1}], 0.0)
	d.bus = &"Nowhere"
	var p := d.problems()
	assert_eq(p.size(), 5, str(p))


func test_stream_is_16_bit_mono() -> void:
	var s := SoundSynth.render(SoundDef.load_by_id(&"bite_snap"))
	var w := SoundSynth.to_stream(s)
	assert_eq(w.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_false(w.stereo)
	assert_eq(w.mix_rate, SoundSynth.MIX_RATE)
	assert_eq(w.data.size(), s.size() * 2)


func test_bank_bakes_once_and_wraps_variants() -> void:
	SoundBank.clear()
	assert_false(SoundBank.is_baked(&"chomp"))
	var a := SoundBank.stream(&"chomp", 0)
	assert_true(SoundBank.is_baked(&"chomp"))
	var def := SoundDef.load_by_id(&"chomp")
	assert_same(SoundBank.stream(&"chomp", def.variants), a)
	assert_null(SoundBank.stream(&"no_such_sound"))


func test_warm_bakes_all_quickly() -> void:
	SoundBank.clear()
	var skip := Ambience.sound_ids()
	SoundBank.warm(skip)
	for id in ContentRegistry.ids("sounds"):
		assert_eq(SoundBank.is_baked(StringName(id)), not skip.has(StringName(id)), "%s baked unless the ambience's" % id)
	gut.p("baked every sound but the ambience's in %d ms" % SoundBank.bake_msec)
	assert_lt(SoundBank.bake_msec, 3000)


func test_background_bake() -> void:
	SoundBank.clear()
	var task := SoundBank.bake_in_background(&"wind")
	assert_gt(task, -1)
	assert_eq(SoundBank.bake_in_background(&"wind"), -1, "not twice")
	SoundBank.finish_background(&"wind", task)
	assert_true(SoundBank.is_baked(&"wind"))
	assert_eq(SoundBank.stream(&"wind").loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_eq(SoundBank.bake_in_background(&"wind"), -1, "already baked")
	assert_eq(SoundBank.bake_in_background(&"nope"), -1, "unknown")


func test_a_loop_is_steady_and_runs_into_its_start() -> void:
	var d := _def([{"wave": "sine", "freq": 100.0, "decay": 0.01}], 1.0)
	d.loop = true
	var s := SoundSynth.render(d)
	var n := int(SoundSynth.MIX_RATE * 1.0)
	assert_eq(s.size(), n, "a loop keeps its length")
	# No envelope: still sounding at the end though decay is 10 ms.
	var late := 0.0
	for i in range(n - 2000, n):
		late = maxf(late, absf(s[i]))
	assert_gt(late, 0.8, "a loop does not decay")
	# 100 Hz in a 1 s loop: the end runs smoothly into the start.
	assert_lt(absf(s[n - 1] - s[0]), 0.05, "no seam between end and start")
	var stream := SoundSynth.to_stream(s, SoundSynth.MIX_RATE, true)
	assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_eq(stream.loop_end, n)
	assert_eq(SoundSynth.to_stream(s).loop_mode, AudioStreamWAV.LOOP_DISABLED)


func test_noise_loop_has_no_seam_jump() -> void:
	var d := _def([{"wave": "noise", "cutoff": 300.0}], 2.0)
	d.loop = true
	var s := SoundSynth.render(d)
	var biggest := 0.0
	for i in range(1, s.size()):
		biggest = maxf(biggest, absf(s[i] - s[i - 1]))
	# The step from the last sample back to the first is no bigger than the
	# steps inside the loop.
	assert_lt(absf(s[0] - s[s.size() - 1]), biggest * 1.5 + 0.001)


func test_tremolo_swells_and_dips() -> void:
	var d := _def([{"wave": "sine", "freq": 400.0, "tremolo_rate": 2.0, "tremolo_depth": 1.0}], 1.0)
	d.loop = true
	var s := SoundSynth.render(d)
	var rate := SoundSynth.MIX_RATE
	# 2 Hz: loudest at 0 s and 0.5 s, silent at 0.25 s and 0.75 s.
	var around := func(t: float) -> float:
		var p := 0.0
		for i in range(int((t - 0.01) * rate), int((t + 0.01) * rate)):
			p = maxf(p, absf(s[posmod(i, s.size())]))
		return p
	assert_lt(float(around.call(0.25)), 0.1)
	assert_gt(float(around.call(0.5)), 0.8)
	assert_lt(float(around.call(0.75)), 0.1)


func test_loop_problems() -> void:
	var d := _def([{"wave": "noise", "tremolo_depth": 1.5}], 0.5)
	d.loop = true
	var text := "\n".join(d.problems())
	assert_string_contains(text, "at least")
	assert_string_contains(text, "tremolo_depth")


## Mean step between samples over mean level: high for hiss, low for rumble.
func _roughness(s: PackedFloat32Array) -> float:
	var step := 0.0
	var level := 0.0
	for i in range(1, s.size()):
		step += absf(s[i] - s[i - 1])
		level += absf(s[i])
	return step / maxf(level, 0.0001)


func test_more_poles_is_a_deeper_rumble() -> void:
	var one := SoundSynth.render(_def([{"wave": "noise", "cutoff": 300.0}], 1.0))
	var two := SoundSynth.render(_def([{"wave": "noise", "cutoff": 300.0, "poles": 2}], 1.0))
	assert_lt(_roughness(two), _roughness(one) * 0.8, "a steeper low-pass leaves less hiss")


func test_highpass_and_band_shape_noise() -> void:
	var low := SoundSynth.render(_def([{"wave": "noise", "cutoff": 2000.0}], 1.0))
	var high := SoundSynth.render(_def([{"wave": "noise", "cutoff": 2000.0, "highpass": 800.0}], 1.0))
	assert_gt(_roughness(high), _roughness(low), "a high-pass takes out the low end")
	var band := SoundSynth.render(_def([{"wave": "noise", "band": 400.0, "band_q": 12.0, "wobble_rate": 0.5, "wobble_depth": 0.3}], 2.0))
	assert_almost_eq(_peak(band), SoundSynth.PEAK, 0.001, "a resonant band stays stable and is normalised")
	assert_lt(_roughness(band), _roughness(low), "a 400 Hz band is no hiss")


func test_filter_problems() -> void:
	assert_eq(_def([{"wave": "noise", "poles": 5}]).problems().size(), 1, "poles 1..4")
	assert_eq(_def([{"wave": "noise", "band": 5000.0}]).problems().size(), 1, "a band too high for the mix rate")
	assert_eq(_def([{"wave": "noise", "band": 500.0, "band_q": 40.0}]).problems().size(), 1, "band_q 0.5..30")
	assert_eq(_def([{"wave": "noise", "band": 500.0, "band_q": 8.0, "poles": 3, "highpass": 100.0}]).problems().size(), 0)


func test_drops_patter() -> void:
	var drops := SoundSynth.render(_def([{"wave": "drops", "density": 20.0, "drop_decay": 0.004}], 2.0))
	assert_almost_eq(_peak(drops), SoundSynth.PEAK, 0.001, "drops are normalised")
	var quiet := 0
	for x in drops:
		if absf(x) < 0.01:
			quiet += 1
	assert_gt(quiet, drops.size() / 2, "sparse drops leave mostly quiet between them")
	assert_eq(_def([{"wave": "drops", "density": 0.0}]).problems().size(), 1, "drops need a density")
