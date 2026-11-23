class_name AncientTreeDef
extends Resource
## One kind of ancient tree, as data (`content/ancient_trees/*.tres`): a huge,
## rare tree built into the terrain voxels (`AncientTreeShape`). A biome names
## its kind in `BiomeDef.ancient_tree`. All lengths are metres from the
## tree's foot. See docs/design/ancient_trees.md and docs/ADDING_CONTENT.md.

@export var id: StringName
@export var display_name := ""

@export_group("Trunk")
## Height of the crown's floor (the platform a dragon nests on) over the foot.
## Must stay above every arrow's reach (test_ancient_tree_reach).
@export var crown_height := 140.0
## Trunk radius at the foot and just under the crown.
@export var trunk_radius := 10.0
@export var crown_trunk_radius := 6.5
## Roots flaring from the foot: how many, how far out and how thick.
@export var root_count := 4
@export var root_reach := 16.0
@export var root_radius := 4.0
## Roots climb the trunk this high before they meet it.
@export var root_height := 22.0

@export_group("Crown")
## Flat-topped crotch the branches leave from: radius and thickness.
@export var platform_radius := 20.0
@export var platform_thickness := 3.0
## Side branches per tier, how far out they reach, how much they climb on the
## way and how thick they are where they leave the trunk (tips are half).
@export var branch_count := 5
@export var branch_length := 48.0
@export var branch_rise := 18.0
@export var branch_radius := 5.0
## The top tier leaves the trunk this far under the crown floor.
@export var branch_drop := 22.0
## Tiers of branches down the trunk (firs): each lower tier starts
## `tier_gap` lower and reaches `tier_growth` times as far.
@export var tiers := 1
@export var tier_gap := 20.0
@export var tier_growth := 1.0
## Leaf mass at each branch tip: half-sizes (x, y, z); zero for none.
@export var leaf_size := Vector3(16.0, 9.0, 16.0)
## Leaf mass over the crown's middle: half-sizes, and how far its middle is
## over the crown floor (leave room to land under it).
@export var top_leaf_size := Vector3(22.0, 10.0, 22.0)
@export var top_leaf_lift := 45.0

@export_group("Hanging roots")
## Pillar roots dropping from branches to the ground (banyan): how many
## branches get one, and its radius; it hangs from the branch's middle.
@export var pillars := 0
@export var pillar_radius := 2.5

@export_group("Look")
@export var bark_color := Color(0.33, 0.25, 0.18)
@export var leaf_color := Color(0.2, 0.4, 0.15)

@export_group("Climbing")
## How fast a human climbs the trunk (m/s).
@export var climb_speed := 0.7
