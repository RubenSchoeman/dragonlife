# Forest fog

Owner request (2026-12-30): "I want to add a fog effect to the places with lots of trees after rain at night. [...] It cant reduce the performance to drastically. It must look aesthetically the same as the rest of the game but being in the fog must reduce visibility. [...] make the wing gust ability pushes a portion of the affected fog away for a short time."

## When and where (`FogRules`, plain)

All three at once:

- **Woods:** a biome's trees per hectare (every climbable plant in `BiomeDef.flora`): none under 18, full from 36. So forest (82), redwood (41) and swamp (39) have fog; snow, coast, plains, desert and volcanic land do not. A new biome gets it from its own numbers.
- **Night:** it rises from about 18:30, is all there by 20:15, and thins the same way before dawn.
- **After rain:** the last 13 in-game hours of weather are looked through. Full for 6 hours after the rain, gone by 13. None while it still rains.

With the usual weather that is about one night in six, some 5 in-game hours of it (worked out from the weather's odds, not measured in play).

`FogState` (`World.fog`, every machine) puts it together. Weather, storm and clock are the same on every machine, so the fog is too: nothing is sent or saved. A storm's rain counts where it fell; `StormState` keeps the last storm for that (forgotten when the game is left, and not known to a player who joins after it).

## Drawing (`ForestFog`, `forest_fog.gdshader`; client only)

One quad over the screen. For each pixel the shader walks from the camera to what the depth buffer holds and adds up the fog on the way:

- The ground's height and how wooded it is come from the world map textures (32 m a texel; the woods are in the red of `world_map_tree_info`, written by `WorldMap.build_data`).
- The fog is 7–16 m deep. Its top is a slow drifting surface of flat triangles, each its own shade, like the low-poly clouds. Facets are shaded only near the top: from inside, their edges stood as walls.
- About 5 % of the light gets through 60 m of it at full thickness. Redwoods stand far out of it, and a flier over the trees sees over it.
- Steps grow the further it goes into the fog; over the fog it jumps down to it. It stops once nothing more shows through.
- Not drawn, and so free, when there is no fog, in a cave, or more than 1100 m up.
- Drawn after the water (`render_priority` −2) and before everything else see-through (−1): fire, rain and names shine through it.

Night vision lights it up but does not see through it, or G would undo it.

## The wing gust

At the downstroke every machine hands the gust to `ForestFog.gust`, beside the dust. The gap is a widening cone 3.2 times the gust's own reach (29 m for an adult, 11 m radius at the end; upgrades to the reach make it longer). It starts a little behind the dragon so the camera is in the clear as well, blows open in 0.6 s, holds 2.5 s and drifts shut over 6 s. Some of the fog piles up round its far end. Up to 8 gaps at once.

## Hiding in it

Owner (2026-12-30): "What will be the cost of making the player able to hide from wild dragons and animals in the fog and if low yes". It is low, so it is in.

- A body in the thickest fog is noticed only from 20 m (20 m ÷ thickness; fog under 0.2 hides nothing). As the steam cloud, which hides to 4 m.
- What already flees from it, chases or fights it keeps it in sight 1.5 times as far (30 m), then loses it: running into the fog shakes off a chase.
- Hidden means standing in the fog: in the woods, feet under 9 m over the ground (`FogRules.HIDE_HEIGHT`). Not flying over it, not in a cave, not in the gap of a gust, so gusting gives you away until the gap closes.
- It works for everything the animals' senses run on, as steam does: animals, wild dragons, castle and farm humans; and it hides human players from animals, and wild dragons from animals too.
- It does not hide you from raiders after your nest, from a wild dragon answering your mating call, or from a mother guarding her nest.
- The server decides (`FogState.seen_from`): the `seen` metres in the records `FaunaSim` reads, and a check in `WildDragonService._look_for_foe`.

Server cost: 9 µs a look, 4 looks a second for each dragon or player, only when there is fog: under 0.04 ms a second each.

## Cost

Graphics card time a frame, GTX 1080 Ti, 1920 × 1080, redwood forest at night (scenario `forest_fog_look`). The cost goes with the number of pixels.

| View | without | with fog | cost |
|---|---|---|---|
| Inside the fog | 2.00 ms | 3.09 ms | 1.09 ms |
| Among the treetops | 1.98 ms | 2.62 ms | 0.64 ms |
| 90 m up | 1.96 ms | 2.45 ms | 0.49 ms |
| Inside, 8 gusts' gaps open | 2.00 ms | 4.79 ms | 2.79 ms |

## Console and tests

- `fog` (how thick, and from how far you are seen; in multiplayer it sets only the machine it is typed on), `fog <0..1>`, `fog everywhere` (open land too), `fog auto`.
- Unit `test_fog_rules`: which biomes, all three conditions, drying, the gap, the woods in the world map.
- Scenario `forest_fog` (test level; needs a renderer to check more than the console): a gust opens a gap that the picture shows, and it closes again.
- Scenario `fog_hide` (test level): a deer and a wild dragon miss the dragon in the fog, see it after a gust, close by or without fog, and lose it when it goes off into the fog.
- Scenario `forest_fog_look` (full world: it needs real woods; renderer only): real rain, night, the pictures and the cost.
