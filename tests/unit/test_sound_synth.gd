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
	for def: SoundDef in defs:
		assert_eq(def.problems(), PackedStringArray(), "%s has no problems" % def.id)
		var s := SoundSynth.render(def, 0)
		assert_eq(s.size(), int(def.length * SoundSynth.MIX_RATE), "%s length" % def.id)
		assert_almost_eq(_peak(s), SoundSynth.PEAK, 0.001, "%s is normalised" % def.id)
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
	SoundBank.warm()
	for id in ContentRegistry.ids("sounds"):
		assert_true(SoundBank.is_baked(StringName(id)))
	gut.p("baked every sound in %d ms" % SoundBank.bake_msec)
	assert_lt(SoundBank.bake_msec, 3000)
