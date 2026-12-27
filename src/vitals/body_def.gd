class_name BodyDef
extends Resource
## What every player body has as data: its id and name and the numbers
## Vitals and VitalsActivity read (health, food, water, stamina, the ability
## bar, their drains and regen, eating and fall damage). DragonDef and
## HumanPlayerDef extend it. See docs/design/vitals.md and
## docs/design/human_player.md ("Part B").

@export var id: StringName
@export var display_name := ""

@export_group("Vitals")
@export var max_health := 100.0
@export var max_food := 100.0
@export var max_water := 100.0
@export var max_stamina := 100.0
@export var max_energy := 100.0
## Food and water lost per second at rest (busy dragons lose more).
@export var food_drain := 100.0 / 1800.0
@export var water_drain := 100.0 / 1200.0
## Health lost per second while food (or water) is empty.
@export var starve_damage := 1.0
@export var thirst_damage := 1.0
## Health regained per second while food and water are both above
## `regen_threshold` (share of their maximum); each point costs food.
@export var health_regen := 0.5
@export var regen_threshold := 0.5
@export var regen_food_cost := 0.2
## Stamina per second.
@export var run_stamina := 6.0
@export var swim_sprint_stamina := 6.0
@export var flap_stamina := 8.0
@export var flap_sprint_stamina := 14.0
## Climbing (a dragon): crawling, sprinting up, hanging still.
@export var climb_stamina := 7.0
@export var climb_sprint_stamina := 12.0
@export var hang_stamina := 1.5
## Stamina regained per second at rest / while gliding, after this delay (s).
@export var stamina_regen := 20.0
@export var glide_stamina_regen := 8.0
@export var stamina_regen_delay := 1.0
## Exhaustion ends when stamina is back to this share of its maximum.
@export var exhaustion_recover := 0.25
## Ability bar regained per second by itself (eating `energy_foods` is the
## real way to refill it).
@export var energy_regen := 0.2
## Food and water taken in per second while eating or drinking.
@export var eat_rate := 25.0
@export var drink_rate := 30.0
## Hitting the ground faster than this (impact m/s: Vitals.impact_speed)
## hurts, more the faster, and at `fall_lethal_speed` it kills.
@export var fall_damage_speed := 14.0
@export var fall_lethal_speed := 40.0
## Stamina per second swimming at normal speed (dragons: none).
@export var swim_stamina := 0.0


## Forward speed (m/s) a landing may carry without hurting
## (Vitals.impact_speed): only the speed above it counts, at half.
func safe_forward_speed() -> float:
	return INF
