class_name PairSide
extends RefCounted
## One side of a pairing of players (PairRules): its player and dragon as
## the rules need them. Plain data.

var name := ""
var species: DragonDef
var stage: GrowthStageDef
var dead := false
## A mate of its own: settled at its nest, or a wild one following it.
var has_mate := false
## Its nest (null = none) and its distance to the nest (m).
var nest: BuiltNest
var nest_distance := INF
