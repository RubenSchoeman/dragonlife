class_name FarmPen
extends RefCounted
## One fenced pen in a farm's yard, for one kind of animal (Phase 25 fills
## it). In the farm's own frame (see FarmLayout). Made by FarmLayout.

## Animal kind (a fauna id) and how many it holds.
var kind := &""
var heads := 0
## Its ground (x, z in the farm's frame), the fence standing on its edge.
var rect := Rect2()
## Middle of its gate at ground level, on the side facing the yard's middle.
var gate := Vector3.ZERO
## Open spots inside where its animals stand.
var spots: Array[Vector3] = []
## Indexes of its fence and gate segments in FarmLayout.segments.
var segments: Array[int] = []


## Whether a local point (x, z) is inside the pen, shrunk by `margin` (m).
func has(p: Vector3, margin: float = 0.0) -> bool:
	return rect.grow(-margin).has_point(Vector2(p.x, p.z))
