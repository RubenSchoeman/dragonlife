class_name WeatherDef
extends Resource
## A kind of weather as data (content/weather/*.tres): how often it comes on
## its own, how much cloud and of which kinds, the overcast deck, rain, and
## what it does to the light, sky and fog. WeatherState picks and blends
## them. See docs/design/clouds.md, "Weather".

@export var id: StringName
@export var display_name := ""
## Relative chance of a spell of this weather (0: only from the console).
@export var weight := 1.0

@export_group("Clouds")
## Multiplier on the cloud cover (CloudField.cover_scale).
@export var cover := 1.0
## Cloud kind id -> multiplier on its weight (kinds not named: 1).
@export var kinds := {}
## The overcast deck: 0 none, 1 a closed grey layer.
@export var overcast := 0.0

@export_group("Rain")
## 0 dry, 1 heavy rain.
@export var rain := 0.0

@export_group("Light")
## Multiplier on the sun's (and moon's) light.
@export var sun := 1.0
## How far the sky turns grey, 0..1.
@export var grey := 0.0
## Multiplier on the fog density.
@export var fog := 1.0
