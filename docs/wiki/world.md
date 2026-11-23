# The world

[← Wiki home](README.md)

Each world is made from its **seed**: the same seed always gives the same mountains, valleys, caves, sea, plants and wild dragon territories. The world goes on in every direction. Only what you change (dug holes, nests, bodies, items) is saved.

## Biomes

<!-- table:biomes -->
| Biome | Plants (most first) | Animals (most first) | Home of |
|---|---|---|---|
| **Plains** | Bush, Berry bush, Boulder, Crystal outcrop, Oak | Rabbit, Deer, Fish, Horse, Wolf | Earth dragon |
| **Forest** | Pine, Bush, Oak, Berry bush, Boulder, Crystal outcrop | Deer, Rabbit, Fish, Boar, Wolf | Earth dragon |
| **Swamp** | Reed, Swamp tree, Bush, Dead tree, Berry bush | Fish, Boar | Water dragon |
| **Desert** | Dry bush, Boulder, Cactus, Fire pepper bush | Sand lizard | Fire dragon |
| **Coast** | Reed, Palm, Boulder | Fish | Water dragon |
| **Snow peaks** | Boulder, Snow pine, Frost berry bush | Mountain goat, Rabbit, Fish, Wolf | Ice dragon |
| **Volcanic highlands** | Basalt rock, Fire pepper bush, Dead tree | Sand lizard | Fire dragon |
<!-- /table -->

Climate decides the biome: hot and dry land is desert, wet lowland is swamp, high ground is snow. Volcanic highlands rise where the land is volcanic. Console `findbiome <id>` takes you to the nearest one (ids: `plains`, `forest`, `swamp`, `desert`, `coast`, `snow`, `volcanic`).

## Plants

<!-- table:flora -->
| Plant | Grows in (most first) | Eat (hold F) | Claw it for (right mouse) | Cling to it |
|---|---|---|---|---|
| **Basalt rock** | Volcanic highlands | — | — |  |
| **Berry bush** | Forest, Swamp, Plains | 3 × berries, regrows in 5 min | — |  |
| **Boulder** | Snow peaks, Desert, Plains, Forest, Coast | — | — |  |
| **Bush** | Forest, Swamp, Plains | — | 1 × dry grass |  |
| **Cactus** | Desert | 2 × cactus pulp, regrows in 10 min | — |  |
| **Crystal outcrop** | Plains, Forest | 2 × crystal, regrows in 10 min | — |  |
| **Dead tree** | Swamp, Volcanic highlands | — | 4 × stick | yes |
| **Dry bush** | Desert | — | 3 × dry grass |  |
| **Fire pepper bush** | Volcanic highlands, Desert | 3 × fire peppers, regrows in 6.7 min | — |  |
| **Frost berry bush** | Snow peaks | 3 × frost berries, regrows in 6.7 min | — |  |
| **Oak** | Forest, Plains | — | 1 × stick | yes |
| **Palm** | Coast | — | 1 × stick | yes |
| **Pine** | Forest | — | 1 × stick | yes |
| **Reed** | Swamp, Coast | 2 × reed shoots, regrows in 6.7 min | 1 × dry grass |  |
| **Snow pine** | Snow peaks | — | 1 × stick | yes |
| **Swamp tree** | Swamp | — | 1 × stick | yes |
<!-- /table -->

- **Eat** a plant by holding **F** at it. A plant eaten bare grows back over time, and a water dragon's jet makes it grow back at once.
- **Claw** a bush, reed or tree (**Right mouse**) to knock off dry grass or a stick for your nest. They grow back in 10 minutes.
- **Cling** to a tree trunk with **Left mouse**.
- Plants are full again after restarting the game.

## Ancient trees

Here and there stands an **ancient tree**, far bigger than any other: a trunk 20 m thick and branches reaching 50–70 m out, with a flat crown floor about 140 m up, higher than any arrow or catapult stone can reach (only a human's crossbow can). Each biome has its own kind: elder oak (forest), great oak (plains), giant fir (snow peaks), banyan (coast), bald cypress (swamp), ashen giant (volcanic highlands) and baobab (desert). They are rare: about one every 8 km².

An ancient tree is part of the ground: you can land on its crown, its branches and its leaf masses, and dig into its trunk. Plants do not grow round its foot and roads go round it. The first time a kind of tree comes into view it may take a few seconds to appear.

Console: `tree` names the nearest one and how far it is; `tptree [crown|foot|above]` takes you there.

## Water

The sea and every lake lie at the same level. All water is drinkable. Water does not flow into holes you dig, even below sea level.

## Caves

Tunnels and caverns run under the land, down to about 150 m. They break through to the surface only in some places, so look for cave mouths. Inside a cave every sound echoes, and deep in, the world outside goes quiet. A cave makes good shelter for an ice or earth dragon's nest (see [Nests and family](nests-and-family.md)). You can also dig your own (see [Digging](digging.md)).

## Castles

Humans have built stone castles on gentle ground in the plains, forests and along the coast, from the seed like everything else. See [Castles](castles.md). Round each castle lie a few [farms](farms.md) with fields.

## Day and night

A day lasts 20 real minutes. The sun rises and sets, and the sky, fog and light change with it. The clock is at the top right of the screen. Different animals call by day and by night: birds in the day, crickets and owls at night, frogs in the swamp.

## Sound and music

All sound in the game is made in code: wind that rises with flight speed, surf near the shore, animal calls, wing beats and footsteps. Quiet music plays now and then: calm by day, slower at night, and faster when you are in danger. Volumes are in **Options → Sound**.
