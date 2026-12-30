class_name SoundSynth
extends RefCounted
## Turns a SoundDef recipe into samples: each layer is a wave or noise with
## a pitch sweep, an optional vibrato, a low-pass sweep and an attack/decay
## envelope; the layers are summed and the result peak-normalised. A variant
## is deterministic (its own noise and a small pitch shift). Plain rules.
## See docs/design/polish.md.

const MIX_RATE := 22050
const PEAK := 0.9
## Envelope level below which a decaying layer stops (-60 dB).
const SILENT := 0.001
## ln(100): decay is the time to fall to -40 dB.
const DECAY_LN := 4.60517
## Seconds faded out at the very end (no click when the sound is cut).
const TAIL_FADE := 0.005
## A loop's end is cross-faded into its start over this share of its length
## (at most LOOP_FADE_MAX seconds), so it repeats without a seam.
const LOOP_FADE := 0.25
const LOOP_FADE_MAX := 0.5

enum { NOISE, SINE, TRIANGLE, SAW, SQUARE, DROPS }
const WAVES := {&"noise": NOISE, &"sine": SINE, &"triangle": TRIANGLE, &"saw": SAW, &"square": SQUARE, &"drops": DROPS}


## Mono samples in -PEAK..PEAK (all zero if the recipe makes silence).
static func render(def: SoundDef, variant: int = 0, mix_rate: int = MIX_RATE) -> PackedFloat32Array:
	var n := maxi(int(def.length * mix_rate), 1)
	var fade_n := loop_fade_samples(def, mix_rate)
	var out := PackedFloat32Array()
	out.resize(n + fade_n)
	out.fill(0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [def.id, variant])
	var pitch := variant_pitch(def, variant)
	for i in def.layers.size():
		_add_layer(out, def.layer(i), pitch, mix_rate, rng, def.loop)
	if def.loop:
		# The samples past the end fade out over the start as it fades in,
		# so the end runs on into the start. Linear: tones that repeat
		# exactly do not swell (noise dips a little mid-fade).
		for i in fade_n:
			var w := float(i) / fade_n
			out[i] = out[i] * w + out[n + i] * (1.0 - w)
		out.resize(n)
	var peak := 0.0
	for s in out:
		peak = maxf(peak, absf(s))
	if peak > 0.0:
		var gain := PEAK / peak
		var fade := maxi(int(TAIL_FADE * mix_rate), 1)
		for i in n:
			var g := gain
			if not def.loop and i >= n - fade:
				g *= float(n - 1 - i) / fade
			out[i] *= g
	return out


## The fixed pitch ratio of a variant (variant 0 is the recipe as written).
static func variant_pitch(def: SoundDef, variant: int) -> float:
	if variant == 0 or def.variant_spread <= 0.0:
		return 1.0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/pitch/%d" % [def.id, variant])
	return 1.0 + rng.randf_range(-def.variant_spread, def.variant_spread)


## Extra samples a loop is rendered with for its cross-fade (0 for a one-off).
static func loop_fade_samples(def: SoundDef, mix_rate: int = MIX_RATE) -> int:
	if not def.loop:
		return 0
	return maxi(int(minf(def.length * LOOP_FADE, LOOP_FADE_MAX) * mix_rate), 1)


static func _add_layer(out: PackedFloat32Array, l: Dictionary, pitch: float, rate: int, rng: RandomNumberGenerator, steady: bool = false) -> void:
	var wave := StringName(str(l["wave"]))
	var freq := float(l["freq"]) * pitch
	var freq_end := float(l["freq_end"]) * pitch if float(l["freq_end"]) > 0.0 else freq
	var cutoff := float(l["cutoff"])
	var cutoff_end := float(l["cutoff_end"]) if float(l["cutoff_end"]) > 0.0 else cutoff
	var attack := maxf(float(l["attack"]), 0.0005)
	var decay := float(l["decay"])
	var volume := float(l["volume"])
	var wobble_rate := float(l["wobble_rate"])
	var wobble_depth := float(l["wobble_depth"])
	var tremolo_rate := float(l["tremolo_rate"])
	var tremolo_depth := float(l["tremolo_depth"])
	var sweep_time := attack + decay
	var start := int(float(l["delay"]) * rate)
	var phase := 0.0
	var inv_rate := 1.0 / rate
	# Worked out once, not per sample (the output is the same).
	var kind := WAVES.get(wave, -1) as int
	var freq_ratio := freq_end / freq if freq > 0.0 else 1.0
	var sweeps := freq > 0.0 and freq_ratio != 1.0
	var cutoff_ratio := cutoff_end / cutoff if cutoff > 0.0 else 1.0
	var cutoff_sweeps := cutoff_ratio != 1.0
	var lp_k := 1.0 - exp(-TAU * cutoff * inv_rate)
	var poles := clampi(int(l["poles"]), 1, 4)
	var lps := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var highpass := float(l["highpass"])
	var hp_k := 1.0 - exp(-TAU * highpass * inv_rate)
	var hp_lp := 0.0
	# A Chamberlin state-variable band-pass (stable well under rate / 6).
	var band := float(l["band"])
	var band_damp := 1.0 / maxf(float(l["band_q"]), 0.5)
	var band_f := 2.0 * sin(PI * band * inv_rate)
	var sv_low := 0.0
	var sv_band := 0.0
	var band_sways := band > 0.0 and (kind == NOISE or kind == DROPS) and wobble_depth > 0.0
	# Drops: a chance a sample to start one; each fades by drop_k a sample.
	var drop_chance := float(l["density"]) * inv_rate
	var drop_k := exp(-inv_rate / maxf(float(l["drop_decay"]), 0.0001))
	var drop_env := 0.0
	for i in range(start, out.size()):
		var t := (i - start) * inv_rate
		var env := 1.0
		var u := 0.0
		if not steady:
			env = t / attack if t < attack else exp(-DECAY_LN * (t - attack) / decay)
			if t >= attack and env < SILENT:
				break
			u = minf(t / sweep_time, 1.0)
		if tremolo_depth > 0.0:
			env *= 1.0 - tremolo_depth * (0.5 - 0.5 * cos(TAU * tremolo_rate * t))
		var s := 0.0
		if kind == NOISE:
			s = rng.randf() * 2.0 - 1.0
		elif kind == DROPS:
			if rng.randf() < drop_chance:
				# Most drops are small, a few are big.
				var size := rng.randf()
				drop_env = maxf(drop_env, size * size)
			s = (rng.randf() * 2.0 - 1.0) * drop_env
			drop_env *= drop_k
		else:
			var f := freq
			if freq <= 0.0:
				f = 0.0
			elif sweeps:
				f = freq * pow(freq_ratio, u)
			if wobble_depth > 0.0:
				f *= 1.0 + wobble_depth * sin(TAU * wobble_rate * t)
			phase += f * inv_rate
			phase -= floorf(phase)
			match kind:
				SINE:
					s = sin(TAU * phase)
				TRIANGLE:
					s = 4.0 * absf(phase - 0.5) - 1.0
				SAW:
					s = 2.0 * phase - 1.0
				SQUARE:
					s = 1.0 if phase < 0.5 else -1.0
		if band > 0.0:
			var bf := band_f
			if band_sways:
				bf = 2.0 * sin(PI * band * (1.0 + wobble_depth * sin(TAU * wobble_rate * t)) * inv_rate)
			var high := s - sv_low - band_damp * sv_band
			sv_band += bf * high
			sv_low += bf * sv_band
			s = sv_band * band_damp
		if cutoff > 0.0:
			var k := lp_k
			if cutoff_sweeps:
				k = 1.0 - exp(-TAU * (cutoff * pow(cutoff_ratio, u)) * inv_rate)
			for pole in poles:
				lps[pole] += k * (s - lps[pole])
				s = lps[pole]
		if highpass > 0.0:
			hp_lp += hp_k * (s - hp_lp)
			s -= hp_lp
		out[i] += s * env * volume


static func to_stream(samples: PackedFloat32Array, mix_rate: int = MIX_RATE, loop: bool = false) -> AudioStreamWAV:
	return stream_of(to_bytes(samples), mix_rate, loop)


## Samples as 16-bit PCM bytes (plain data: fine on a worker thread).
static func to_bytes(samples: PackedFloat32Array) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	return bytes


## A stream over 16-bit PCM `bytes` (from to_bytes).
static func stream_of(bytes: PackedByteArray, mix_rate: int = MIX_RATE, loop: bool = false) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = bytes.size() / 2
	return stream
