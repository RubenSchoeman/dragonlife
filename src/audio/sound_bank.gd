class_name SoundBank
extends RefCounted
## Every sound's baked takes (AudioStreamWAV), made from its SoundDef on
## first use and kept for the run. Static: one bank per process. A dedicated
## server never uses it (it plays nothing). See docs/design/polish.md.

static var _streams := {}
## Milliseconds spent baking so far (shown by the `sound` command).
static var bake_msec := 0


## Take `variant` (wrapped to the sound's count) of sound `id`, or null for
## an unknown id.
static func stream(id: StringName, variant: int = 0) -> AudioStreamWAV:
	var takes := takes_of(id)
	if takes.is_empty():
		return null
	return takes[posmod(variant, takes.size())]


## All baked takes of sound `id` (baked now if not yet).
static func takes_of(id: StringName) -> Array:
	if _streams.has(id):
		return _streams[id]
	var def := SoundDef.load_by_id(id)
	if def == null:
		return []
	var t0 := Time.get_ticks_msec()
	var takes := []
	for v in def.variants:
		takes.append(SoundSynth.to_stream(SoundSynth.render(def, v)))
	bake_msec += Time.get_ticks_msec() - t0
	_streams[id] = takes
	return takes


## Bakes every sound now (game start, on a machine with a screen), so the
## first wing beat does not wait for it.
static func warm() -> void:
	for def: SoundDef in ContentRegistry.all("sounds"):
		takes_of(def.id)


static func is_baked(id: StringName) -> bool:
	return _streams.has(id)


static func clear() -> void:
	_streams.clear()
	bake_msec = 0
