class_name RoadFollow
extends RefCounted
## A human walking a road (RoadEdge): it keeps to the road's drawn line,
## aiming a few metres ahead of where it is along it, and goes faster on it
## (HumanDef.road_speed). Plain rules on a polyline and the Creature's road
## fields; HumanBrain calls `think`. Server only: nothing here is sent or
## saved. See docs/design/farms.md, decision 4 and "As built — Phase 24".

## It aims this far (m) along the line past the nearest point to it.
const LOOK_AHEAD := 4.0
## Farther than this (m) off the line it first walks straight onto it.
const JOIN := 6.0
## Within this distance (m) of the last point it has arrived.
const ARRIVED := 2.0
## It counts as on the road within its half width plus this (m).
const MARGIN := 0.5
## Segments searched ahead of the last one it was on (it never goes back
## more than one: the line may pass near itself on a hairpin).
const SEARCH := 8


## The drawn line of `edge` from the end at `from_site` to the other end
## (empty when it has no way or `from_site` is not one of its ends).
static func line_from(edge: RoadEdge, from_site: StringName) -> PackedVector3Array:
	if edge == null or not edge.has_end(from_site):
		return PackedVector3Array()
	var line := edge.drawn_line()
	if from_site == edge.b:
		line.reverse()
	return line


## Sets `c` off along `edge` from its end at `from_site`; `run` at a run
## (else a walk). False (and nothing set) when the road has no way.
static func start(c: Creature, edge: RoadEdge, from_site: StringName, run: bool = false) -> bool:
	var line := line_from(edge, from_site)
	if line.size() < 2:
		return false
	c.road = line
	c.road_id = edge.id
	c.road_at = 0
	c.road_run = run
	c.road_half = edge.width() * 0.5
	return true


## Sets `c` off along a drawn `line` (already in its direction of travel;
## `half`: the road's half width). False when the line is too short.
static func start_line(c: Creature, line: PackedVector3Array, half: float, run: bool = false, id: StringName = &"") -> bool:
	if line.size() < 2:
		return false
	c.road = line
	c.road_id = id
	c.road_at = 0
	c.road_run = run
	c.road_half = half
	return true


## Takes `c` off its road (arrived, or sent elsewhere).
static func stop(c: Creature) -> void:
	c.road = PackedVector3Array()
	c.road_id = &""
	c.road_at = 0


static func is_on_trip(c: Creature) -> bool:
	return c.road.size() >= 2


## The point on `line` nearest `pos` (flat), searching segments `from`..`to`:
## Vector3(segment index, share along it 0..1, flat distance).
static func nearest(line: PackedVector3Array, pos: Vector3, from: int = 0, to: int = -1) -> Vector3:
	var last := line.size() - 2
	if to < 0 or to > last:
		to = last
	from = clampi(from, 0, maxi(last, 0))
	var q := Vector2(pos.x, pos.z)
	var best := Vector3(from, 0.0, INF)
	for i in range(from, to + 1):
		var a := Vector2(line[i].x, line[i].z)
		var ab := Vector2(line[i + 1].x, line[i + 1].z) - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := q.distance_to(a + ab * t)
		if d < best.z:
			best = Vector3(i, t, d)
	return best


## The point `ahead` m along `line` from segment `i`, share `t` (the last
## point when past the end).
static func point_along(line: PackedVector3Array, i: int, t: float, ahead: float) -> Vector3:
	var left := ahead
	var p := line[i].lerp(line[i + 1], t)
	while i < line.size() - 1:
		var seg := Vector2(line[i + 1].x - p.x, line[i + 1].z - p.z).length()
		if seg >= left:
			return p.lerp(line[i + 1], left / maxf(seg, 0.0001))
		left -= seg
		i += 1
		p = line[i]
	return line[line.size() - 1]


## Flat length of `line` from segment `i`, share `t`, to its end (m).
static func left_along(line: PackedVector3Array, i: int, t: float) -> float:
	var p := line[i].lerp(line[i + 1], t)
	var total := Vector2(line[i + 1].x - p.x, line[i + 1].z - p.z).length()
	for k in range(i + 1, line.size() - 1):
		total += Vector2(line[k + 1].x - line[k].x, line[k + 1].z - line[k].z).length()
	return total


## Where `c` should walk next on its road: {target (world), on (on the
## road), done (arrived), at (its segment now), off (m from the line)}.
static func steer(c: Creature) -> Dictionary:
	var line := c.road
	var n := nearest(line, c.position, c.road_at - 1, c.road_at + SEARCH)
	var at := int(n.x)
	var end := line[line.size() - 1]
	var done := Vector2(end.x - c.position.x, end.z - c.position.z).length() < ARRIVED \
			or (at == line.size() - 2 and n.y >= 1.0 and n.z < JOIN)
	var target := line[at].lerp(line[at + 1], n.y) if n.z > JOIN else point_along(line, at, n.y, LOOK_AHEAD)
	return {"target": target, "on": n.z <= c.road_half + MARGIN, "done": done, "at": at, "off": n.z}


## Its speed (m/s) for its pace, × the def's road_speed while on the road.
## A rider walks its horse on the road, or canters it (as a raid marches).
static func speed(c: Creature, on_road: bool) -> float:
	var h := c.def as HumanDef
	var ratio := h.road_speed if h != null and on_road else 1.0
	if c.tired > 0.0 or not c.road_run:
		return c.def.walk_speed * ratio
	if c.mount_id != 0:
		return c.def.run_speed * 0.5
	return c.def.run_speed * ratio


## A marching human (a raid or sally party, a farmer running for the
## castle) on its road: heads on along it at `pace` (m/s, × road_speed
## while on it). At the end it is taken off the road and false is returned
## (it goes on by itself); true while it marches.
static func march(c: Creature, castle: CastleSite, pace: float) -> bool:
	if not is_on_trip(c):
		return false
	var s := steer(c)
	c.road_at = s.at
	if s.done:
		stop(c)
		return false
	var h := c.def as HumanDef
	c.want_dir = HumanBrain.route(c, castle, s.target)
	c.want_speed = pace * (h.road_speed if h != null and s.on else 1.0)
	return true


## One think for a human on a road: walk on along it (out of its castle's
## gate first), and at the end stop and make that its home.
static func think(c: Creature, castle: CastleSite) -> void:
	var s := steer(c)
	c.road_at = s.at
	if s.done:
		c.home = c.road[c.road.size() - 1]
		stop(c)
		c.goal = Vector3.INF
		c.state = Creature.State.IDLE
		c.want_speed = 0.0
		c.timer = c.rng.randf_range(HumanBrain.PAUSE_MIN, HumanBrain.PAUSE_MAX)
		return
	c.state = Creature.State.PATROL
	c.want_dir = HumanBrain.route(c, castle, s.target)
	c.want_speed = speed(c, s.on)
