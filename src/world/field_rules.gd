class_name FieldRules
extends RefCounted
## The field cycle of a plot (PlotState) as plain static rules: stubble →
## ploughed → sown → sprouting → growing → ripe, a farmer's job between
## (plough, sow, water, harvest), growth by the clock (in-game hours), ripe
## crops spoiling back to stubble, a dragon eating a plot, and the
## off-screen work-out of a farm with no player near (`advance`). Times are
## in-game hours since the world began (ProduceRules.hours_of). See
## docs/design/farms.md, "Phase 26".

const STUBBLE := 0
const PLOUGHED := 1
const SOWN := 2
const SPROUTING := 3
const GROWING := 4
const RIPE := 5
const STAGE_NAMES: Array[String] = ["stubble", "ploughed", "sown", "sprouting", "growing", "ripe"]

const NONE := &""
const PLOUGH := &"plough"
const SOW := &"sow"
const WATER := &"water"
const HARVEST := &"harvest"
const JOBS: Array[StringName] = [PLOUGH, SOW, WATER, HARVEST]
## Hours a farmer's job takes off-screen (walking there included).
const JOB_HOURS := {PLOUGH: 1.5, SOW: 1.0, WATER: 0.5, HARVEST: 1.5}
## Farmers work from DAY_START to DAY_END o'clock.
const DAY_START := 6.0
const DAY_END := 20.0
## One farmer keeps this many plots going at the jobs' own pace.
const PLOTS_A_FARMER := 4.0
## The work-out stops after this many events (a 30-day gap is far fewer).
const MAX_STEPS := 400
## A gap longer than this (hours) is worked out over its last part only.
const MAX_GAP := 720.0
## The hour a new world starts at (WorldClock's default).
const WORLD_START := 8.0


static func stage_of(name: String) -> int:
	return STAGE_NAMES.find(name)


## The job plot `s` waits for (NONE: it grows by itself, or nothing to do).
static func job_of(s: PlotState) -> StringName:
	match s.stage:
		STUBBLE: return PLOUGH
		PLOUGHED: return SOW
		RIPE: return HARVEST
	var crop := CropDef.by_id(s.crop)
	if crop != null and crop.needs_water(s.stage) and not s.watered:
		return WATER
	return NONE


## Food portions on the plot for a dragon (half while growing, all when
## ripe, less what was eaten).
static func portions(s: PlotState) -> float:
	var crop := CropDef.by_id(s.crop)
	if crop == null:
		return 0.0
	var whole := crop.portions if s.stage == RIPE else (crop.portions * 0.5 if s.stage == GROWING else 0.0)
	return maxf(whole - s.eaten, 0.0)


## A dragon eats up to `n` portions at hour `now`; returns how many. All
## eaten: the plot is stubble.
static func eat(s: PlotState, n: float, now: float) -> float:
	var have := portions(s)
	var took := clampf(n, 0.0, have)
	if took <= 0.0:
		return 0.0
	s.eaten += took
	if have - took <= 0.0001:
		_to_stubble(s, now)
	return took


## One step of growth by the clock, if its time is up at hour `now`: a
## growing stage (watered if it needs it) moves on, a ripe plot spoils.
## True when it moved.
static func grow_step(s: PlotState, now: float) -> bool:
	var crop := CropDef.by_id(s.crop)
	if crop == null:
		return false
	if s.stage >= SOWN and s.stage <= GROWING:
		if crop.needs_water(s.stage) and not s.watered:
			return false
		var end := s.at + crop.hours_of(s.stage)
		if now < end:
			return false
		s.stage += 1
		s.at = end
		s.watered = false
		return true
	if s.stage == RIPE:
		var end := s.at + crop.spoil_hours
		if now < end:
			return false
		_to_stubble(s, end)
		return true
	return false


## Grows the plot up to hour `now` (no farmers' work). True when it changed.
static func grow(s: PlotState, now: float) -> bool:
	var moved := false
	for i in MAX_STEPS:
		if not grow_step(s, now):
			break
		moved = true
	return moved


## A farmer does `job` on the plot at hour `now` (`pick` gives the crop to
## sow for a cycle: pick.call(cycle) -> StringName). Returns the harvest
## [good, units] (empty when none); nothing happens when the plot does not
## want that job.
static func work(s: PlotState, job: StringName, now: float, pick: Callable) -> Array:
	if job_of(s) != job:
		return []
	match job:
		PLOUGH:
			s.stage = PLOUGHED
			s.crop = &""
			s.at = now
		SOW:
			s.crop = pick.call(s.cycle)
			s.cycle += 1
			s.stage = SOWN
			s.at = now
			s.watered = false
			s.eaten = 0.0
		WATER:
			s.watered = true
			s.at = now
		HARVEST:
			var crop := CropDef.by_id(s.crop)
			var units := 0
			if crop != null:
				units = floori(crop.yield_amount * clampf(1.0 - s.eaten / maxf(crop.portions, 0.001), 0.0, 1.0) + 0.0001)
			var good := crop.yield_good if crop != null else &""
			_to_stubble(s, now)
			return [good, units] if units > 0 else []
	return []


## The next working hour at or after `t` (6:00–20:00).
static func work_hour(t: float) -> float:
	var h := fposmod(t, 24.0)
	if h < DAY_START:
		return t + DAY_START - h
	if h >= DAY_END:
		return t + 24.0 - h + DAY_START
	return t


## How slowly a farm's farmers get round to a job (× JOB_HOURS): 0 with no
## farmers (nothing is done), else max(1, plots / (farmers × PLOTS_A_FARMER)).
static func slowness(plots: int, farmers: int) -> float:
	if farmers <= 0:
		return 0.0
	return maxf(1.0, float(plots) / (float(farmers) * PLOTS_A_FARMER))


## The off-screen work-out up to hour `now`: growth by the clock and, with
## `slow` > 0 (see `slowness`), each job done JOB_HOURS × `slow` hours after
## it fell due, in working hours, and never before hour `not_before` (when
## the farm's live farmers went in: what they left undone is not done
## behind their backs). Event by event, so working it out in one go or in
## steps gives the same plot. Returns the harvests ([good, units] each).
static func advance(s: PlotState, now: float, pick: Callable, slow: float, not_before: float = -INF) -> Array:
	var out: Array = []
	if now - s.at > MAX_GAP:
		s.at = now - MAX_GAP
	for i in MAX_STEPS:
		var job := job_of(s) if slow > 0.0 else NONE
		if job != NONE:
			var due := maxf(s.at, not_before) + float(JOB_HOURS[job]) * slow
			var done := due if work_hour(due) == due else work_hour(due) + float(JOB_HOURS[job]) * slow
			if job == HARVEST:
				var crop := CropDef.by_id(s.crop)
				var spoil := s.at + (crop.spoil_hours if crop != null else 0.0)
				if spoil < done:
					if spoil > now or not grow_step(s, now):
						break
					continue
			if done > now:
				break
			var got := work(s, job, done, pick)
			if not got.is_empty():
				out.append(got)
			continue
		if not grow_step(s, now):
			break
	return out


## The state a plot starts a new world in: a stage drawn from `seed` and how
## far into it, so a farm's fields are mixed (stubble, green, ripe).
static func seeded(seed: int, pick: Callable) -> PlotState:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s := PlotState.new()
	s.stage = [STUBBLE, PLOUGHED, SOWN, SPROUTING, GROWING, GROWING, RIPE][rng.randi_range(0, 6)]
	if s.stage < SOWN:
		s.at = WORLD_START - rng.randf_range(0.0, 2.0)
		s.crop = pick.call(0) if s.stage == STUBBLE else &""
		s.cycle = 1 if s.stage == STUBBLE else 0
		return s
	s.crop = pick.call(0)
	s.cycle = 1
	var crop := CropDef.by_id(s.crop)
	var length := crop.hours_of(s.stage) if crop != null and s.stage < RIPE else 12.0
	s.at = WORLD_START - rng.randf_range(0.1, 0.8) * length
	s.watered = s.stage < RIPE
	return s


## A weighted crop pick from `weights` (crop id -> weight) with `roll` 0..1.
static func pick_crop(weights: Dictionary, roll: float) -> StringName:
	var total := 0.0
	for k: Variant in weights:
		total += maxf(float(weights[k]), 0.0)
	if total <= 0.0:
		return &""
	var left := roll * total
	var last := &""
	var keys := weights.keys()
	# By name: StringNames sort by where they sit in memory, not by name.
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	for k: Variant in keys:
		var w := maxf(float(weights[k]), 0.0)
		if w <= 0.0:
			continue
		last = StringName(str(k))
		left -= w
		if left < 0.0:
			return last
	return last


static func _to_stubble(s: PlotState, now: float) -> void:
	s.stage = STUBBLE
	s.at = now
	s.watered = false
	s.eaten = 0.0
