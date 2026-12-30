class_name CloudDef
extends Resource
## A kind of cloud as data (content/clouds/*.tres): how often it appears,
## how high, how big, its shape and colours and whether it casts a shadow.
## CloudField places them, CloudShape makes their blobs, CloudLayer draws
## them. See docs/design/clouds.md.

## Shapes CloudShape can build.
const SHAPES: Array[StringName] = [&"heap", &"tower", &"sheet", &"bank", &"puffs", &"streaks"]

@export var id: StringName
@export var display_name := ""

@export_group("Placement")
## Relative chance a sky cell holds this kind (against CloudField.CLEAR_WEIGHT
## and the other kinds), at full cover.
@export var weight := 1.0
## Below this cover (0..1, CloudField.cover_at) the kind does not appear.
@export var min_cover := 0.0
## Height of the cloud's flat base above sea level (m): min, max.
@export var base_height := Vector2(500.0, 600.0)

@export_group("Size")
## Width across the long side (m): min, max.
@export var width := Vector2(600.0, 1200.0)
## Depth across / width (the footprint is an ellipse).
@export var depth_ratio := 0.75
## Height from base to top (m): min, max.
@export var tall := Vector2(300.0, 600.0)

@export_group("Shape")
@export var shape: StringName = &"heap"
## Number of blobs: min, max.
@export var blobs := Vector2i(20, 32)
## Blob radius as a share of the width: min, max.
@export var blob_size := Vector2(0.12, 0.3)
## Vertical squash of each blob (1 = round).
@export var squash := 1.0
## Random push of each vertex as a share of its blob's radius (lumpiness).
@export var lumpiness := 0.18
## Heaps: the forms a cloud of this kind may take (CloudShape.HEAP_FORMS),
## one picked per cloud.
@export var forms: Array[StringName] = [&"dome"]
## Tops pushed downwind by this share of their height (wind shear).
@export var lean := 0.0

@export_group("Look")
@export var color_top := Color(1.0, 1.0, 1.0)
@export var color_base := Color(0.72, 0.76, 0.84)
## Share of the distance haze it gets (1 = as every cloud; lower stays dark
## against the sky from afar). A storm's clouds only.
@export var haze := 1.0

@export_group("Shadow")
## Shadow opacity of a blob's middle (0 = no shadow). Only kinds with a
## shadow are painted into the CloudShadowMap.
@export var shadow := 0.0


func casts_shadow() -> bool:
	return shadow > 0.0
