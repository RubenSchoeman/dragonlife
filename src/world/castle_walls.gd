class_name CastleWalls
extends RefCounted
## How much damage each segment of one castle (or one farm: its buildings,
## fences and well, Phase 27) has taken (server). A segment
## breaks when its damage reaches its full health and stays broken. Plain
## class. See docs/design/castles.md, "Phase 20 addendum".

## The castle's site id.
var id := &""
## Segment index -> damage taken (only hit segments).
var damage := {}
## Goes up with every change (castle state sync to clients).
var version := 0


func _init(p_id: StringName = &"") -> void:
	id = p_id


## Health left of `seg` (0 when broken).
func health_of(seg: CastleSegment) -> float:
	return maxf(seg.health - float(damage.get(seg.index, 0.0)), 0.0)


func is_broken(seg: CastleSegment) -> bool:
	return seg.health > 0.0 and float(damage.get(seg.index, 0.0)) >= seg.health


## `seg` takes `amount` damage. Returns true when this hit broke it.
func hit(seg: CastleSegment, amount: float) -> bool:
	if amount <= 0.0 or is_broken(seg):
		return false
	damage[seg.index] = minf(float(damage.get(seg.index, 0.0)) + amount, seg.health)
	version += 1
	return is_broken(seg)


## Segment index -> true for every broken segment of `layout`.
func broken(layout: CastleLayout) -> Dictionary:
	return broken_in(layout.segments)


## Segment index -> true for every broken one of `segments` (a castle's or,
## for a farm's buildings, FarmLayout.segments).
func broken_in(segments: Array[CastleSegment]) -> Dictionary:
	var out := {}
	for seg in segments:
		if is_broken(seg):
			out[seg.index] = true
	return out


## castles.json and the castle sync record: {"index": damage}.
func to_save() -> Dictionary:
	var out := {}
	for index: int in damage:
		out[str(index)] = float(damage[index])
	return out


## Segment index -> damage from a castles.json or sync record (bad entries
## are skipped).
static func damage_from(data: Variant) -> Dictionary:
	var out := {}
	if not data is Dictionary:
		return out
	for key: Variant in data:
		var k := str(key)
		var v: Variant = data[key]
		if k.is_valid_int() and int(k) >= 0 and (v is float or v is int) and float(v) > 0.0:
			out[int(k)] = float(v)
	return out
