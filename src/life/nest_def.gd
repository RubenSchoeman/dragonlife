class_name NestDef
extends Resource
## What a species wants of the place it builds its nest in
## (`content/nests/<species id>.tres`; the id is the species' id). Every
## field is a wanted range; the defaults ask for nothing. Scored by
## NestRules on a NestSurvey. See docs/design/nesting.md.

@export var id: StringName
## Biomes the nest may be in; empty = the species' `home_biomes`.
@export var biomes: Array[StringName] = []

@export_group("Climate")
## Effective temperature of the place (about -1 cold .. 1 hot).
@export var temperature_min := -100.0
@export var temperature_max := 100.0

@export_group("Shelter")
## Share (0..1) of the directions from the nest, level and upward, that end
## in rock or soil within NestSurvey.REACH: 0 = open land, 1 = a closed cave.
@export_range(0.0, 1.0) var enclosure_min := 0.0
@export_range(0.0, 1.0) var enclosure_max := 1.0
## Metres of the nest floor below the land surface above it.
@export var depth_min := 0.0
@export var depth_max := 100000.0

@export_group("Ground")
## The floor round the nest may rise and fall at most this much (m;
## NestSurvey.flatness). A tail sweep levels it. 100 or more asks nothing.
@export var flatness_max := 1.5

@export_group("Water")
## Drinkable water must be within this distance (m); at most NestSurvey.WATER_LIMIT.
@export var water_max := 300.0

@export_group("Materials")
## Item id -> how many the nest wants brought to it (Phase 10 task 2).
@export var materials: Dictionary = {}


## The nest wishes of a species, or null (it cannot build).
static func of(species_id: StringName) -> NestDef:
	return ContentRegistry.get_def("nests", species_id) as NestDef
