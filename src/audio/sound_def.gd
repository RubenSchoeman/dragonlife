class_name SoundDef
extends Resource
## A sound as a recipe (`content/sounds/<id>.tres`): a few layers of waves
## and filtered noise that SoundSynth turns into samples. No audio files
## (rule 8). See docs/design/polish.md "Sound is made in code".

const WAVES: Array[StringName] = [&"sine", &"triangle", &"saw", &"square", &"noise", &"drops"]
const BUSES: Array[StringName] = [&"Effects", &"Music"]
## A layer's keys and their defaults (a missing key takes its default).
## freq / freq_end: Hz (noise ignores them). cutoff / cutoff_end: one-pole
## low-pass, Hz (0 = open). attack: seconds to full; decay: seconds from full
## to -40 dB. delay: seconds before the layer starts. volume: 0..1.
## wobble_rate (Hz) / wobble_depth (ratio of freq): vibrato.
## tremolo_rate (Hz) / tremolo_depth (0..1): the loudness swells and dips
## (gusts, surf, an insect's buzz). In a loop the layer has no envelope or
## sweeps: it sounds steadily, with only its tremolo (keep rate x length a
## whole number for a seamless loop).
## poles (1..4): the low-pass runs this many times (steeper: a deep rumble
## with no hiss). highpass: one-pole high-pass, Hz (0 = none). band: centre
## of a resonant band-pass, Hz (0 = none; wind's howl and whistle), band_q:
## its sharpness (0.5..30). drops: noise in short ticks at random times,
## `density` a second, each fading over `drop_decay` s with a random size
## (rain's patter; filter them like noise). On noise or drops wobble_rate / wobble_depth sway the
## band's centre instead of a pitch.
const LAYER_DEFAULTS := {
	"wave": "sine", "freq": 220.0, "freq_end": -1.0, "cutoff": 0.0, "cutoff_end": -1.0,
	"attack": 0.005, "decay": 0.2, "delay": 0.0, "volume": 1.0,
	"wobble_rate": 0.0, "wobble_depth": 0.0, "tremolo_rate": 0.0, "tremolo_depth": 0.0,
	"poles": 1, "highpass": 0.0, "band": 0.0, "band_q": 4.0,
	"density": 20.0, "drop_decay": 0.004,
}
## Shortest loop (s): shorter ones repeat audibly.
const LOOP_MIN := 1.0

@export var id: StringName
## Layers, each a Dictionary with keys from LAYER_DEFAULTS.
@export var layers: Array = []
## Seconds of samples made (the tail past every layer's decay is silence).
@export var length := 0.3
## Loudness at the source.
@export var volume_db := 0.0
## Different takes baked (own noise, pitch shifted a little).
@export var variants := 3
## Each take's pitch differs from the first by up to this ratio.
@export var variant_spread := 0.06
## Random pitch change at each play (ratio).
@export var pitch_jitter := 0.04
## Pitch follows the dragon's size: 1 / sqrt(size) (bigger is lower).
@export var size_pitch := true
## Metres at which it can no longer be heard (3D sounds).
@export var max_distance := 60.0
## Bus it plays on (one of BUSES).
@export var bus := &"Effects"
## A steady sound that repeats seamlessly (wind, surf, a cave's hum),
## played by the ambience until its level falls to nothing.
@export var loop := false


## Layer `i` with every key present.
func layer(i: int) -> Dictionary:
	var out := LAYER_DEFAULTS.duplicate()
	out.merge(layers[i], true)
	return out


## What is wrong with this recipe (empty when fine).
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	if layers.is_empty():
		out.append("sound %s: no layers" % id)
	if length <= 0.0 or length > 10.0:
		out.append("sound %s: length must be over 0 and at most 10 s" % id)
	if loop and length < LOOP_MIN:
		out.append("sound %s: a loop must be at least %.0f s long" % [id, LOOP_MIN])
	if variants < 1:
		out.append("sound %s: variants must be at least 1" % id)
	if not BUSES.has(bus):
		out.append("sound %s: unknown bus '%s'" % [id, bus])
	for i in layers.size():
		if not layers[i] is Dictionary:
			out.append("sound %s: layer %d is not a dictionary" % [id, i])
			continue
		for key: Variant in layers[i]:
			if not LAYER_DEFAULTS.has(key):
				out.append("sound %s: layer %d has unknown key '%s'" % [id, i, key])
		var l := layer(i)
		if not WAVES.has(StringName(str(l["wave"]))):
			out.append("sound %s: layer %d has unknown wave '%s'" % [id, i, l["wave"]])
		if float(l["tremolo_depth"]) < 0.0 or float(l["tremolo_depth"]) > 1.0:
			out.append("sound %s: layer %d tremolo_depth must be 0..1" % [id, i])
		if StringName(str(l["wave"])) == &"drops" and (float(l["density"]) <= 0.0 or float(l["density"]) > 2000.0 or float(l["drop_decay"]) <= 0.0):
			out.append("sound %s: layer %d drops need density 0..2000 a second and drop_decay over 0" % [id, i])
		if int(l["poles"]) < 1 or int(l["poles"]) > 4:
			out.append("sound %s: layer %d poles must be 1..4" % [id, i])
		if float(l["band"]) > 0.0 and (float(l["band"]) > SoundSynth.MIX_RATE / 6.0 or float(l["band_q"]) < 0.5 or float(l["band_q"]) > 30.0):
			out.append("sound %s: layer %d band must be under %d Hz with band_q 0.5..30" % [id, i, SoundSynth.MIX_RATE / 6])
		if float(l["decay"]) <= 0.0:
			out.append("sound %s: layer %d decay must be over 0" % [id, i])
	return out


static func exists(wanted: StringName) -> bool:
	return ContentRegistry.has("sounds", wanted)


## The sound with this id, or null.
static func load_by_id(wanted: StringName) -> SoundDef:
	return ContentRegistry.get_def("sounds", wanted) as SoundDef
