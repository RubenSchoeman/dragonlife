class_name HomeMarker
extends RefCounted
## The way home on the HUD: where the player's home is, how visible its
## marker is at a distance, and where on screen it goes (on the home, or on
## the screen's edge in its direction). Plain rules; the Hud draws it.
## See docs/design/hunting.md, "Home marker".

## Hidden nearer than this to home (m)...
const HIDE_NEAR := 30.0
## ...and fully shown from this far (m).
const FULL_FROM := 60.0
## Most opacity of the marker (it is meant to be quiet).
const ALPHA := 0.5
## Opacity of the marker while a raid is coming (shown even near home).
const RAID_ALPHA := 0.9
## Kept this far inside the screen's edge (px) when off screen.
const EDGE_INSET := 40.0
## Drawn this far above the nest's floor (m).
const LIFT := 1.5


## Where home is for `d` (a point on the ground), or Vector3.INF for none:
## its built nest (own or shared), else its species' nest while it is too
## young to nest. Client data only (the nests list and the seed).
static func home_of(d: Dragon, nesting: NestService, world: World) -> Vector3:
	if d == null:
		return Vector3.INF
	if nesting != null:
		var n := nesting.nest_of(d.player_name)
		if n != null:
			return n.position
	if d.stage != null and not d.stage.can_nest and world != null and world.nests != null:
		return world.nests.ground_of(d.species)
	return Vector3.INF


## Whether a raid is coming to `d`'s built nest (the war horn sounded):
## the marker shows a raid sign. Client data (the nests list).
static func raid_coming(d: Dragon, nesting: NestService) -> bool:
	if d == null or nesting == null:
		return false
	var n := nesting.nest_of(d.player_name)
	return n != null and n.raid_warned


## Opacity of the marker `distance` m from home (0 = hidden).
static func alpha(distance: float) -> float:
	return clampf((distance - HIDE_NEAR) / (FULL_FROM - HIDE_NEAR), 0.0, 1.0) * ALPHA


## Where to draw the marker: [position, on_edge, direction]. `at` is the
## home's place on screen (from Camera3D.unproject_position), `behind` true
## when it is behind the camera (then `at` is mirrored), `size` the screen.
## On screen: the home itself. Else the edge in its direction, with the
## direction (unit vector from the screen's middle) for an arrow.
static func place(at: Vector2, behind: bool, size: Vector2) -> Array:
	var inset := minf(EDGE_INSET, minf(size.x, size.y) * 0.25)
	var inner := Rect2(Vector2(inset, inset), size - Vector2(inset, inset) * 2.0)
	if not behind and inner.has_point(at):
		return [at, false, Vector2.ZERO]
	var middle := size * 0.5
	var dir := at - middle
	if behind:
		# unproject_position mirrors a point behind the camera.
		dir = -dir
		if dir.length_squared() < 1.0:
			dir = Vector2(0.0, 1.0)
		# Behind and roughly level: show it at the bottom, not the middle.
		if absf(dir.y) < absf(dir.x) * 0.25:
			dir.y = absf(dir.x) * 0.25
	if dir.length_squared() < 0.0001:
		dir = Vector2(0.0, -1.0)
	dir = dir.normalized()
	var half := inner.size * 0.5
	var scale := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
	return [middle + dir * scale, true, dir]


## "340 m" / "1.2 km".
static func distance_text(metres: float) -> String:
	if metres >= 1000.0:
		return "%.1f km" % (metres / 1000.0)
	return "%d m" % roundi(metres)
