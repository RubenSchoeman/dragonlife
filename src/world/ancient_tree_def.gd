class_name AncientTreeDef
extends Resource
## One kind of ancient tree, as data (`content/ancient_trees/*.tres`): a huge,
## rare, leafless tree grown by `TreeGrower` and built into the terrain voxels
## (`AncientTreeShape`). A biome names its kind in `BiomeDef.ancient_tree`.
## All lengths are metres from the tree's foot, angles in degrees.
## See docs/design/ancient_trees.md and docs/ADDING_CONTENT.md.

@export var id: StringName
@export var display_name := ""
## Seeds the small random turns of the branches (each kind keeps its look).
@export var seed := 1

@export_group("Trunk")
## Height of the great fork's crotch: the crown floor a dragon nests on comes
## out a few metres over it (the smooth joins swell it; measured by
## AncientTreeShape.crown_floor). Must stay above every arrow's reach
## (test_ancient_tree_reach).
@export var crown_height := 140.0
## Trunk radius at the foot and at the fork.
@export var trunk_radius := 15.0
@export var fork_radius := 10.0
## A bottle-shaped trunk swells by this share of its radius halfway up
## (baobab); 0 for a plain taper.
@export var trunk_bulge := 0.0
## Buttress roots: how many, how far out past the trunk, how thick, and how
## high up the trunk they leave it.
@export var root_count := 7
@export var root_reach := 34.0
@export var root_radius := 7.0
@export var root_height := 22.0

@export_group("Crown floor")
## The crotch where the limbs part: a flat swelling, its top the crown floor.
@export var floor_radius := 18.0
@export var floor_thickness := 4.0

@export_group("Limbs")
## Main limbs round the fork: how many, how steeply they leave it, how long
## the first stretch is.
@export var limbs := 5
@export var limb_rise := 18.0
@export var limb_length := 44.0
## Each fork's children are this share as long and split this wide.
@export var length_ratio := 0.72
@export var fork_angle := 35.0
## Forks per limb before its tips; thinner than `min_radius` stops earlier.
@export var depth := 4
@export var min_radius := 2.5
## Per 7 m step, a limb turns this much up and this much out from the trunk.
@export var bend := 0.025
@export var spread := 0.05
## Side limbs lower on the trunk, between the main ones: their heights as a
## share of the crown height, how steeply they leave and their length as a
## share of `limb_length`.
@export var side_tiers := PackedFloat32Array([0.55, 0.78])
@export var side_rise := 7.0
@export var side_length := 0.65

@export_group("Leader")
## A fir: the trunk goes on over the crown floor to this height (0: no
## leader), with whorls of level branches every `whorl_gap`, shorter to the
## top.
@export var leader_height := 0.0
@export var whorl_gap := 14.0

@export_group("Hanging roots")
## Pillar roots dropping from the main limbs to the ground (banyan): how many
## limbs get one, and its radius.
@export var pillars := 0
@export var pillar_radius := 2.5

@export_group("Look")
@export var bark_color := Color(0.33, 0.25, 0.18)
## Moss on the wood's upper side.
@export var leaf_color := Color(0.2, 0.4, 0.15)

@export_group("Climbing")
## How fast a human climbs the trunk (m/s).
@export var climb_speed := 0.7
