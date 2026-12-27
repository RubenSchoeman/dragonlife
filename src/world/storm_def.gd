class_name StormDef
extends Resource
## A kind of storm as data (content/storms/*.tres): how often it comes, how
## big and fast it is, its clouds, how dark and wet it is inside, its wind
## and its lightning. StormState holds one storm, StormClouds makes its
## clouds, StormWind its wind, StormService its lightning.
## See docs/design/storms.md.

@export var id: StringName
@export var display_name := ""
## Relative chance this kind is picked when a storm starts on its own.
@export var weight := 1.0
## Storms of this kind a day on average (times the world ratio `storms`).
@export var per_day := 0.5

@export_group("Size and path")
## Footprint (m) along the way it travels, and across it.
@export var length := 7000.0
@export var width := 12000.0
## Width (m) of the soft rim where it fades out.
@export var edge := 1500.0
## Speed (m per in-game second).
@export var speed := 16.0
## Distance (m) from a player its middle starts at.
@export var spawn_distance := 10000.0
## Most it turns away from heading straight at that player (rad).
@export var aim_spread := 0.6
## Seconds it takes to build up, and to die away at the end.
@export var grow_seconds := 60.0
@export var fade_seconds := 120.0

@export_group("Clouds")
## Cloud grid cell (m) in storm space.
@export var cell := 1100.0
## Cloud kinds (content/clouds) of the low shelf, the towers and the scud.
@export var shelf: StringName = &"storm_shelf"
@export var tower: StringName = &"storm_tower"
@export var scud: StringName = &"storm_scud"
## Chance of a tower in a cell at the front and at the back.
@export var tower_front := 0.75
@export var tower_back := 0.15

@export_group("Look")
## Rain (0..1), sun light multiplier, how grey the sky turns, fog multiplier
## at full strength.
@export var rain := 1.0
@export var sun := 0.12
@export var grey := 0.92
@export var fog := 2.4

@export_group("Wind")
## Push along the travel (m/s), noise gusts sideways (m/s), up and down
## bumps (m/s), at full strength.
@export var push := 11.0
@export var gust := 9.0
@export var updraft := 6.0
## Size (m) and rate (changes a second) of the gusts.
@export var gust_scale := 250.0
@export var gust_rate := 0.7

@export_group("Lightning")
@export var strikes_per_minute := 24.0
## Share of strikes aimed at something standing in the storm.
@export var target_share := 0.35
## Most metres an aimed strike lands from what it aimed at.
@export var aim_miss := 12.0
## A strike kills what stands within this (m) plus its body radius.
@export var hit_radius := 5.0
## Chance a strike lights the ground or the nearest tree.
@export var fire_chance := 0.15
