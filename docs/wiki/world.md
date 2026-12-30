# The world

[← Wiki home](README.md)

Each world is made from its **seed**: the same seed always gives the same mountains, valleys, caves, sea, plants and wild dragon territories. The world goes on in every direction. Only what you change (dug holes, nests, bodies, items) is saved.

## Biomes

<!-- table:biomes -->
| Biome | Plants (most first) | Animals (most first) | Home of | Grass |
|---|---|---|---|---|
| **Plains** | Bush, Berry bush, Boulder, Crystal outcrop, Oak, Poplar, Wild cherry | Rabbit, Deer, Fish, Horse, Wolf, Leopard | Earth dragon | 1.3 m tall in patches (45 % of the ground), 0.4 m between |
| **Forest** | Bush, Pine, Oak, Berry bush, Birch, Maple, Vine oak, Boulder, Crystal outcrop | Deer, Rabbit, Fish, Boar, Wolf, Leopard, Black panther | Earth dragon | 100 %, 0.6 m tall |
| **Redwood forest** | Bush, Redwood, Berry bush, Vine oak, Pine, Boulder, Maple, Crystal outcrop | Deer, Rabbit, Fish, Boar, Wolf, Leopard, Black panther | Earth dragon | 60 %, 0.7 m tall |
| **Swamp** | Reed, Bush, Swamp tree, Vine cypress, Berry bush, Dead tree, Willow | Fish, Boar, Black panther | Water dragon | — |
| **Desert** | Dry bush, Boulder, Cactus, Joshua tree, Fire pepper bush, Acacia | Sand lizard, Leopard | Fire dragon | — |
| **Coast** | Reed, Mangrove, Palm, Boulder, Stone pine | Fish | Water dragon | — |
| **Snow peaks** | Boulder, Frost berry bush, Snow pine, Snowy spruce, Frost birch | Mountain goat, Rabbit, Fish, Wolf, Snow leopard | Ice dragon | — |
| **Volcanic highlands** | Basalt rock, Fire pepper bush, Charred pine, Dead tree, Ember tree | Sand lizard | Fire dragon | — |
<!-- /table -->

**Grass** grows thick in the forest, a little thinner under the redwoods: low, chunky blades out to about 400 m. On the plains it grows **long** (over a metre, straw-tipped) in patches with short, sparse grass between them; the patches lie in the same places in every game of a world. It sways as gusts of wind run across it, and it bends away from dragons: one standing on it flattens it a little, one running or flying low and fast parts it round its body, and wing beats close to the ground blow it outward in rings. The grass is only a look: every machine draws its own from the world's seed, so it costs nothing on the network, and it neither hides animals nor slows anyone. Turn it off with the console (`grass off`) if your graphics card struggles; the view distance option sets how far it reaches.

Climate decides the biome: hot and dry land is desert, wet lowland is swamp, cool and damp woodland is redwood forest, high ground is snow. Volcanic highlands rise where the land is volcanic. Console `findbiome <id>` takes you to the nearest one (ids: `plains`, `forest`, `redwood`, `swamp`, `desert`, `coast`, `snow`, `volcanic`).

## Plants

<!-- table:flora -->
| Plant | Grows in (most first) | Eat (hold F) | Claw it for (right mouse) | Cling to it |
|---|---|---|---|---|
| **Acacia** | Desert | — | 1 × stick | yes |
| **Basalt rock** | Volcanic highlands | — | — |  |
| **Berry bush** | Forest, Redwood forest, Swamp, Plains | 3 × berries, regrows in 5 min | — |  |
| **Birch** | Forest | — | 1 × stick | yes |
| **Boulder** | Snow peaks, Desert, Plains, Forest, Redwood forest, Coast | — | — |  |
| **Bush** | Redwood forest, Forest, Swamp, Plains | — | 1 × dry grass |  |
| **Cactus** | Desert | 2 × cactus pulp, regrows in 10 min | — |  |
| **Charred pine** | Volcanic highlands | — | 3 × stick | yes |
| **Crystal outcrop** | Plains, Forest, Redwood forest | 2 × crystal, regrows in 10 min | — |  |
| **Dead tree** | Swamp, Volcanic highlands | — | 4 × stick | yes |
| **Dry bush** | Desert | — | 3 × dry grass |  |
| **Ember tree** | Volcanic highlands | — | 1 × stick | yes |
| **Fire pepper bush** | Volcanic highlands, Desert | 3 × fire peppers, regrows in 6.7 min | — |  |
| **Frost berry bush** | Snow peaks | 3 × frost berries, regrows in 6.7 min | — |  |
| **Frost birch** | Snow peaks | — | 1 × stick | yes |
| **Joshua tree** | Desert | — | 1 × stick | yes |
| **Mangrove** | Coast | — | 1 × stick | yes |
| **Maple** | Forest, Redwood forest | — | 1 × stick | yes |
| **Oak** | Forest, Plains | — | 1 × stick | yes |
| **Palm** | Coast | — | 1 × stick | yes |
| **Pine** | Forest, Redwood forest | — | 1 × stick | yes |
| **Poplar** | Plains | — | 1 × stick | yes |
| **Redwood** | Redwood forest | — | 3 × stick | yes |
| **Reed** | Swamp, Coast | 2 × reed shoots, regrows in 6.7 min | 1 × dry grass |  |
| **Snow pine** | Snow peaks | — | 1 × stick | yes |
| **Snowy spruce** | Snow peaks | — | 1 × stick | yes |
| **Stone pine** | Coast | — | 1 × stick | yes |
| **Swamp tree** | Swamp | — | 1 × stick | yes |
| **Vine cypress** | Swamp | — | 1 × stick | yes |
| **Vine oak** | Redwood forest, Forest | — | 1 × stick | yes |
| **Wild cherry** | Plains | — | 1 × stick | yes |
| **Willow** | Swamp | — | 1 × stick | yes |
<!-- /table -->

- **Eat** a plant by holding **F** at it. A plant eaten bare grows back over time, and a water dragon's jet makes it grow back at once.
- **Claw** a bush, reed or tree (**Right mouse**) to knock off dry grass or a stick for your nest. They grow back in 10 minutes.
- **Cling** to a tree trunk with **Left mouse**.
- **Redwoods** are the tallest ordinary trees, 40 to 67 m: their trunks are bare for the first third, and you can climb one nearly to its tip and perch there. They give 3 sticks.
- **Vines** hang from the vine oaks (forest, redwood forest) and vine cypresses (swamp); willows trail their branches to the ground. They are only a look.
- **Mangroves** stand on stilt roots in the shallows along the coast.
- Plants are full again after restarting the game.

## Ancient trees

Here and there stands an **ancient tree**, far bigger than any other and bare of leaves: a trunk 25–40 m thick on buttress roots, great limbs forking out 60–110 m, and at the fork about 140 m up a broad, flat crown floor to land and nest on (each species can nest in the trees of its own land, see [Nests](nests-and-family.md)), higher than any arrow or catapult stone can reach (only a human's crossbow can). Each biome has its own kind: elder oak (forest), elder redwood (redwood forest), great oak (plains), giant fir (snow peaks), banyan (coast), bald cypress (swamp), ashen giant (volcanic highlands) and baobab (desert). They are rare: about one every 5 km² of land.

An ancient tree is part of the ground: you can land in its crotch and on its limbs, and dig into its trunk. Plants do not grow round its foot and roads go round it. The first time a kind of tree comes into view it may take a few seconds to appear.

<!-- table:ancient_trees -->
| Tree | Grows in | Crown floor | Top | Reach from the trunk | Climb (a human) |
|---|---|---|---|---|---|
| **Ashen giant** | Volcanic highlands (70 % of 1 km squares) | 140 m | 195 m | 84 m | 0.7 m/s (3 min to the crown) |
| **Bald cypress** | Swamp (12 % of 1 km squares) | 138 m | 185 m | 77 m | 0.7 m/s (3 min to the crown) |
| **Banyan** | Coast (70 % of 1 km squares) | 136 m | 172 m | 95 m | 0.7 m/s (3 min to the crown) |
| **Baobab** | Desert (12 % of 1 km squares) | 136 m | 174 m | 58 m | 0.7 m/s (3 min to the crown) |
| **Elder oak** | Forest (20 % of 1 km squares) | 140 m | 189 m | 95 m | 0.7 m/s (3 min to the crown) |
| **Elder redwood** | Redwood forest (20 % of 1 km squares) | 140 m | 189 m | 95 m | 0.7 m/s (3 min to the crown) |
| **Giant fir** | Snow peaks (10 % of 1 km squares) | 140 m | 213 m | 59 m | 0.7 m/s (3 min to the crown) |
| **Great oak** | Plains (20 % of 1 km squares) | 136 m | 182 m | 109 m | 0.7 m/s (3 min to the crown) |
<!-- /table -->

Console: `tree` names the nearest one and how far it is; `tptree [crown|foot|above]` takes you there.

## Water

The sea and every lake lie at the same level. All water is drinkable. Water does not flow into holes you dig, even below sea level.

## Caves

Three kinds of cave run under the land, down to about 200 m:

- **Caverns**: big rooms 20–60 m across, with rock pillars from floor to ceiling. Room to fly.
- **Tunnels**: long winding passages 8–16 m wide; a grown dragon walks and climbs through them.
- **Passages**: narrow 2–3 m tubes, for hatchlings and the young (a grown dragon digs to widen them).

Caves break through to the surface only in some places, so look for cave mouths: tunnels and passages open there, caverns never reach the surface.

Caves are **dark**: no sunlight reaches in, and a dark mist hides what is far. A dragon's eyes glow in the dark in its own colour (fire orange, ice pale blue, water teal, earth amber; a hybrid mixes its parents'), but they light nothing: to see, use **night vision** (**G**, see [Controls](controls.md)). The rock shows its layers: dusty brown floors, banded walls, darker ceilings, and deep down it turns darker and redder. Stalactites hang from the ceilings and stalagmites rise from the floors (you pass through them), and deeper than about 30 m you may find **glowing blue crystals** that light the cave round them. Inside a cave every sound echoes, and deep in, the world outside goes quiet. A cave makes good shelter for an ice or earth dragon's nest (see [Nests and family](nests-and-family.md)). You can also dig your own (see [Digging](digging.md)).

## Castles

Humans have built stone castles on gentle ground in the plains, forests and along the coast, from the seed like everything else. See [Castles](castles.md). Round each castle lie a few [farms](farms.md) with fields.

## Day and night

A day lasts 20 real minutes. The sun rises and sets, and the sky, fog and light change with it. The sun and the moon are big in the sky; the moon shows phases over an 8-day cycle, and on a clear night the stars come out. Clouds and an overcast sky hide them. The clock is at the top right of the screen. Different animals call by day and by night: birds in the day, crickets and owls at night, frogs in the swamp.

## Clouds

Clouds drift over the land with the wind, about 50 km/h, the same for every player in a game. Far away they fade into the sky. The kinds:

- **Cumulus**: huge white heaps, up to 1.5 km across and 800 m tall, with one to three domes leaning with the wind, their flat grey bases about 550 m up. Smaller fair-weather heaps (**humilis**), tall towers (**congestus**) and ragged low scraps in the rain (**fractus**).
- **Cumulonimbus**: rare towers over 2 km high with a flat anvil on top, where the sky is cloudiest.
- **Stratocumulus**: wide, flat, lumpy sheets just above the mountains.
- **Altocumulus**: fields of small puffs high up.
- **Cirrus**: long thin streaks very high up, lying along the wind.

Some parts of the sky are clear and some overcast. The big clouds (cumulus, cumulonimbus and, lighter, stratocumulus) cast shadows that move over the ground in daylight; the *Shadows* video option turns them off with the sun's shadows. You can fly up into any cloud: inside, everything turns white.

## Weather

The weather changes on its own every few in-game hours, the same for every player: **clear**, **fair** (the most common), **cloudy**, **overcast** and **rain**. Clouds grow and melt away as it turns.

- **Overcast**: a grey cloud layer closes over the sky about 700 m up; the light turns soft and grey. Fly up through it and you come out above a sea of cloud in the sunshine.
- **Rain**: under the grey layer rain falls and the ground darkens with wet. It is quieter in a cave, and above the clouds it does not rain at all.

**Fog in the woods:** on a night after rain, fog lies between the trees of forests, redwood forests and swamps, up to about 16 m deep. Down in it you see some 60 m at most; from the treetops or the air you look over it. It rises after dusk, once the rain has stopped, and is gone by morning. A **wing gust** (**V**) blows a gap in it that closes again after some seconds. Night vision brightens it but does not see through it.

The fog **hides you**: in thick fog animals, wild dragons and humans notice you only from about 20 m, and one that chases you loses you about 30 m off. Flying over it does not hide you, and your own wing gust shows you until its gap has closed.

Players can set the weather from the console (`weather rain`, `weather auto`).

## Storms

Now and then (about once every two in-game days) a **thunderstorm** sweeps across the land: a huge mass of dark cloud, about 7 km deep and 12 km wide, moving in one direction at about 60 km/h. It is the same storm for every player.

- **Seeing it come**: a storm starts about 10 km away and heads your way, give or take. Its nearly black base, about a kilometre thick, comes over the horizon with towering columns of cloud rising out of it a few minutes before it arrives, and you hear its thunder rumble from far off. You can try to fly round it, outrun it, or find shelter.
- **Inside**: it is dark, it pours with rain, and the underside of the storm hangs just above the hills. Flying up through its base means about a kilometre of blind grey cloud before you come out among the columns.
- **Wind**: the storm's wind pushes anything flying the way the storm travels and throws it about with gusts, bumps and drops. Flying in it is hard work; on the ground the wind does not move you.
- **Lightning**: bolts strike all over the storm, and they are drawn to things standing on the ground. A bolt that hits a dragon **on the ground** (standing, walking, swimming or clinging), an egg, a human or an animal **kills it**. A dragon **in the air** is not hurt: the bolt passes through it. A cave or overhang keeps you safe. A bolt sometimes sets a tree or the ground alight.
- **Thunder**: count the seconds between the flash and the thunder: every three seconds is about a kilometre. Near bolts crack, far ones rumble.

The world settings `storms` (how often they come; 0 = never on their own) and `storm_wind` (how hard the wind pushes) change them (see [Survival](survival.md)). From the console: `storm start` (one heading your way), `storm here` (on top of you), `storm stop`.

## Sound and music

All sound in the game is made in code: wind that rushes louder the faster you fly and howls in a storm (and falls silent in caves), surf near the shore, a soft patter of rain (a downpour in a storm), animal calls, wing beats and footsteps. Quiet music plays now and then: calm by day, slower at night, and faster when you are in danger. Volumes are in **Options → Sound**.
