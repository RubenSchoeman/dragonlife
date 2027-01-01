# Tree rendering: where we stopped (2026-12-31)

**Since then (2027-01-01):** the owner had the old flat crowns switched off within 250 m, with leaves filling the gaps (docs/design/trees.md, "Leaves"); that settles point 3 below. Built, but neither tested nor measured, at the owner's wish: they judge it in play. Joining far blocks into bigger ones past about 1000 m (fewer draws, trees coming and going in bigger squares) was discussed and left for the later performance work. Triangle counts and costs below are from before this change.

The owner (2026-12-31): "we need to discuss the rendering of the trees more when I am back." What they want to raise is not known yet: **ask first**, before building or measuring anything.

Everything is on `feature/leafy-trees` (pushed; **not merged**, no pull request). The owner has not played this build. They flew the trial before it ("the leafy crowns crown looks amazing", "it looks amazing so we have to implement it") and have seen pictures and a 15 s video of this one, without saying yet what they think of the video.

## How a tree is drawn now

Leaves are single opaque triangles over the crown; the further off, the fewer and bigger (`FloraLeaves`; docs/design/trees.md, "Leaves").

| Distance | Level | Triangles, oak / pine / redwood |
|---|---|---|
| to 64 m | CLOSE | 1894 / 2445 / 3627 |
| to 250 m | FULL | 829 / 1045 / 1556 |
| to 700 m | THIN | 236 / 265 / 400 |
| past 700 m | SPARSE | 114 / 105 / 164 |
| past the *Leafy trees* distance | SIMPLE, no leaves | 70 / 46 / 76 |

- *Leafy trees* (Options, Picture): no leaves, 250, 500 (default), 1000, 1500, 2048 m, all trees. The owner wants to play at "All trees".
- Levels change by whole 64 m cells (256 m blocks from 384 m off), at once, with no fade.
- Trees cast shadows to 350 m.

## What was measured (highest options, "All trees"; no need to repeat)

- Standing over woods the trees cost the graphics card 1.4 ms of a 4.3 ms frame (2.6 of 5.5 before the level past 700 m).
- In flight at 40 m/s: 8.7 ms on average, 6.8 slow frames a second; without leaves the same day 3.8 and 5.3. Runs differ by about as much. What is left in a slow frame is mostly the voxel engine (terrain), postponed by the owner.
- All of it: docs/PERFORMANCE.md, "Leafy trees".

## Rough or undecided

- Nobody has judged the switches at 64, 250 and 700 m in play: can they be seen, do they stutter?
- Seen from below, a conifer's branch layers are flat dark six-sided plates with leaves only round the edge (redwoods most of all).
- Bushes are still bare faceted lumps beside the leafy trees; so are the ancient trees, which are part of the terrain and have no leaves.
- Leaf size and density, how much the crowns sway, and the colours are first choices.
- One `--tag smoke` run stalled and was stopped at 200 s; the next passed in 41 s. The cause was not looked into.

## Worth discussing

1. **Play it first**, with the checklist in docs/PLAYTEST.md, then merge or change.
2. **Softer switches:** fade one level into the next over some metres. Each tree is drawn twice while it fades; not measured.
3. **Undersides of conifers:** leaves hanging under each layer, or layers that are not flat. A few more triangles on near trees only.
4. **Leafy bushes**, made the same way as the trees.
5. **More detail**, since the graphics card has room: finer leaves to 128 m, or THIN kept past 700 m (that one cost 1.2 ms).
6. **Textured leaves or pictures of trees far off:** looked at and not chosen; they clash with the flat low-poly look, and far trees are cheap already.
