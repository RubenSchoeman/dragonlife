class_name SoundBank
extends RefCounted
## Every sound's baked takes (AudioStreamWAV), made from its SoundDef on
## first use and kept for the run. Static: one bank per process. A dedicated
## server never uses it (it plays nothing). See docs/design/polish.md.

static var _streams := {}
## Sound id -> {"samples": ...} filled by a worker thread.
static var _pending := {}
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
		takes.append(SoundSynth.to_stream(SoundSynth.render(def, v), SoundSynth.MIX_RATE, def.loop))
	bake_msec += Time.get_ticks_msec() - t0
	_streams[id] = takes
	return takes


## Bakes every sound now (game start, on a machine with a screen), so the
## first wing beat does not wait for it.
## Ids in `skip` are left out (the ambience's: it bakes them on worker
## threads, `bake_in_background`). The sounds bake side by side on worker
## threads while this waits for them (performance pass: ~1 s alone).
static func warm(skip: Array = []) -> void:
	var t0 := Time.get_ticks_msec()
	# One job per take, so a sound with many takes is not one long job.
	var jobs := []
	for def: SoundDef in ContentRegistry.all("sounds"):
		if not skip.has(def.id) and not _streams.has(def.id) and not _pending.has(def.id):
			for v in def.variants:
				jobs.append([def, v])
	var bytes := []
	bytes.resize(jobs.size())
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void:
		bytes[i] = SoundSynth.to_bytes(SoundSynth.render(jobs[i][0], jobs[i][1])), jobs.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in jobs.size():
		var def: SoundDef = jobs[i][0]
		if not _streams.has(def.id):
			_streams[def.id] = []
		(_streams[def.id] as Array).append(SoundSynth.stream_of(bytes[i], SoundSynth.MIX_RATE, def.loop))
	bake_msec += Time.get_ticks_msec() - t0


## Starts baking sound `id` on a worker thread; returns the task id, or -1
## when it is unknown or already baked. Finish it with `finish_background`
## once `WorkerThreadPool.is_task_completed(task)`.
static func bake_in_background(id: StringName) -> int:
	var def := SoundDef.load_by_id(id)
	if def == null or _streams.has(id) or _pending.has(id):
		return -1
	var holder := {}
	_pending[id] = holder
	return WorkerThreadPool.add_task(func() -> void:
		var takes := []
		for v in def.variants:
			takes.append(SoundSynth.to_bytes(SoundSynth.render(def, v)))
		holder["bytes"] = takes)


## Collects a finished background bake (main thread) and keeps its streams.
static func finish_background(id: StringName, task: int) -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
	var holder: Dictionary = _pending.get(id, {})
	_pending.erase(id)
	if _streams.has(id) or not holder.has("bytes"):
		return
	var def := SoundDef.load_by_id(id)
	var takes := []
	for bytes: PackedByteArray in holder["bytes"]:
		takes.append(SoundSynth.stream_of(bytes, SoundSynth.MIX_RATE, def.loop))
	_streams[id] = takes


static func is_baked(id: StringName) -> bool:
	return _streams.has(id)


static func clear() -> void:
	_streams.clear()
	_pending.clear()
	bake_msec = 0
