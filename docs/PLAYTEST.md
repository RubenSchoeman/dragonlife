# Play-testing

Two parts. **Issues** found while play-testing: one line per issue, ticked when fixed (with the commit). **Checklists**: what the owner checks in the real game for each feature, newest first (moved out of `docs/PROGRESS.md` on 2026-12-30). When a checklist has been played through, mark its heading "(played YYYY-MM-DD)" or remove it; add new ones at the top of the checklists.

# Issues

## Playtest 2026-11-15

- Save: `playtest-2026-11-15` (seed 20261115), started with `tools/run.sh -- --seed=20261115 --save=playtest-2026-11-15`
- Log: `out/playtest-2026-11-15.log` (stdout) and `~/.local/share/godot/app_userdata/DragonLife/logs/godot.log`

### Issues

(Issues 2–4 were seen on the hatchling; fixed for every young stage.)

<!-- - [ ] short description — where/when it happened, what was expected -->
- [x] Egg stage: each rock of the egg should shorten the remaining hatch time by 1 second (feature request).
- [x] Juvenile dragon: the paws are scaled down in only two of the three dimensions, so they look out of proportion (one axis stays at full size).
- [x] Juvenile dragon: should be able to fly and glide, but with very little stamina (feature request).
- [x] Juvenile dragon: the lower jaw is not attached to the head; it floats in mid air.
- [x] Caves: the cave ambience (hum and drips) is too noisy. Instead, add an echo to every existing sound inside a cave (footsteps, dragon and animal sounds). Deep enough in a cave, the outside world (wind, surf, birds, outside animals) should not be heard at all.
- [x] Flying (2026-11-16): streaks off the wing tips when flying fast or turning tight; the dragon should drift a little in turns; both adjustable, not an upgrade. Done: `WingStreaks`, `air_drift`; console `streaks`, `drift`.
- [x] Flying (2026-11-16): a zoom climb (pulling up out of a fast dive) loses speed far too fast; could be an upgrade. Lower drag climbing fast, plus the Sleek Wings upgrade.
- [x] Walking on slopes: when walking up or down a hill, the dragon's body should tilt to match the slope instead of staying level.
- [x] Flying: while holding W, the mouse should steer the dragon up and down as well as left and right (looking down dives, looking up climbs and costs speed).
- [x] Flying: holding W and looking up climbed without losing speed, so a dragon could fly forever without stamina. Gliding must cost no stamina (only flapping, biting and clawing do); climbing must cost speed, forcing the nose down to glide and win speed back; speed comes only from going down or flapping; too slow, the dragon slowly loses height.
- [x] Flying: speed should drop a little slower when pulling up out of a fast dive.
- [x] Flying: diving, the whole dragon should pitch down, and it should be able to go straight down at high speed.
- [x] Landing: hitting the ground at a certain speed kills, medium speeds injure, slow landings are safe.
- [x] Flying: tuck the wings in (default middle mouse) to gain lots of speed and lose height fast, like a peregrine falcon's stoop.
- [x] Flying like an aeroplane: W + mouse still steers toward the camera's direction; A/D roll (bank) instead of turning, and the bank turns the dragon.
- [x] Flying: W + Space flies where you look instead of always climbing: level is just faster, looking up climbs that way, down dives.
- [x] Each dragon has a maximum climb speed (with wing beats), raised by an upgrade (Strong Wings).
- [x] Pausing time (P) looked like a crash (the game froze and stopped saving): show a large pause sign in the middle of the screen while paused.

## Owner requests 2026-11-24

- [x] Add leopards, snow leopards and black panthers to the biomes; all of them are allies of dragons and attack anyone that attacks a dragon.
- [x] Each animal eaten fills much less, so a dragon must hunt more.
- [x] Levels to 100; a maxed upgrade takes more points in tiers (five pips go green, then orange, then other colours); all points may go into one upgrade.
- [x] Levelling Tough hide also makes the dragon bigger.
- [x] Upgrades stopped growing at high ranks though points still went in: no top now, every rank adds (late tiers more slowly).

## Owner requests 2026-11-25

- [x] Things let go of from a dragon's mouth teleport to the ground: they now fall (an arc with the dragon's speed); creatures dropped from high up are hurt.
- [x] A tough human let out of the jaws lay on its side on the ground and ran about like that: it stands up again.

## Owner requests 2026-11-26

- [x] The dragon's running animation should look like a cat running: it now walks like a cat (one foot at a time) and gallops like a house cat (gentle back bend and rock), with footsteps per foot.
- [x] The head should bob in rhythm with the body when walking and running, more when running: it nods as each front foot lands.
- [x] Running looks great but walking is still stiff and unnatural: walking feet now stay planted on the ground (the legs bend to reach them), roll onto their toes and curl in the swing, with quicker steps, swinging shoulders and a slight side sway.
- [x] Leopards and other big cats: the limbs and tails were not connected to the animals: legs now hang from inside the body with a knee, the tail is rooted in the rump.
- [x] All cats that can climb should climb trees, even the ancient trees: leopards, snow leopards and black panthers rest up plain and ancient trees now and then, and climb after a foe up an ancient tree.
- [x] Animations for all cats so they move like real cats, cheaply: a cat's walk and gallop (planted feet, folding knees, flexing back), a swaying tail, nose up when climbing.
- [x] Hunting: pressing H again stops the hunt sense; what is left recharges slowly.
- [x] Remove the arrows over detected creatures and humans in hunting mode.
- [x] The nest marker is only a green translucent circle, always visible.
- [x] Deer limbs not attached; check all animals: every four-legged kind had the gap (deer, horse, cow, goat, boar, pig, wolf, rabbit, lizard; the sheep's wool hid it) and the horse's and pig's tails floated; all now joined. Chicken and humans were fine.

## Owner requests 2026-11-27

- [x] The wiki in the game: a *Wiki* button in the Esc menu opens every wiki page (how to play, what each thing is and does), with contents, links, Back and search.
- [x] Fire breath sets fire where it hits; the fire hurts anything touching it, sets trees alight, spreads from burning trees to nearby trees and burns things and people; it lasts a while, is cheap to run and draw, and its size is limited (console `fire max`, `fire limit`, `fire spread`, `fire burn` for testing).
- [x] Thin black dashed lines across the terrain (owner screenshot): two causes, both fixed at no frame-time cost. The terrain shader lacked the voxel add-on's step that hides unused LOD transition strips (they poked through along 32 m block borders); the mesher's `edge_clamp_margin` (0.02) left tiny folded faces near voxel corners (now 0).

# Checklists

## Call wheel on T (`feature/call-wheel-key`, 2027-01-01)

- [ ] R targets what glows; a second press goes on to the next one near the dot, or clears it. However long R is held, no wheel opens.
- [ ] With a dragon targeted, T opens the call wheel and T again closes it, with nothing sent.
- [ ] With the wheel open, point with the mouse and press the left button: the call goes out, the wheel closes, and the dragon does not bite.
- [ ] T with no dragon targeted: a line says to target one first.
- [ ] Options, Controls lists "Dragon call wheel" on T, and it can be changed.

## Scent compass (`feature/smell-compass`, `feature/smell-range`, 2027-01-01) (played 2027-01-01, the 1000 m range too: "We can get it into staging.")

- [ ] Follow a marker to a wild dragon (`wild go` for the nearest): is it where the compass says, also while flying and climbing?
- [ ] As a juvenile an adult smells red; grown up it smells green. Court it: it turns blue once it follows you.
- [ ] With a friend: each sees the other as a grey marker.
- [ ] Is 1000 m a good range, and is the line in the way of anything?
- [ ] Follow a low, wide marker from far off: it leads to a lair, and the dragon is there when you come near (about 600 m), without the marker jumping.

## Leafy trees (`feature/leafy-trees`, 2026-12-31) (played 2027-01-01: "That looks great.")

- [ ] Options, Picture: set *Leafy trees* to "All trees" and Apply. The trees change while you watch, out to the horizon.
- [ ] Fly towards a wood and through it: can you see trees change as they come nearer (at about 700, 250 and 64 m)? Does it stutter?
- [ ] Stand beside an oak, a pine, a willow, a palm and a vine oak (`findbiome` forest, swamp, coast): leaf size, vines, colours beside the grass.
- [ ] Watch a crown for a while: it leans and flutters with the grass's wind, not too much. Climb a redwood and perch: does the trunk stay under you?
- [ ] Burn a tree: it burns and leaves its black wood as before.
- [ ] Try "No leaves" and 250 m: the far trees have the same colours as the leafy ones.

## Tree list (`fix/tree-list`, 2026-12-31)

- [ ] Tree distance 3072 m: fly fast over woods for a few minutes. Do the trees come in at the horizon as before, with no gaps left behind?
- [ ] Turn round and fly back: the trees behind you are all there.
- [ ] Start the game, and jump somewhere far (`findbiome redwood`): the trees round you appear as fast as before.
- [ ] Burn a tree, fly off and come back: it stays burnt.

## Grass list (`fix/grass-list`, 2026-12-31) (played 2026-12-31: "The grass fills in smooth and it does still bend when flying over it.")

- [ ] Fly low and fast over long grass and forest: smoother than before?
- [ ] The grass ahead does not appear late, blink or leave bare squares, also right after turning round or landing.
- [ ] Dig in grass: the grass over the hole goes at once.

## Far trees play-test checklist (owner, fix/far-tree-groups)

- [ ] Tree distance 3072 m: fly where the frame rate dropped to 45 (your save "World"). Does it hold 60 now, and is the stutter gone or much less?
- [ ] Do the forests look the same, near and far? Watch for trees blinking some 300–400 m off, or coming in as squares at the horizon.
- [ ] Burn a tree and fly away and back: it stays burnt.

## Forest fog play-test checklist (owner, feature/forest-fog)

`tools/run.sh -- --seed=1 --nosave --start=adult`, then `findbiome redwood`, `time 23`, `fog 1` (`fog auto` hands it back).

- [ ] Walk about in it: is it too thick, too thin or right? (`thickness` in `forest_fog.gdshader`)
- [ ] Press **V**: is the gap big enough and open long enough? (`GUST_REACH`, `GUST_HOLD`, `GUST_CLOSE` in `FogRules`)
- [ ] Fly over the trees and look down on it, also in `findbiome swamp` and `findbiome forest`.
- [ ] Night vision (**G**) brightens the fog but does not see through it: right, or should it help?
- [ ] Hide: in the fog, walk past deer and a wild dragon (`wild earth`, then go 30 m off). Is being noticed from 20 m right? (`SEEN_FULL` in `FogRules`)
- [ ] Run from an attack into the fog: does it lose you, and is that fair?
- [ ] For real: `fog auto`, `time 17`, `weather rain 3 now`, and wait for the evening (`timescale` speeds it up).

## Mating call play-test checklist (owner, fix/mating-call-range)

`tools/run.sh -- --seed=1 --nosave --start=adult`; the **H** sense shows wild dragons in red.

- [ ] Land some 150–200 m from a wild adult, aim at it, press R and then T: does it glow and open the call wheel from there, and is it easy enough to aim at?
- [ ] Pick *Mating call*: it comes to you, lands and watches from about 15 m, with no warning or attack. Is 200 m the right reach?
- [ ] Get warned or attacked first (do not strike), then call: it calms down.

## Storm base play-test checklist (owner, feature/storm-base)

- [ ] `storm start`, and watch it come: is the base thick and dark enough, and do the columns still look right rising out of it?
- [ ] Stand under it: dark and heavy, but can you still see enough to play?
- [ ] Fly up through the base: is about a kilometre of blind cloud exciting or annoying? (`tall` in `content/clouds/storm_shelf.tres`)

## New trees play-test checklist (owner, feature/more-trees)

- [ ] `findbiome redwood`: do the redwoods feel giant when you walk among them, is the forest dense enough, is a redwood forest easy enough to come across without the command?
- [ ] Walk into a redwood holding **W**: you climb nearly to its tip and perch.
- [ ] `findbiome swamp` and `findbiome forest`: do the vines on the vine cypresses and vine oaks, and the willows, read as vines?
- [ ] Look round every other biome (`findbiome plains`, `desert`, `coast`, `snow`, `volcanic`): are there too many or too few of any new tree, any colour that does not fit (red maples, pink cherries, ember trees)?
- [ ] As a fire dragon, burn some trees in each biome: every kind catches, and its charred version looks like that tree burnt down. Light a redwood from the ground and from the air.
- [ ] An old save loads, with castles, nests and ancient trees where they were.
- [ ] Frame rate in a redwood forest, also with the tree distance option turned up.

## Tree nests play-test checklist (owner, feature/tree-crown-nests)

- [ ] Fly up to a giant fir in the snow (or load ChristiTest, `tptree tree_0_-5 crown`): its crown is a flat floor round the leader trunk, with room to walk all the way round.
- [ ] As an ice dragon, tap **N** on the fir's crown: "Flatness: flat" and "its own land's ancient tree" for land, warmth and water; hold **N**: the nest is built.
- [ ] The other kinds' crowns look flat-topped and still like trees from the side and from far off (elder and great oak, banyan, baobab, bald cypress, ashen giant).
- [ ] An ashen giant in the volcanic highlands (fire dragon) and a bald cypress in a swamp (water dragon) take a nest although the land round them is cold or dry.
- [ ] A fire dragon in a giant fir is still told the land and warmth are wrong.

## Rain sound play-test checklist (owner, fix/rain-sound) (played 2026-12-30: "a little sharp", more bass added, then "That is better")

- [ ] `weather rain 2 now`: a soft patter of drops, no hiss or flutter; after ten minutes it still does not grate.
- [ ] `storm here`, wait a minute: a heavier downpour comes in over the patter (with the howl), and goes when the storm passes.
- [ ] `cave go cavern` in the rain: muffled and duller at the mouth, gone deep in.
- [ ] `ambience` shows `rain` and `downpour` levels; tell Claude if either is too loud or too quiet.

## Wind sound play-test checklist (owner, feature/wind-sound) (played 2026-12-30: "That is better")

- [ ] Standing or walking on a calm day: the wind is silent or a faint breath now and then, never a steady hiss.
- [ ] Flapping along: a soft breeze; a long dive (tuck the wings): a loud, higher rush that falls away as you pull out.
- [ ] `storm here`, then stand in it: a moaning howl that rises and whistles with the gusts; flying into it is louder than flying with it.
- [ ] Walk into a cave in the storm: the wind fades by the mouth and is gone inside (rain still muffled at the mouth).
- [ ] After ten minutes of play the wind still does not grate. Tell Claude which loop is too loud or too dull.

## Climbing legs and test level play-test checklist (owner, fix/climb-legs)

- `tools/run.sh -- --testlevel`: flat ground, no trees; the wall ahead (north), the pillar east, the roof south, steps and ramps west. Anything in the way, or missing?
- Walk into the wall and hold A, then D: do the legs stay out to their own sides and step, with no legs swinging under the body?
- Crawl diagonally (W+D, S+A): does it look natural, and do the feet stay put on the wall while planted?
- Climb the pillar round its corners, and onto the roof from its back wall.
- Then the same in the real world on a cliff and a tree trunk.

## Wing gust play-test checklist (owner, feature/wing-gust)

- [ ] **V** beats the wings: they rise high, then one big downstroke with dust blown ahead; the gust slot on the action bar shows V and a 5 s cooldown; it costs stamina.
- [ ] Deer, wolves, sheep and cows in front are blown back and fall over, lie still for about two seconds, then get up (prey then run); things behind you are untouched.
- [ ] A big horse or another dragon is only pushed back (a smaller dragon further); nothing is hurt.
- [ ] Near a castle: archers and footmen in the gust fall over and stop shooting and striking while down; a knight or rider is thrown off its horse, falls, and the horse bolts.
- [ ] In the air the gust blows down and ahead (fly low over a herd and press V).
- [ ] As a human player (a friend's dragon, or `effect down 3`): you are blown back and lie on your back, a "Knocked down" icon counts down, your keys and weapons do nothing, then you get up. On a horse you are thrown off first and the horse runs.
- [ ] The tail sweep (Z) now shoves a human player back too.
- [ ] Upgrades **Storm wings** (harder push, longer knock-down) and **Tempest** (longer reach) in the U menu.
- [ ] Does it feel right? (strength 12 m/s, reach 9 m, down 2 s, cooldown 5 s; adults floor up to cow size, not most horses)

## Tail sweep play-test checklist (owner, feature/tail-sweep)

- [ ] **Z** whips the tail round behind: wind-up to one side, whip across, alternating sides; the head looks back; a swipe sound. The action bar's tail slot (between claw and the ability) shows Z and the cooldown sweep.
- [ ] Animals and dragons behind and beside you are hit and knocked back (small ones further); nothing in front is hit. Earth's club tail hits harder, water's long tail reaches further.
- [ ] Pressing Z again during the 1.2 s cooldown does not swing.
- [ ] On a slope, a sweep cuts the high side and fills the low side to a flat floor at your feet (dirt thrown up, grass and plants on it gone); in the air it does not level. No stutter of your dragon after a sweep.
- [ ] Tap **N** on a slope: "Flatness: too uneven … sweep it with your tail [Z]"; sweep, tap again: "flat".
- [ ] U menu: *Heavy tail* and *Long sweep* rows with now → next numbers.
- [ ] Multiplayer: another player sees your swing and is knocked back; the levelled patch shows for both.
- [ ] Digging still feels the same (the terrain-ready change).

## Big caves play-test checklist (owner, feature/big-caves)

Start a new world (old saves no longer load): `tools/run.sh -- --seed=1 --nosave`.

- `cave find`, then `cave go cavern`: is a cavern big enough to fly in, do the pillars look right? `cave go tunnel` and `cave go noodle`: can a grown dragon walk and climb the tunnels, is a passage only for the young?
- Walk in from a cave mouth: does the light fade naturally, the fog turn dark, the echo come in? And back out: does the outside come back without a jump?
- Is it dark enough inside, and is your dragon's glow enough to see by (`hybrid fire ice` for a mixed glow)? Another dragon's glow in multiplayer?
- Rock colours: dusty floors, banded walls, darker ceilings, redder deep down; do the bands read, too strong or too weak?
- Stalactites, stalagmites and the blue crystals: too many, too few, too big? Dig through a stalagmite's base: does it disappear?
- Fly over the land: no new holes outside cave-mouth areas; flora and grass not floating over cave mouths.

## Climbing animation play-test checklist (owner, feature/climb-anims)

- Climb a cliff or a dug shaft's wall: do the feet sit on the wall, and the belly close to it, without sinking in?
- Crawl up, down (S) and across (A/D): do the legs step the right way each time (diagonal pairs), and does the spine's side-to-side wave look natural or too much?
- Hang still: are the four feet planted and spread, the tail hanging down along the wall?
- Under an overhang or a cave roof: does the tail hang off it, and does the pose look acceptable?
- Climb a forest tree: do the legs grip round the trunk, is the neck along it, the head looking up?
- In multiplayer: does another player's dragon crawl the same way?

## Wildfire char, sky and medieval HUD play-test checklist (owner, feature/wildfire-char)

- [ ] Breathe fire into forest or plains grass: the flames creep through the grass as a line, faster with the wind, and stop at sand, rock, water and ground that already burnt; trees and reeds they reach catch.
- [ ] Where it burnt the ground is black and the grass is gone. Skip time (time menu x8, or `time`): after about a day and a half the black starts to fade, the grass comes back, and after 3 in-game days the land and the burnt trees are back.
- [ ] Start a fire, then `weather rain now`: the fires go out within a few seconds. A storm's lightning fires barely spread.
- [ ] One breath does not burn a whole plain (`fire` shows the counts; `fire grass 2000` lets it).
- [ ] The sun is big and bright with a glow, orange near sunset; the moon is big, shows craters and a phase that changes over the nights; stars on a clear night; an overcast sky hides them. (`tools/screenshot.sh sky`.)
- [ ] The HUD looks medieval: oak board, iron and brass frames, parchment key plaques, serif lettering; everything still readable at your screen size.
- [ ] Look toward an animal or a dragon: a scroll under the dot says "R Target Deer"; with a target held, looking at another says "Next: …"; nothing when looking at nothing.
- [ ] Burn some forest, save and quit, load again: the black ground and burnt trees are still there and keep recovering from where they were.
- [ ] Frame rate during a big grass fire and while looking at the sky stays smooth.

## RPG HUD play-test checklist (owner, feature/rpg-hud)

- [ ] The block at the bottom centre reads well at your window size; nothing overlaps the dragon too much.
- [ ] The ability circle: the ring drains while you breathe or shoot and fills back; the icon is your element; the key under it is yours (rebind Q in Options to see it change); it dims when the bar is too low.
- [ ] Bite, claw and a shot show a dark sweep until they can be used again; the bite slot lights while carrying; dig lights while digging; a mating call (T) sweeps the display slot.
- [ ] Status chips: set burning (fire breath from a wild dragon, a wildfire), then jump in water: the flame goes, a drop with 30 s comes; frost breath or frost ground shows the snowflake, mud the snail; carrying shows the load; running out of stamina shows exhausted; H shows the eye.
- [ ] Food and water gauges blink when nearly empty; the level badge shows your level.
- [ ] Rain makes you wet (`weather rain now`).

## Attack animations play-test checklist (owner, feature/attack-anims)

- [ ] Bite at nothing, at a deer, at another dragon (`npc earth adult 4.5`): the head rears back with the jaws wide, then the body lunges and the jaws snap. Is the wind-up readable without feeling slow?
- [ ] Claw a few times: right paw, left paw, right… Does the swipe read as a swipe (up and out, down and across)?
- [ ] On a hit: a small extra lunge, a split-second freeze, the target jolts away, the camera shakes. Too much or too little shake? Freeze long enough to feel?
- [ ] Let an NPC dragon bite you (`npc earth adult 4.5`, stand next to it and hit it): the camera shakes harder than when you strike.
- [ ] Breathe fire on something: no shake or freeze.
- [ ] In multiplayer: the other player's strikes and the targets' flinches show.

## Climbing play-test checklist (owner, feature/climbing)

- Walk into a cliff or a cave wall holding W: does it grab on when you mean it to, and not when you don't (walking past rocks, flying low along a slope)?
- Climb up, down and sideways; climb round a forest tree trunk with A/D. Is 3.5 m/s (Shift 5.6) the right speed?
- At the top of a cliff (`climb pit` makes a 10 m shaft to try), keep W held: does the hop onto the top feel right?
- Climb a forest tree to the top and perch; Space to jump off and fly; C to drop.
- Fly into a cliff: does it catch on, and can you push off and fly on?
- Climb until stamina runs out: does slipping off feel fair? Is hanging still (1.5/s) cheap enough?
- Under an overhang or a cave roof: does it work, and does the pose look acceptable?
- In multiplayer: does another player's climbing dragon look right?

## Storms play-test checklist (owner, feature/storms)

`tools/run.sh -- --seed=1 --nosave`.

- [ ] `storm start`: within a few minutes a dark wall of cloud comes over the horizon; thunder rumbles from far off. `storm` tells where it is.
- [ ] Fly into it: dark, pouring rain, low dark cloud; the wind shoves and bounces you (`storm wind`). Too strong or too weak? (`setting storm_wind 0.5`, `StormDef.push/gust/updraft`)
- [ ] Stand on the ground in it and wait (or `storm strike here`): a bolt kills you; fly and `storm strike here`: it passes through.
- [ ] Count flash to thunder; does the crack/rumble sound right?
- [ ] Try to fly round or away from one: is there time? Is it big enough? (`StormDef.length/width/speed`)
- [ ] Save and quit inside a storm, load: it is still there, in the same place.
- [ ] Multiplayer: both players see the same storm and the same bolts.

## Aim and target play-test checklist (owner, 2026-12-27, branch `fix/aim-and-target`)

- [ ] Earth dragon: put the crosshair on the ground near (5–10 m), far (50+ m), to the side and from the air; the rocks land on it. Zoomed in, zoomed out, first person.
- [ ] Fire, ice, water: the breath goes to the crosshair, also on the sea (frost makes ice where you aim).
- [ ] R: look toward a dragon, not exactly on it: the ring shows it; a tap targets it. With two dragons near the dot, tapping R on the target goes to the other and back; alone, a tap clears it. Is 17° the right cone? Should dragons be preferred over animals? Should a tap on a lone target clear it or keep it?
- [ ] T opens the call wheel on the dragon targeted.

## Dragon kin part a play-test checklist (owner, 2026-11-28)

`tools/run.sh -- --seed=1 --nosave`, console `grow adult`.

- [ ] Court a wild dragon of another species (R by it, gifts): it accepts and settles at your nest.
- [ ] Lay eggs (`young lay` to hurry): the HUD on hatching names both parents' foods; `young` lists the young (body species).
- [ ] `young age 3.5`: a hybrid young looks like its body species with the other parent's wings, tinted; its breath or shot is the hybrid's.
- [ ] `hybrid fire water`, `hybrid earth fire`, … : try each hybrid's ability on animals (steam scalds, magma burns, lightning is a fast straight bolt, hail and crystal and mud slow). Do the looks read well? (tints in `content/hybrids/*.tres`)
- [ ] Die with a hybrid young in the nest (`kill`): you live on as it, with its ability. Save, quit, start again choosing your first species: you are still the hybrid.
- [ ] In multiplayer, another player sees your hybrid's colours.

**Owner request 2026-11-27: the wiki in the game: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-27"; design `docs/design/menus.md`, "Wiki"; decisions in `docs/DECISIONS.md`). *Wiki* in the pause menu opens the player wiki (`docs/wiki/*.md`, read at run time and packed into the release build): contents grouped as on the home page, links between pages and to headings, Back, Home, search with snippets; Esc returns to the pause menu. `WikiMarkdown` (Markdown → BBCode), `WikiPages` (contents, links, search), `WikiScreen`. Unit test `test_wiki_markdown` (also checks every wiki link lands on a page and heading), scenario `wiki`, the `release` smoke scenario checks the pages are in the build. Play-test: Esc → Wiki, read a few pages, follow links, search "fire breath".

**Owner request 2026-11-27: wildfire: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-27"; design `docs/design/abilities.md`, "Wildfire"; decisions in `docs/DECISIONS.md`). A fire breath sets the ground it hits (20 s) and flammable plants in its cone alight; burning plants pass fire to neighbours (`FloraDef.flammability`, `burn_seconds`); a blaze lights at most 40 plants, 300 fires at once; everything touching a fire takes 12/s and keeps burning 3 s (animals, humans, dragons at the feet, players, corpses cooked, farm timber); fire dragons shrug off 80 % (`DragonDef.fire_resist`); burnt plants are gone 30 min (charred trunks), not saved; a water jet puts fires out. `FireRules`/`FireSpot`/`FireField` (plain, `test_fire_field`), `FireService` (Session/Fires, 4 Hz, sync within 800 m on change; protocol 33), `FireView` (three MultiMeshes, shader-animated flames and smoke). Console `fire [ground|tree [m]] | max | limit | spread | burn | douse | clear`. Scenario `wildfire`; the mp test clears the fire its breath step leaves. Quick check: unit tests, `wildfire`, `ability_fire`, `ability_water`, `ability`, `flora`, `tree_nest`, `human_climb`, `claw`, `berries`, mp (all green). Follow-up fix: a human player leaving no longer raises a `carry_point` on Nil script error (`CombatService.drop` skips players without a dragon; `test_combat_drop`; quick check unit tests, `drop`, mp green, mp server log free of script errors). Follow-up: **fire lights its surroundings when it is dark** (`FireLightRules`, pooled shadowless OmniLights in `FireView`: fires within 10 m share one, at most 8 nearest the camera, energy by darkness; `test_fire_light_rules`, scenario `wildfire` checks no light by day and lights at night, screenshot `forest_fire_night`; quick check unit tests, `wildfire`, `ability_fire` green). Follow-up: **black dashed lines across the terrain fixed** (terrain shader now hides unused LOD transition strips like the add-on's own shader; `edge_clamp_margin` 0 removes one-pixel folded faces; no frame-time change, flythrough 1.49 → 1.50 ms; decisions "Owner request 2026-11-27: black lines on the terrain"; quick check unit tests, `dig`, `dig_return`, `dragon_walk`, `human_walk`, `human_climb`, `tree_nest`, `ancient_tree`, `worldgen`, `flythrough`, mp green). Not run: the full `tools/check.sh` (due at the end of Phase 31). Play-test checklist below.

**Owner requests 2026-11-26 (second batch): done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-26"; decisions in `docs/DECISIONS.md`). (1) Big cats' legs and tail are joined to the body (`CreatureMeshBuilder._cat_limbs`: hips inside the torso, a knee, a two-part tail rooted in the rump) and (3) move like cats (`CatPose`: `DragonGait`'s walk and gallop, planted feet, folding knees, flexing back, swaying tail, nose up when climbing; 11 transforms a cat a frame, no network data); scenario `cat_moves`. (2) Cats climb trees (`CatClimb`, `FaunaDef.climbs_trees`/`climb_speed`): rest up a plain tree (in its leaves) or an ancient tree (crown floor, ~45 s up) now and then, climb after a foe up an ancient tree, come down head first; console `catclimb [ancient|down]`; scenario `cat_climb`. (4) H again stops the hunt sense; it is now a charge that refills slowly from what was left (full in 20 s, may start at a quarter; protocol 32). (5) No HUD chevrons over hunted things. (6) The home marker is only a green translucent circle, always shown. Follow-up: every other four-legged animal had the same leg gap (deer, horse, cow, goat, boar, pig, wolf, rabbit, lizard) and the horse's and pig's tails floated; fixed in the shared quadruped mesh (`test_animal_joints`, scenario `animal_lineup`). Quick checks: unit tests, `leopard`, `cat_moves`, `cat_climb`, `tree_raid`, `home_marker`, `raid_warning`, `hunt_sense`, mp (all green). Not run: the full `tools/check.sh` (due at the end of Phase 31). Play-test checklist below.

**Owner request 2026-11-26: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-26"; decisions in `docs/DECISIONS.md`). The dragon walks and runs like a cat: `DragonGait` (plain rules: a cat's lateral walk, a mild house-cat rotary gallop, stance share, stride rate by leg length, footfalls), `DragonAnimator` legs step with a planted sweep and a folded swing, and at a gallop the chest bends against the hips, the body rocks and rises once a stride, the head stays steady, the tail dips with the back; footstep sounds fall per foot (four a stride). Follow-up: the head nods with the stride (down as a fore foot lands; twice a stride walking, once and more galloping; passed down the neck with a lag). Second follow-up: a natural walk — walking feet stay planted (two-bone IK to foot targets, `DragonAnimator._walk_leg`), roll onto the toes and curl in the swing; walking stride ~2 leg lengths (1.7 strides/s at 5 m/s); the shoulders swing and the body sways a little; the gallop is unchanged. Scenario `dragon_gait` (side screenshots over one stride: `tools/screenshot.sh dragon_gait`). Quick check: unit tests, `dragon_walk`, `dragon_gait` (all green). Not run: the full `tools/check.sh` (due at the end of Phase 31). Play-test checklist below.

**Owner requests 2026-11-25: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-25"; decisions in `docs/DECISIONS.md`). (1) A tough human let out of the jaws no longer lies on its side while it runs about (the view kept the jaw's tilt; unit test). (2) Things let go of in the air fall: `FallRules` traces a plain arc (gravity 22, the carrier's velocity, sideways capped 30 m/s) once at release, `Falls` (server, in `CombatService`) moves items and creatures along it; an item's record carries the fall so a client draws it from one update (protocol 31); falling items can be caught; a creature is out of play while falling and is hurt landing on ground (`CastleStrike.fall_damage`, credited to the dragon), not in water. Scenario `drop`; `Scenario.wait_for_falls()`. Quick check: unit tests, 18 scenarios that carry or drop things, mp (all green). Not run: the full `tools/check.sh` (due at the end of Phase 31).

**Owner requests 2026-11-24 (between Phase 30b and 31): done**, each its own commit with a quick check (`docs/PLAYTEST.md`, "Owner requests 2026-11-24"; decisions in `docs/DECISIONS.md`). (1) Leopards, snow leopards, black panthers (`content/fauna/`, `dragon_ally`, `feature = &"cat"`): never hunt or flee dragons, go for any creature or human player that hurt a dragon in the last 30 s within 60 m (`FaunaSim.dragon_foes`); scenario `leopard`. (2) Every animal's meat × 0.35 (deer 21 food), so a dragon hunts more; a hunting adult now earns ~207 XP a day. (3) `max_level` 100 (same curve: 59 102 XP, ~280 in-game days for a hunting adult; owner chose to keep it); upgrade tiers: `max_rank` is one tier of five pips, 20 tiers, a rank of tier t counts 1 / (1 + 0.25 t) (no top: every rank adds, fixed after the owner's play-test), pips coloured per tier. (4) Tough hide grows the dragon (+3 % size a rank, new `size` group; `dragon_ranks` RPC, protocol 30). Not run: the full `tools/check.sh` (due at the end of Phase 31).

**Phase 30b — Grown ancient trees: done** (end-of-phase full check 2026-11-24: 1107 unit tests, 108 scenarios, mp, export, 77 min, all green) (owner request 2026-11-24: natural trees, leafless is fine, no frame-rate cost). Task 1 done (2026-11-24): spike `spikes/tree_grow_spike.gd` — trees grown as skeletons and written straight into the terrain's SDF grid (no mesh bake): fill 0.7–1.3 s per kind, voxels match to 0.16 m, frame time unchanged; found the add-on's grid layout (corners, `max_pos` one cell past), which also explains Phase 30's 1.3 m floor sink. Frame rate on the HUD (top left, option "Frame rate"). Task 2 done (2026-11-24): `TreeGrower` grows each kind from new def numbers (spreading oaks, a fir with a leader and whorls, a bottle baobab, a banyan with pillar roots); `AncientTreeShape` is the smooth union of the grown parts (bucketed, ~3 µs a call) and `fill_grid` writes the same values for the voxels; `AncientTreeGrids` fills on a worker thread and caches (zstd), no mesh bake, no leaves; floors at the set crown height; the trunk stops a fork's radius under the fork (no dome through the floor). Task 3 done (2026-11-24): bark with moss on flat upper faces (no leaf paint); thinnest wood 2.5 m (no breaking tips); scenario `tree_kinds` lands the dragon on every kind's crown floor and photographs it; circling a tree 1.9–2.6 ms median uncapped, `flythrough` unchanged, server layer 0.01 ms/s. Task 4 done (2026-11-24): nest, climb and raid pass on the new shapes (`tree_nest`, `human_climb`, `tree_raid`, `ancient_tree`, mp); `human_climb` now also climbs a whole trunk from the foot past both side-limb tiers to the crown floor; wiki (climbing ~3½ minutes) and design note known limits. **Next: Phase 31 (trade)**: write its plan in `docs/design/economy.md` (outline: a human player's goods and purse, a trade screen at a farm's store or a castle's market, NPC carters between castles), add its tasks to `docs/ROADMAP.md`, then task 1.


**Phase 30 — Ancient trees: done** (end-of-phase full check 2026-11-24: 1097 unit tests, 106 scenarios, mp, export, 76 min; three failures fixed and rerun green: wiki table, `ancient_tree`, `tree_nest`) (owner request 2026-11-23, put in before trade; the economy phases are now 31 trade, 32 building, 33 barracks). Plan: `docs/design/ancient_trees.md`. Task 1 done (2026-11-23): spike `spikes/ancient_tree.gd` — a tree as a `VoxelModifierMesh` from a baked `VoxelMeshSDF` shows at every LOD, collides, takes digs, matches the analytic SDF to 0.75 m, costs no frame time; an accurate bake takes 9 s (so: worker thread + cache). Results in `docs/DECISIONS.md`, "Phase 30". Task 2 done (2026-11-23): `AncientTreeDef` and seven kinds (`content/ancient_trees/`: elder oak, great oak, giant fir, banyan, bald cypress, ashen giant, baobab; `BiomeDef.ancient_tree`, `ancient_tree_chance`), `AncientTreeShape` (parts, `sdf`, `in_crown`), `AncientTreeSite`/`AncientTreeSites` (1024 m cells, ~1 tree per 8 km² on seed 1), `World.ancient_trees()`, `World.terrain_sdf` takes the union (the voxels do not have the trees until task 3); `test_ancient_tree_reach` (crowns 136–140 m over every missile but the player's crossbow, kept as the exception — decision); console `tree`, `tptree [crown|foot|above]`; `ADDING_CONTENT.md` section. Task 3 done (2026-11-23): the trees are in the voxels and drawn — `AncientTreeMesh` + `AncientTreeBakes` (bake_async, cached in `user://cache/ancient_trees/`; great oak 2 s), `AncientTreeLayer` (a `VoxelModifierMesh` per tree round every terrain viewer, every machine; digs near a tree wait for it via `TerrainEdits.gate`), bark/leaf paint (three world-map textures, terrain shader), no plants round the foot, roads go round; scenario `ancient_tree`; flythrough 6.9 ms avg, the layer 0.6 ms/s. Task 4 done (2026-11-23): nests in the crown — `NestSurvey.in_ancient_tree`, `NestRules` gives every kind a met "Shelter" line there (land, warmth, water still count); `CreatureTerrain.sample_near` (traced on the tree's SDF) keeps NPC dragons (mate, eggs, young) on the crown floor, walking off a branch is flight (`NpcPilot.DROP_TO_AIR`); `CombatService.ground_below` sees tree floors; scenario `tree_nest`; wiki. Task 5 part a done (2026-11-23): the human player climbs — `ClimbRules` + `HumanMotion` CLING (grab steep wood you walk into, crawl over it at the tree's 0.7 m/s, ~0.6 measured, stand on floors, jump to let go); round the trunk's top it hauls up straight through the branches to the crown floor (collision off; the server allows it inside the wood only there, `PlayerBody.may_be_inside`); server climb-rate cap; scenario `human_climb`; wiki. Task 5 part b done (2026-11-23): raiders climb — `FaunaSim._sense_tree` gives a melee raider whose goal is in a crown its foot spot by the trunk, `HumanBrain._to_tree` runs there, `CreatureMotion._climb` takes it up the trunk at the tree's pace onto the crown floor (archers stay below); creatures step with `sample_near`; `dragon_above` measured from the higher of the ground and the human; off-screen `RaidRules.TREE_EDGE` (× 2 for a tree nest's mate); scenario `tree_raid`; wiki. Task 6 done (2026-11-24): mp check (a remote human climbs a trunk: the server accepts it, the other peer sees it), rarity balanced (site rules eased; every biome about one tree per 4–7 km²), climb speed kept at 0.7 m/s, generated tree table in the wiki (`world.md`), `ADDING_CONTENT.md`; fix: the trunk's top ends inside the crown floor so the baked floor no longer sinks (shape VERSION 2, trees rebake once). **Next: Phase 31 (trade)**: write its plan in `docs/design/economy.md` (outline: a human player's goods and purse, a trade screen at a farm's store or a castle's market, NPC carters between castles), add its tasks to `docs/ROADMAP.md`, then task 1. Owner play-tests of Phases 13–30 are pending (checklists below).

Phase 29 — Coin, prices and castle food: done (end-of-phase full check passed 2026-11-22: 1062 unit tests, 102 scenarios, mp, export; 73 min). Plan: `docs/design/economy.md` (umbrella note for the human economy, Phases 29–32), "Phase 29". Task 1: purses, `GoodDef.base_price`, `PriceRules`, `StoreWants`; console `prices`, `coin`. Task 2: castle food (`HumanDef.eats`, `CastleFood`, start stock, eating once an in-game hour with the farms brought to the clock first); console `castle food`, `castle hunger`. Task 3: castles pay their farms (`GarrisonService.buy_load`, `Rent` at 18:00, `FarmDef.rent` 10 / 9 / 12); console `farm rent`. Task 4 (2026-11-22): the castle record syncs the store, purse, fed and food want (own version), the farm record always its purse; clients work out the server's prices; **rations lowered to 6 (knights, horse archers 7), from 10 / 12**, measured in `test_economy_balance` (one farm feeds a fort, a stone castle needs two); `castle store empty`; fix: `castle regrow` runs at the hunger ratio; scenario `castle_food`; mp checks. Phase 31 (trade) follows Phase 30.

Known issue (kept, decisions): a castle with more farms than it needs is glutted and its farms slowly spend their purses on rent (near 0 after 20 days). Phase 31 (trade) may let carts stay home when the castle is full, or tie rent to sales.

Phase 28 (defending farms, travel and regrowth) is done; its end-of-phase full check passed (2026-11-22, 1030 unit tests, 101 scenarios, mp, export). Owner play-tests of Phases 13–29 are pending (checklists below).

Extra (owner request 2026-11-24, between phases): **first-person view** — zoom in all the way, one more wheel step puts the camera on the dragon's head; it looks only as far as the head turns (`FirstPersonRules`); controls unchanged; wheel out leaves. Design: `docs/design/dragon.md`, "First-person view"; scenario `first_person`.

## Wildfire play-test checklist (owner, 2026-11-27)

- [ ] As a fire dragon, breathe at a pine in a forest: the ground where the flames land burns, the tree catches within a second or two, and after a few seconds neighbouring trees catch too.
- [ ] The fire stops growing after about 40 plants (`fire` shows the counts); `fire max 200` lets the next fire grow bigger, `fire spread 0` stops spreading.
- [ ] Walking an animal, a human or another dragon into fire hurts it and it keeps burning a moment after; your fire dragon takes little damage; farm buildings next to burning ground take damage.
- [ ] Burnt trees disappear and leave a charred trunk; they come back after about 30 minutes (or `fire clear`).
- [ ] A water dragon's jet puts fires out.
- [ ] At night (`time 23` or the time menu) a fire lights the ground, trees and dragons round it with a flickering orange glow; a big forest fire stays smooth. Tuning: `src/abilities/fire_light_rules.gd` (`ENERGY`, ranges, `MAX_LIGHTS`).
- [ ] A large forest fire does not drop the frame rate (frame rate on the HUD); a client in multiplayer sees the same fires.

## Big cats, hunt sense, home marker play-test checklist (owner, 2026-11-26)

`tools/run.sh -- --seed=1 --nosave`, console `grow adult`, `spawn leopard`.

- [ ] Look at a leopard, a deer, a horse and a pig close up: legs and tails joined to the body; it walks one foot at a time, gallops with the back flexing, the tail swaying (standing) or streaming out (running).
- [ ] `catclimb`: it walks to a tree and climbs into the leaves, rests, and comes down head first (`catclimb down` to hurry it). Does the perch look OK among the leaves?
- [ ] `tptree foot`, `spawn leopard`, `catclimb ancient`: it climbs the trunk (under a minute) onto the crown floor. Leave cats alone a while near trees: do they rest up trees now and then (not too often)?
- [ ] H starts the hunt sense; H again stops it and the bar charges back slowly; pressed again it lasts only what has charged. No marks over lit animals.
- [ ] The nest marker is a small green see-through circle at all distances, on the nest or at the screen's edge.
- [ ] Tuning: cat gait in `src/life/cat_pose.gd`, climbing in `src/life/cat_climb.gd`, the hunt charge in `src/progression/hunt_rules.gd` (`MIN_START`) and `hunt_cooldown`.

## Cat gaits play-test checklist (owner, 2026-11-26)

- Walk (W) and watch from the side: one foot at a time, hind foot then the fore foot on the same side; feet stay put on the ground (no skating), roll onto the toes and curl up in the swing; shoulders swing and the body sways a little. Try slow walking too (a little push on the stick, or a hatchling).
- Sprint: a gentle gallop, hind feet together then fore feet; the back bends a little.
- The head nods as each front foot lands, a small nod walking and a bigger one galloping; in first-person view the nod should not feel sickly.
- Speed up and slow down: the walk turns into the gallop smoothly, no leg jumps.
- A hatchling: shorter, quicker steps.
- Footsteps sound as each foot lands.
- Another player's or a wild dragon gallops the same way.
- Tuning, if it looks off: numbers in `src/dragon/dragon_gait.gd` and the top of `src/dragon/dragon_animator.gd`.

## Phase 30b play-test checklist (owner): grown ancient trees

`tools/run.sh -- --seed=1 --save=grown`, console `grow adult`, `tree`, `tptree` (and `findbiome <biome>` then `tptree` for each kind).

- [ ] Do the trees look natural (a solid trunk on buttress roots, limbs forking out, no gaps)? Bark with a little moss on the tops.
- [ ] Each kind looks like its kind: the oaks spread, the fir is a cone with a leader, the baobab a bottle, the banyan has hanging roots.
- [ ] Land in the crotch (`tptree`): a good nest spot; the frame rate (top left) stays steady flying round a tree.
- [ ] Any bits floating off the ends of thin branches far away?

## First-person view play-test checklist (owner)

`tools/run.sh -- --seed=1 --nosave`, console `grow adult`.

- [ ] Wheel in all the way, then once more: you look from the nose; no part of the head clips into the view (look round, down, while flying). Wheel out: back behind the dragon.
- [ ] Standing still, the mouse looks round only as far as the neck turns (a bit past sideways).
- [ ] Gliding without W, look round freely within that; the course does not change. W flies where you look; A/D bank turns carry the view.
- [ ] S on the ground: the dragon turns round and walks; no spinning.
- [ ] Does the head bob feel OK, or should the view be steadier?

## Phase 30 task 6 play-test checklist (owner): multiplayer and rarity

`tools/run.sh -- --host --seed=1` and `tools/run.sh -- --connect=127.0.0.1 --body=human` (or the start menu).

- [ ] Both windows show the same trees; the human climbs a trunk (`tptree foot`) and the host sees it climb.
- [ ] Flying about each biome: an ancient tree now and then (one per 4–7 km²), never in every view.

## Phase 30 task 5b play-test checklist (owner): raids on a tree nest

`tools/run.sh -- --seed=1 --save=treeraid`, console `grow adult`, `tptree`, build a nest in the crown (tap N to check it suits your type), lay eggs (a mate: `court accept`, `mate settle`), then `raid now`.

- [ ] The raiders march to the tree; archers wait below and cannot hit you up there.
- [ ] Footmen and knights climb the trunk slowly (`raid info`); you can meet them on the way up or on the crown floor.
- [ ] Away from the nest (`raid now` with you far off): does the mate hold the tree nest better than a ground nest?

## Phase 30 task 5a play-test checklist (owner): climbing as a human

`tools/run.sh -- --seed=1 --body=human --save=climb`, console `tptree foot`.

- [ ] Walk into the trunk: you hold on. W climbs (slowly), S down, A/D round, no key: you hang on; jump lets go.
- [ ] `tptree foot` again and climb all the way (about 4 minutes): under the crown you haul up through the branches and stand on the crown floor.
- [ ] Multiplayer (joined as a human): the same climb is not snapped back by the server.
- [ ] Does the pace feel right (slow, but not a chore)?

## Phase 30 task 4 play-test checklist (owner): nests in ancient trees

`tools/run.sh -- --seed=1 --save=treenest`, console `grow adult`, `tptree` (an earth or ice dragon shows the change best: `--type=earth` on a new world, or the start menu).

- [ ] Tap N on the crown floor: "Shelter: in an ancient tree's crown"; water and land still listed.
- [ ] Hold N: the nest is built on the crown floor and drawn there.
- [ ] Win a mate (`court accept`, `mate settle`), lay an egg: the egg and the mate stay up on the crown, also after flying away and back.

## Phase 30 task 3 play-test checklist (owner): ancient trees in the world

`tools/run.sh -- --seed=1 --save=trees`, console `grow adult`.

- [ ] `tree`: names the nearest tree; `tptree`: you stand on its crown floor. Fly round it: trunk in bark colour, branch tops and leaf masses green.
- [ ] Fly 1–2 km away: the tree stays on the skyline (plain colours, like the hills).
- [ ] `tptree foot`: land at the foot, no bushes or trees growing in the trunk; dig into the trunk (it opens).
- [ ] Each biome's kind (`findbiome snow`, then `tree`/`tptree` …): do they look like their kinds, and is the size right?
- [ ] First launch: a tree may take a few seconds to appear (bake); the next launch it is there at once.

## Phase 29 task 4 play-test checklist (owner): castle food, prices and coin together

`tools/run.sh -- --seed=1 --save=food`, console `grow adult`, `tpcastle -1_0 gate`. A second window for multiplayer: `tools/run.sh -- --host --seed=1` and `tools/run.sh -- --connect=127.0.0.1`.

- [ ] `castle food`: the fort eats 73 a day; its start store lasts ~3 days.
- [ ] `castle store empty`, then `prices`: every food at twice its base. Pass half a day (`time`): `castle food` shows it hungry and refilling slower.
- [ ] Leave the fort's farm working and pass a few days: the fort is fed again; burn the farm (or `farm break house`, kill the farmers) and in ~4 days it starves.
- [ ] Multiplayer: on the joined window near the fort, `prices -1_0` shows the same numbers and `fed` as on the host.

## Phase 29 task 3 play-test checklist (owner): castles pay their farms

`tools/run.sh -- --seed=1 --save=food`, console `grow adult`, `tpcastle -1_0 gate`, `farm` for the fort's farm.

- [ ] `farm info`: the purse, earned and rent today. `farm cart`: the farm's purse grows by the load's price (`prices -1_0`: the fort's sell column), the fort's falls (`castle store`).
- [ ] `farm rent`: 10 coin from the farm to the fort.
- [ ] `coin 0 -1_0`, then `farm cart`: the load goes in unpaid (`farm info` counts the units).
- [ ] Pass a few days (`time`): farm and fort purses add up to the same total; a hungry fort's farm gets richer.

## Phase 29 task 2 play-test checklist (owner): castle food

`tools/run.sh -- --seed=1 --save=food`, console `grow adult`, `tpcastle -1_0 gate`.

- [ ] `castle food`: the fort eats 73 a day (rations lowered in task 4) and its store lasts ~3 days; `castle store` shows wheat and vegetables.
- [ ] Burn its farm (or `castle hunger 0`) and kill a few soldiers: `castle food` shows the refill pace at × 0.25; refilling takes ~4 times longer.
- [ ] Leave the farms be and pass a few days (`time`): carts keep the fort fed (fed stays near 1).
- [ ] With the store eaten bare, `prices` at the fort: every food at twice its base.

## Phase 28 play-test checklist (owner): defending farms and refilling castles

`tools/run.sh -- --seed=1`, console `grow adult`, `garrison on`; the farm by fort `-1_0` is near the start (`farm` shows it).

- [ ] Land on the fields: farmers run, and soon 4 soldiers march down the road from the fort to fight.
- [ ] Fly off: after about 20 s of calm they march home up the road into the courtyard.
- [ ] Break the farm house (`farm break house`), then land by the road foot: a farmer runs up the road into the fort.
- [ ] At 10:00 and 15:00 a farmer carries a load up the road; `castle store` shows it arrive.
- [ ] Kill every soldier of a fort: a message says its farms will send new ones; `castle levy` shows when.
- [ ] Stay near (or `time` forward a day): a recruit walks up the farm road and joins; over ~3–5 days the fort fills again.
- [ ] Kill the soldiers and then the farmers: the fort is a ruin for good, with XP.
- [ ] Do sallies and refill times feel right?

## Phase 22 task 5 play-test checklist (owner): humans against dragons

Two machines (or two game windows): `tools/run.sh -- --host --seed=1` plays a dragon; `tools/run.sh -- --connect=127.0.0.1 --body=human` joins as a human (or pick "Play as: Human" on the Join page).

- [ ] The human shoots the dragon with the bow: the dragon's health falls (8 a full draw); 13 arrows kill an adult.
- [ ] The dragon bites, claws and breathes fire at the human: health falls (an adult: 3 blows kill); after the fire it burns on a few seconds.
- [ ] The human raises the shield (Mouse 2) facing the dragon: a bite takes far less.
- [ ] On a horse (`ride horse`, `E`), the dragon's blows mostly hurt the horse; its death throws the rider.
- [ ] The dragon kills the human: the dragon gets XP; the human comes back at a castle gate with its XP (the bar under the health bars).
- [ ] The human kills a deer: XP; `xp` in the console shows the level.
- [ ] On the host, console `setting pvp 0`: the dragon cannot hurt the human, nor the human the dragon.
- [ ] Does a lone archer against a juvenile feel fair, and against an adult hopeless enough? (`balance humans` for the numbers.)

## Phase 22 task 4 play-test checklist (owner): riding

`tools/run.sh -- --seed=1 --body=human --save=human`; you start at a castle gate; console `tpcastle nearest stable` (or walk to the stable shed in a courtyard corner).

- [ ] Walk up to a stable horse: it does not shy from you. `E` gets you on; the HUD shows the horse's health after the weapon line. `garrison` shows one horse fewer.
- [ ] W trots, Shift+W gallops; the horse turns at its own pace (does it feel right, or too slow to steer?); no jumping; stamina does not fall.
- [ ] Ride to the sea: the horse stops at the edge of deep water.
- [ ] X skips the crossbow while riding and the lance on foot. Swing the sword at a deer by the horse's feet (`spawn deer 1 3`).
- [ ] Lance: `npc fire adolescent 60`, hold Mouse 1 and gallop through it: one strike (the lance comes up); at a trot nothing.
- [ ] `E` again: you get off beside the horse; it stays there grazing; `E` gets you back on.
- [ ] `spawn wolf 2 10`: their bites mostly hurt the horse; `ride hurt 1000` at a gallop throws you (you lose about a quarter of your health; the horse lies dead).
- [ ] Quit while riding and Load: back in the saddle.

## Phase 22 task 3 play-test checklist (owner): a human's weapons

`tools/run.sh -- --seed=1 --body=human --save=human`; walk away from the castle; console `spawn deer 1 6`, `spawn wolf 1 10`, `npc fire adolescent 12`.

- [ ] Mouse 1 swings the sword; the deer dies in a few hits; stamina falls; swings come no faster than ~1 a second.
- [ ] Hold Mouse 2: the shield goes up, you walk only; a wolf biting from in front hurts much less.
- [ ] X: spear (a long thrust, reaches farther), bow (hold Mouse 1 to draw, the HUD shows the draw; let go to shoot; a quick tap shoots nothing), crossbow (one shot, "reloading 3 s").
- [ ] Arrows and bolts fly where the screen centre is; do they land near the aiming dot? (The pitch is aimed from the eyes at what the screen centre shows; arrows still drop over distance.)
- [ ] Hit the still dragon with each weapon; walk to the castle and swing at its people: nothing happens to them.

## Phase 22 task 2 play-test checklist (owner): playing a human

`tools/run.sh -- --seed=1 --body=human --save=human` (or the start menu: New game, Play as Human).

- [ ] You start outside a castle gate, facing away from it; the castle's people walk about and leave you alone.
- [ ] Walk, run (stamina falls; at empty you only walk), jump (about knee high), swim in the sea (head out, the dive key goes under); the camera feels right at this size.
- [ ] Hold the eat key in water: the water bar fills.
- [ ] `tp` somewhere: you land on the ground. Walk off a high cliff: you die, and are back at a castle gate in 5 s.
- [ ] Quit and Load: still a human, where you were. Start the same save as a dragon (`-- --save=human`, no `--body`): your dragon is as you left it.

## Phase 21 task 5 play-test checklist (owner): a whole raid

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate`, fly ~200 m away, `nest build`, `young lay` twice, stay near the eggs.

- [ ] `raid warn`: the horn from the fort's way, the HUD line, the red "Raid!" marker; `raid now` a moment later: no second horn, the party comes out of the gate.
- [ ] Fight them as they come (fire, bites): can an adult at level 1 save at least one egg? Killed raiders are one fewer at the fort (`garrison`).
- [ ] `raid off` while a party is out: they turn for home; `raid info` says raids are off; `raid on`: a new raid timed 2–4 days off.
- [ ] Away with a mate (court one first, fly > 1 km off): `raid now`, then `timescale 60` for ~40 s (two in-game days), `timescale 1`, `raid now` again: the mate wins both and is back to full in between.
- [ ] Clear the fort (`castle clear` near it, or kill them all): `raid info` says no castle raids the nest.

## Phase 21 task 4 play-test checklist (owner): raids while you are away

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate`, fly ~200 m away, `nest build`, `young lay` twice, then fly 1 km or more away.

- [ ] `raid now` with no mate: "Raiders from the fort came to your nest while you were away: an egg was lost." Back at the nest one egg is gone; `garrison` at the fort shows nobody missing.
- [ ] With a mate at the nest (court one first), away again, `raid now`: "your mate drove them off but was hurt (1 of 3 raiders fell)"; back home the mate is hurt; the fort is one short.
- [ ] Another `raid now` right after: the hurt mate loses, an egg goes, the mate lives.
- [ ] Is a full mate losing ~3/4 of its health to three footmen too harsh, or should it win easier?

## Phase 21 task 3 play-test checklist (owner): the raid party

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn), fly ~200 m away on open ground, `nest build`, `young lay` twice, stay by the eggs.

- [ ] `raid now`: a party (3 at level 1; `raid info` shows it) comes out of the fort's gate and runs at your nest. Do they find the way (round slopes and water)?
- [ ] At the nest they break the eggs first ("Your egg was broken."), leaving you be while an egg is left; then they come for you.
- [ ] Fly 100 m off: "The raiders turn for home."; they walk back in through the gate and patrol the courtyard; the raid sign on the home marker goes when the last is in.
- [ ] Another `raid now` and fight them: kills give the usual XP; kill two of three: the last turns for home. `garrison` at the fort shows them missing.
- [ ] With a mate at the nest (court one, or a new world): they go for the mate before you.
- [ ] Higher level (`xp 5000` or so): bigger parties, riders on horses and, from the big castle, knights.
- [ ] Too strong, too weak, too slow to arrive (a nest 1.5 km off takes ~4–5 minutes on foot)?

## Phase 21 task 2 play-test checklist (owner): raid warning

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn), fly ~300 m away, `nest spot`, `nest build`.

- [ ] `raid info`: the fort raids your nest; next raid in 2–4 days; the party's size.
- [ ] `raid warn`: a war horn from the fort's direction (turn the camera: it comes from that way), a line "A war horn sounds from the fort to the …", the home marker turns red with a crossed sign and "Raid!". Does the horn sound right (low, distant)?
- [ ] Save, quit and load: `raid info` shows the same next raid.
- [ ] `raid now`: the party marches (task 3); the sign goes when it is over; `raid info` shows the next one 2–4 days on.
- [ ] `castle clear` at the fort: `raid info` says no castle raids it (or the next castle in range does).

## Phase 20 task 4 play-test checklist (owner): regrowth

`tools/run.sh -- --seed=1 --save=regrow`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn).

- [ ] Kill all but two (leave an archer on the wall): `garrison` shows "held, regrowing 1 a day". `castle regrow` (one day): one footman is back in the courtyard. Kill one more so one is left: still 1 a day.
- [ ] Without the console: fly away, play (or fast-forward with the time menu) a day and come back: one more is there. Save and load in between: the progress is kept.
- [ ] `castle regrow 30`: back to full, the knight last, the riders on horses.
- [ ] A cleared castle (`castle clear`): `castle regrow 5` says it is a ruin; nobody comes back.
- [ ] Is a day per 4 survivors the right pace (a fort with 2 left takes ~6 in-game days, 2 hours real)?

## Phase 20 task 3 play-test checklist (owner): clearing a castle

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn).

- [ ] Kill the garrison one by one (or `castle clear` for the rest): while one is alive nothing happens; the last one dead shows "Fort cleared: … a ruin for good. +200 XP" and the stable's horses run off.
- [ ] `garrison` shows `cleared`; fly 1 km away and back: nobody is there. Save and load (with a save name): still empty.
- [ ] Is 200 (fort) / 400 (stone castle) a fair reward next to the kills (~665 for a fort's 12)?

## Phase 20 task 2 play-test checklist (owner): broken walls saved and shared

- [ ] `tools/run.sh -- --seed=1 --save=walls`; `grow adult`, `tpcastle -1_0 yard`, `castle break 3` and claw another piece half down; save and quit (Esc), load: the rubble and the half-worn piece (`castle walls`) are still there.
- [ ] Multiplayer: host and join; the host breaks a wall: the joined player sees the rubble (and can walk through the gap); a player who joins later sees it too.

## Phase 20 task 1 play-test checklist (owner): breaking walls

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle -1_0 yard` (the fort near the spawn), `garrison off` if the garrison gets in the way.

- [ ] Claw a wall piece from the courtyard: `castle walls` shows its health going down; it breaks into a heap of rubble in ~25 strikes and you can walk out through the gap.
- [ ] As an earth dragon (new world, or `ability rock_spit`): about 4 rocks break a fort wall piece; rocks no longer fly through walls.
- [ ] Fire breath on a wall wears it down (20 a second; ~15 s for a fort wall piece).
- [ ] With the garrison on: break a wall piece an archer stands on; it drops onto the rubble and is hurt (or dies, counted as your kill).
- [ ] Land on rubble: you stand on the heap, not in the air where the wall was.

## Phase 19 task 3 play-test checklist (owner): knights in the castles

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, then `tpcastle <id> gate` at the fort near the spawn (1 knight) or the big `castle` 0_-1 (2), and land 60 m out of the gate.

- [ ] The fort's knight rides out with its 2 riders; `garrison` shows `knight 1/1` and 5 horses.
- [ ] An adult beats a knight with real effort: step aside from the charges, bite the horse while it wheels, finish the knight on foot from the side. Each charge you fail to dodge costs ~30.
- [ ] A juvenile (`grow juvenile`) should flee: two charges kill it.
- [ ] Killing a knight gives 100 XP.

## Phase 19 task 2 play-test checklist (owner): knights' charge

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `findbiome plains`, then `rider knight 1 60` (or `tpcastle <id> gate` at the big `castle` 0_-1 and land 60 m outside).

- [ ] The knight rides at you at a gallop, lance couched level and shield up, strikes once as it passes, rides on, turns in a wide circle and comes again. Close up, it first rides off before turning to charge.
- [ ] A late step (or short hop) aside makes it miss.
- [ ] Biting it from the front does about half of a bite from the side or behind (`humans` shows its health).
- [ ] Hover over it out of lance reach: it waits below you instead of charging.
- [ ] Kill its horse: it gets up with a sword and fights on foot.
- [ ] Does the charge feel dangerous but fair (40 a pass, one every 5–6 s)? Balance is task 3.

## Phase 18 task 4 play-test checklist (owner): cavalry

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, then `tpcastle <id> gate` (the fort near the spawn has 2 riders; the big `castle` 0_-1 has 2 riders and 2 horse archers).

- [ ] In the courtyard the riders sit their horses (blue tunics, spears); the stable keeps the rest of the horses (fort 2, castle 2).
- [ ] Land 60 m out of the gate: the riders trot through the gate and gallop at you; horse archers ride out, stop and shoot.
- [ ] Run (or fly low) away across the plain: the riders follow up to ~400 m from the castle, footmen stay near it; farther, they give up and canter home.
- [ ] Kill a rider: the horse runs off wild; `garrison` shows the stable one horse fewer, and it stays so after flying 1 km away and back.
- [ ] Does riding through the gate look all right (they trot inside the walls)? Do they ever get stuck in the courtyard?
- [ ] Known: horses and riders pass through each other and through the stable shed.

## Phase 18 task 3 play-test checklist (owner): riders

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `findbiome plains`, then `rider footman 3 80` (or `rider archer 2 60`).

- [ ] The riders sit their horses: legs down the horse's sides, hands forward, leaning in at the gallop. Does it look right (height in the saddle, where on the back)?
- [ ] They spot you, shout and gallop at you (far faster than men on foot), slow as they close and strike down from the saddle; three come from different sides, not all on one spot.
- [ ] Kill a rider: its horse runs off and lives wild (it flees you like a wild horse). Kill a horse: the rider gets up and fights on foot.
- [ ] Mounted archers stop and shoot from the saddle; up close they use the knife.
- [ ] Multiplayer: a client sees the riders seated.
- [ ] Known: riders and horses pass through each other; castles do not send riders out yet (task 4).

## Phase 18 task 2 play-test checklist (owner): castle stables

`tools/run.sh -- --seed=1 --nosave`; console: `castles`, then `tpcastle <id> gate` (walk in) or `tpcastle <id> stable` (across the courtyard from it).

- [ ] A wooden shed with a hay rack stands in a courtyard corner (not by the gate, not by a catapult), and the castle's horses (stone castle 6, fort 3) graze about it. Does the shed look right next to the walls and the keep?
- [ ] Come in at the gate or land in the courtyard: the horses bolt together to the side of the courtyard away from you and wait there facing away. They never run out of the gate.
- [ ] Kill one (`garrison` shows `horse 2/3`): a big corpse; fly 1 km away and back: still one fewer. The soldiers do not lose heart over a dead horse.
- [ ] Known: the shed is not solid (you and the horses pass through its posts); in the fort the keep hides the far corner, so they run only ~18 m.

## Phase 18 task 1 play-test checklist (owner): wild horses

`tools/run.sh -- --seed=1 --nosave`; console: `findbiome plains`, then look about (or `spawn horse 6` in front of you).

- [ ] Herds of 4–9 horses graze on the plains. Do they look like horses (long legs, raised head on a long neck, black mane and tail)? Next to a deer (`spawn deer`) a horse is clearly bigger.
- [ ] Walk toward a herd: when the nearest one sees you (~60 m) the whole herd bolts together, whinnying when hurt. On foot you cannot catch them (15 m/s); from the air you can.
- [ ] Kill one: a big body (140 food) you cannot lift (350 kg); the XP line says 50 (100 if hunt-sense marked).
- [ ] Too skittish, too fast, too many? Numbers in `content/fauna/horse.tres` (`flee_distance`, `run_speed`, `habitats`).

## Phase 17 task 4 play-test checklist (owner): circling a castle

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle 0_-1 gate` (the big castle, 6 archers, 2 catapults).

- [ ] Fly round it yourself, ~90 m out, slowly: arrows hit now and then, a stone now and then (35). Then at full sprint: most arrows fall behind or wide; you lose little. Weave and it is less still.
- [ ] Hover in front of the wall at 50 m: the archers hit you often (a hovering dragon is easy).
- [ ] `circle 8 90` / `circle 24 90` flies the circle for you (`circle off` to stop); watch your health. Too hard, too easy? Numbers: `aim_spread_per_speed` in `src/humans/human_def.gd` (archer) and `content/siege/catapult.tres`; arrow speed and damage in `content/abilities/arrow.tres`.
- [ ] Wiki: `docs/wiki/humans.md`, "Flying past a castle". Right?

## Phase 17 task 3 play-test checklist (owner): catapults

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles` (the big `castle` style `0_-1` is 1.8 km E), `tpcastle 0_-1 above`, then `siege`.

- [ ] Two catapults stand in the courtyard corners, facing out, each with two footmen behind it. Does the catapult look right (frame, wheels, arm, stop beam)? Do they stand clear of the corner towers?
- [ ] Land 50–120 m outside, in front of one: it turns to you (slowly), the arm is cranked back, then it snaps up and a stone with a deep thump comes over the wall. Stand still: some land on you (~35 health). Keep moving: they miss.
- [ ] Closer than 35 m: it cannot throw at you. Come within ~14 m: the crew fights you.
- [ ] Kill both crewmen (`siege nocrew` for a quick try): it stops. Bite or burn it (400 health; bites do half): it falls apart with a crash, 60 XP; `garrison` shows catapult 1/2, also after leaving and coming back.
- [ ] Known: stones fly through the castle's walls; no wreck lies after breaking it.

## Phase 17 task 2 play-test checklist (owner): archers shoot

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `human archer 3 50` (on open ground) or fly to a castle (`tpcastle above`).

- [ ] The archers stop, turn to you, draw (bow held out upright, string hand to the face) and shoot every 2–3 s. Does the draw look right?
- [ ] Stand still at 40–50 m: most arrows hit (about 4 health each). At 110 m or more: most miss.
- [ ] Fly past fast, or turn after an arrow leaves: it misses behind you. Fly straight and steady: they lead you and hit.
- [ ] At a castle the wall archers stay on the walls: they shoot when you are within ~140 m, and just watch when you are farther. Land next to one: it fights with a knife.
- [ ] Too hard, too easy? Numbers: `aim_spread`, `aim_spread_per_m`, `missile_range` in `content/humans/archer.tres` (the defaults are in `src/humans/human_def.gd`); the arrow's damage and cooldown in `content/abilities/arrow.tres`. Balance comes in task 4.
- [ ] Known: an archer behind a hill shoots into the hill.

## Phase 17 task 1 play-test checklist (owner): arrows and stones

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`.

- [ ] `missile arrow` (40 m in front, 8 m up): an arrow flies at you, pointing along its flight, with a bow's twang; it hits for about 4 health and thuds. `missile arrow 100`: a longer, higher arc; walk or fly sideways and it misses. Does the arrow look right (size, colours)?
- [ ] `missile catapult_stone 70`: a big stone with a deep thump comes down on you: about 35 health, a dust cloud, no crater in the ground.
- [ ] Earth dragon (`ability rock_spit`): rock spit still knocks craters; an NPC earth dragon's spit still finds you (its aim changed a little: exact now on hills).
- [ ] Multiplayer: a client near the server's dragon sees the arrow fly.

## Phase 16 task 5 play-test checklist (owner): killing humans

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle gate`.

- [ ] Kill a footman: it falls on its back and leaves a body you can eat or carry (meat, 25 food). The XP line says "killed a footman" (53 XP; an archer 47). Too much, too little? The number is `xp_human_factor` (1.25) in `content/levelling/default.tres`.
- [ ] Hunt sense (H) lights the humans too; a marked kill pays double.
- [ ] Kill some, fly 1 km away, come back: the dead stay dead.
- [ ] Wiki: read `docs/wiki/humans.md`. Clear, right, anything missing?

## Phase 16 task 3 play-test checklist (owner): garrisons

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, fly to the nearest (the fort 1.5 km SW) or `tpcastle gate`.

- [ ] Within ~600 m the garrison is there: `garrison` says how many are about. The fort: 6 footmen walking the courtyard, 3 archers standing on the walls (they shift a step now and then). The big `castle` style: 10 and 6.
- [ ] Land near: the footmen shout and come out by the gate. Archers stay on their walls (their bows come in Phase 17).
- [ ] Kill some, fly 1 km away and come back: the dead stay dead (`garrison`: e.g. footman 4/6); the hurt come back whole. Kill most: the rest run when they see you.
- [ ] `garrison empty` / `garrison fill`: the castle empties or fills up again.
- [ ] Saved (task 4): kill a few, save and quit (`tools/run.sh -- --seed=1 --save=humans`), load: `garrison` shows the same count. Multiplayer: a client's `garrison` near the castle shows the server's count; a footman one player kills is gone for the other.
- [ ] Frame rate near a castle with its garrison about (`perf`: the `garrisons` and `fauna_step` lines stay small).

## Phase 16 task 2 play-test checklist (owner): humans fight

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle gate`, then `human footman 4 25` (they spawn by the castle and belong to it). Or `tpcastle yard` and `human footman 4 12`.

- [ ] Stand still: one footman stops, faces you and shouts (a grunt), the others come running; they surround you and swing; your health drops (6 a swing less a little for scale, every 1.2 s each).
- [ ] Bite or claw them: mail takes a fifth of each hit. Kill three: the last one runs off (out of the gate if inside).
- [ ] Walk away 130 m from where they were spawned: they stop chasing and go back to walking about.
- [ ] Inside the walls they walk about the courtyard and never through a wall, tower or the keep; to reach you outside they go out by the gate and down the new **stone ramp**. Does the ramp look right? Do they float or sink anywhere?
- [ ] Hover or fly over 60 m above them: they gather and watch, not chase.
- [ ] As a hatchling (`grow hatchling`), they notice you only within ~30 m.
- [ ] Wolves and deer no longer walk through castle walls.

## Phase 27 play-test checklist (owner): farm store and broken farms

`tools/run.sh -- --seed=1`, `tpfarm nearest gate` (the fort's farm `-1_0/0`); `grow adult`; `store`, `farm walls`.

- [ ] `store` shows what the farmers brought in (harvests, milk, eggs, wool); it fills over a day or two (`field grow 24`).
- [ ] As a fire dragon, burn the barn down (about 10 s of breath): it falls into a low charred heap you can walk through; nearby fences may burn too.
- [ ] As a frost or water dragon, break another building or fence piece (slower); claws work too, bites do not.
- [ ] Stand in the burnt barn and eat (F): meat and eggs first, then milk, grain and vegetables; the wool stays; `store` goes down.
- [ ] As a hatchling or juvenile, eat at the barn door without breaking it; as an adult you cannot.
- [ ] Break a pen's fence: its animals bolt; break the house: the farmers run off over the fields instead of hiding.
- [ ] Save, quit, load (and in multiplayer, on the other player's screen): the heaps and the emptied store are the same.

## Phase 26 play-test checklist (owner): crops and farmers

Start with `tools/run.sh -- --seed=1` and `tpfarm nearest gate` (the fort's farm `-1_0/0`), or any farm (`farms`).
- [ ] The fields show their stages: bare furrows, dark seed rows, shoots, green crops, ripe golden wheat/barley, cabbages, carrot and turnip tops; stubble after harvest.
- [ ] By day 3–4 farmers (straw hats, pitchforks) come out of the house; watch one plough, sow, fetch water at the well and water, harvest and carry to the barn (`fields`, `farmers`, `barn` show what is going on; speed time with the fast-forward buttons).
- [ ] They milk the cows, shear the sheep and gather eggs (`farm produce` drops, `barn` fills).
- [ ] Fly in close as an adult: the farmers run into the house and stay in a while; as a hatchling they poke at you.
- [ ] At 20:00 they go in; at 6:00 they come out.
- [ ] Land on a ripe wheat field and eat (F): food goes up, the field turns to stubble.
- [ ] Leave for a day (or `field grow 24`) and come back: the fields moved on.
- [ ] The frame rate holds near a farm.

## Phase 25 play-test checklist (owner): farm animals

`tools/run.sh -- --seed=1`; console `tpfarm` (the fort's farm `-1_0/0`: 3 cows, 4 pigs, 10 chickens), `farm animals`; a dairy for sheep and goats (`farms`, then `tpfarm <id>`).

- [ ] The animals look right: cow (patches, udder, horns), pig (snout, curly tail), sheep (fleece, dark face), goat, chickens (comb, wings that flap when they run).
- [ ] They graze in their pens and never walk through a fence; land by a pen: they crowd to its far side; by the coop the chickens scatter.
- [ ] As an adult, swoop on the farm and carry off a cow (`grow adult`); eat it (beef).
- [ ] Fly 2 km away and back: the cow you took (and any you killed) is still missing; save, quit, load: still missing.
- [ ] `farm fence break <pen>`: that pen's animals run off and live as wild animals.
- [ ] The frame rate holds at a farm with its animals.

## Phase 24 play-test checklist (owner): roads

`tools/run.sh -- --seed=1`; console `roads`, `tproad` (the fort `-1_0`'s farm road), `tproad -1_1|-2_2` (a 2.6 km castle road).

- [ ] Follow a road from a castle's gate to its farm and on toward the next castle: it looks like a road (gravel between castles, earth to farms), lies on the ground, never climbs a cliff or runs into a lake.
- [ ] No trees or bushes on a road; dig a hole in one (it is gone there).
- [ ] `road walk footman` (and `road walk footman run`) near a road: the footman keeps to it, stops at the far end and stays round there; come close and it fights, then walks on.
- [ ] The frame rate holds flying along roads.

## Phase 23 play-test checklist (owner): farms

`tools/run.sh -- --seed=1`; console `farms`, then `tpfarm` (the nearest, `-1_0/0`, 1.7 km SW of the start).

- [ ] The farm sits well on its hill: the terrace wall meets the ground all round, the ramp runs down from the gate to the ground, nothing floats or sinks.
- [ ] Fly round it: house, barn, well, fences and pens look right from every side (no missing or inside-out faces); the fields follow the slope and look ploughed.
- [ ] Land in the yard, on the barn's roof (`tpfarm barn`) and on a field (`tpfarm field`): you stand on them; you cannot walk through fences or buildings.
- [ ] No trees or bushes on the yard, ramp or fields; the forest comes up to the fields.
- [ ] Look from the fort (`tpcastle -1_0 tower`): the farm is in reach, its gate faces the fort.
- [ ] Visit a dairy and a grain farm (`farms`, then `tpfarm <id>`): different pens and many more fields.
- [ ] The frame rate holds flying over farms.

## Phase 15 play-test checklist (owner): castles

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles` (the nearest is a fort 1.5 km SW), `tpcastle above` (or fly there).

- [ ] Fly to a castle: it can be seen from far (about 1.8 km at view distance 1), sits well on the ground on its stone base, no trees grow through it. Does it look like a castle? Too plain, too grey, wrong size against your dragon?
- [ ] Land on a wall, a tower and the keep's roof; walk along a wall; walk in through the gate (`tpcastle gate`) and about the courtyard (`tpcastle yard`). You never fall through or get stuck.
- [ ] The frame rate holds near a castle and flying over several (`perf`: the `castles` line stays small).
- [ ] `castle info` and `tpcastle <id> wall|tower|gate|above` work for another castle from the list (the big `castle` style is `0_-1`, 1.8 km E).
- [ ] Multiplayer: another player sees the same castles and can land on them.
- [ ] Known, not yet handled: digging aimed at a wall digs the ground behind it. (Animals are kept out of castles since Phase 16 task 2.)

## Wing streaks and drift play-test checklist (owner, 2026-11-16)

Owner request: streaks off the wings flying fast or turning tight; a little drift in turns; adjustable; not an upgrade. `tools/run.sh -- --seed=1 --nosave`; console: `grow adult`. Climb high, glide, hold A or D; dive or stoop.

- [ ] A hard bank (A or D held) at glide speed: thin white streaks from both wing tips; a gentle glide shows none. In the bank the dragon slides a little wide of the turn (about 34°), and lines up again when you let go.
- [ ] A dive or stoop: streaks from about 32 m/s, full from about 54 m/s.
- [ ] Too much drift or too little? Console `drift 2` doubles it, `drift 0` turns it off, `drift` shows it. Owner play-test: `drift 3` felt best, now the default. The kept number is `air_drift` (0.45 s) in `src/dragon/dragon_def.gd`.
- [ ] Streaks too strong, too long, too early? Console `streaks 0.5` (strength), `streaks speed 1.8 3` (× glide speed), `streaks turn 1.0 1.5` (g), `streaks length 0.45` (s); `streaks` shows them. Tell me the numbers to keep (`src/dragon/streak_rules.gd`).
- [ ] Multiplayer: another player's streaks show.

## Blood spatter play-test checklist (owner, 2026-11-16)

Owner request: red pixels scatter from whatever takes damage. `tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `wild go` (or hunt a deer).

- [ ] Bite or claw an animal or a wild dragon: a spray of small red drops flies off it and falls. Hit harder (or a bigger body): more drops.
- [ ] Get hit by the wild dragon: you bleed too. Breath on a body: a steady trickle, not a fountain.
- [ ] Starving or a hard landing costs health without blood.
- [ ] Too big, too small, too many, too dark? Numbers: `PIXEL` (0.14 m) and `LIFETIME` in `src/combat/blood_spatter.gd`; piece count in `src/combat/blood_rules.gd`.
- [ ] Multiplayer: a client sees the blood of hits near it.

Also found 2026-11-16 (not changed yet, owner to choose): a wild earth adult kills a plain fire adult in ~5 s; a rock spit already in the air lands together with its first bite (30 + 45 in 0.02 s), which reads as a one-hit kill.

## Zoom climb play-test checklist (owner, 2026-11-16): passed

Owner play-tested 2026-11-16: "working great".

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`. Climb high with Space, then dive (look down with W, or stoop with middle mouse), then look up with W held.

- [x] Pulling up out of a fast dive keeps speed for a good while and wins back much of the height (unit test: a stoop from 75 m/s regains ~84 m, was ~55 m; ~45 m/s two seconds into the climb, was ~32).
- [ ] It still slows down and stalls if you hold the nose up; dive-and-climb never gains height overall.
- [ ] Upgrades (U) → Sleek Wings: each rank −12 % zoom drag (rank 5: ~97 m regained). Worth a point?
- [ ] Too much, too little? The number is `zoom_drag` (0.3) in `src/dragon/dragon_def.gd`; per rank `zoom` in `content/upgrades/sleek_wings.tres`.

## Phase 14 play-test checklist (owner): home marker and hunt sense

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `nest spot`, hold N to build.

- [ ] Fly 200 m or more from your nest: a small pale diamond sits on the nest with the distance under it. Turn away: it moves to the screen's edge as a small arrow pointing the way (at the bottom when the nest is behind you). Within 30 m it fades out. Subtle enough? Easy enough to follow?
- [ ] As a hatchling or juvenile with no nest of your own, the marker shows the species' nest (your mother's).
- [ ] Options → General → Home marker: Off hides it.
- [ ] Press H: for 6 s the animals within 70 m turn amber and can be seen through hills and trees, each with a small chevron over it; wild dragons turn red. Your mate, young and mother do not. "Hunting" and a bar under the XP bar; then "Hunt sense in 20 s". A press in that time says your senses need rest.
- [ ] Upgrades (U) → Keen senses: each rank +20 % time and reach (rank 5: 12 s, 140 m).
- [ ] Kill an animal that glowed (within 2 minutes after the sense): the XP line says "hunted a …" and gives twice the XP of a plain kill.
- [ ] Too bright, too dim, too long, too short, rest too long? Say which number.

## Phase 13 play-test checklist, part 7 (owner): release builds

Build with `tools/export.sh` (once before: `tools/setup.sh --templates`, 1.3 GB). The folders and archives are in `build/0.13.0/`.

- [ ] Linux: unpack `DragonLife-0.13.0-linux-x86_64.tar.gz` somewhere outside the project, run `./DragonLife.x86_64`: the start menu, a new game, sound and music, saving and loading.
- [ ] Windows: copy `DragonLife-0.13.0-windows-x86_64.zip` to a Windows PC, unpack, run `DragonLife.exe` (Windows may warn about an unknown publisher: "More info" → "Run anyway"). Same checks.
- [ ] Host on Windows (New game, Players: "Host: others may join"), join from Linux (Join a game, the PC's address; UDP 24555 open in Windows' firewall). See each other, fight, dig.
- [ ] Dedicated server from the release folder: `./server.sh --seed=5` (or `server.bat --seed=5` on Windows); join it; `players` lists you; `quit` + Enter saves and stops; start it again and the world is the same.
- [ ] The README in each folder: clear enough for someone who has never seen the game?

## Phase 13 play-test checklist, part 6 (owner): balance

`balance` in the console prints the numbers of one life (`balance mother`, `balance levels`, … and a species).

- [ ] A new life (`tools/run.sh -- --seed=1 --nosave`, from the egg): the mother's first meal comes soon after hatching; later she flies out only when you are getting hungry (about every 7 minutes as a hatchling), and you never run out of food in the nest while she is about.
- [ ] Level 2 comes some 20 minutes after hatching ("grew into a …" also gives XP at each stage).
- [ ] As a juvenile, a wild adult is clearly too strong (flee); as an adult, a wild adolescent is beaten.
- [ ] Anything that feels too slow, too fast, too much or too little: say which number (the table names them).

## Phase 13 play-test checklist, part 5 (owner): performance

Play normally (`tools/run.sh -- --seed=1 --start=juvenile`); `perf` in the console shows where the time went since `perf reset` (ms per second of 1000), plus fps and draw calls.

- [ ] The game feels smooth at the nest with the mother and animals about, and in fast flight (a hitch now and then while flying fast over new land is the terrain arriving).
- [ ] Animals near you move as smoothly as before (they now think and step 10 times a second instead of 20; they are drawn in between). Deer fleeing, wolves chasing: no stutter, no sliding through slopes?
- [ ] The game starts a little faster (sounds are baked side by side: ~0.8 s instead of ~1 s).

## Phase 13 play-test checklist, part 4 (owner): music

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `music` in the console says what the music is doing; `music play` begins a piece now, `music stop` ends it, `music mood day|night|danger|auto` forces a mood.

- [ ] The game starts quiet; after ~8 s a slow piece: a low drone, soft pad chords and a plucked tune. Pleasant, or does it grate? Too loud against the effects?
- [ ] A piece lasts 1–2 minutes, then quiet for 1–2½ minutes. Too often, too rare?
- [ ] `time 0`: night music, slower, a bell instead of the pluck, in a minor key.
- [ ] `hurt 20` (or get near a wild dragon, `wild`, until it growls): the danger music starts at once, faster with a low pulse; it ends ~8 s after the danger passes (12 s after the last hurt or growl). Low health (`setvital health 15`) keeps it going.
- [ ] Options → Sound: the Music slider changes the music (and nothing else); 0 mutes it.

## Phase 13 play-test checklist, part 3 (owner): ambience

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `ambience` in the console says what is heard where you are; `ambience <id>` plays a call 12 m away; `ambience busy 5` makes wildlife call five times as often.

- [ ] Stand in a forest by day: a soft wind, birds now and then from round about (warbles, chirps, a crow). Too often, too loud, too samey?
- [ ] `time 0`: crickets and an owl instead. Dawn and dusk mix both. Swamp at night: frogs. Desert by day: cicadas. Snow and volcanoes: nearly only wind.
- [ ] Fly fast and high: the wind rises and rushes higher; it settles when you land. Does it grate on long flights?
- [ ] Walk to the shore and swim: the surf grows as you near the sea or a lake, gone well inland or high above.
- [ ] Dig into a hillside or find a cave: wind, surf and birds fade; your steps, wings and bites echo (changed 2026-11-16: no hum or drips); deep in, nothing from outside is heard (a deer or another dragon out on the surface), but an animal or dragon in the cave with you is.
- [ ] Options → Sound: Effects changes the ambience too.

## Phase 13 play-test checklist, part 2 (owner): the world's sounds

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `sound` lists every sound; `sound <id>` plays one at the dragon.

- [ ] Bite or claw an animal: a thud and its cry (a deer bleats, a boar grunts, a wolf yelps, a rabbit squeaks); killed, a last, lower cry. Too often, too loud?
- [ ] Breathe (Q held, fire/ice/water dragons): a roar, a hiss, a gush, steady while held? Rock spit (earth): a thump when it leaves, a crash where it lands.
- [ ] Get near a wild dragon (`wild`): it growls while it warns. Hit by it, or hit another dragon: a thud, and (others') grunts.
- [ ] As a hatchling (`--start=hatchling`): the mother calls when she puts food in the nest.
- [ ] `young cold` at your nest with an egg: a falling three-note warning. `xp add` to a new level: a rising chime. Building a nest: a rustle and two notes.
- [ ] Menus: every button clicks (quietly). Options → Sound: Effects changes all of these.
- [ ] Host + join: the other player hears your fights and growls near them, not from far away.

## Phase 13 play-test checklist, part 1 (owner): the dragon's sounds

Start a game with the sound on (`tools/run.sh -- --seed=1 --start=adult`, or New game). `sound` in the console lists the sounds; `sound <id>` plays one at the dragon.

- [ ] Walk and run: footfalls in step with the feet, louder running? Too loud, too quiet, too samey?
- [ ] Take off and flap: one whoosh per down-stroke; gliding silent? Dive and land: a thud (and a grunt if it hurt)?
- [ ] Into water: a splash, then paddling strokes while swimming.
- [ ] Dig (E), eat or drink (F), bite, claw, display (R): crunch, chomp, snap, swipe, a call. Do any grate after a minute?
- [ ] `hurt 20`: a grunt; `kill`: a groan. As an egg (`--start=egg`), rocking knocks.
- [ ] A hatchling (`grow`/`age`) sounds higher than an adult; another player's dragon (host + join) is heard too.
- [ ] Options → Sound: the Effects slider changes all of these; Master mutes them.

## Phase 12 play-test checklist, part 5 (owner): keys and the whole way

Screenshot: `out/menu_flow_controls.png` (`tools/screenshot.sh menu_flow`; also `game`, `loaded`). The keys are kept in `options.cfg`, section `[keys]` (only the changed ones).

- [ ] The whole way: `tools/run.sh` → New game → play a little → Esc → Main menu → Load game → Play: the same dragon where you left it → Esc → Main menu → Load game → Delete → it is gone.
- [ ] Options → Controls: click Dig, press G: Dig shows G. Click Eat and press G: Eat gets G and Dig gets Eat's old F (the line under says so). Esc while it says "Press a key…" cancels (and does not close Options).
- [ ] Rebind *Take off / flap* to a mouse button or another key and Apply: does the dragon take off with it, and does the free camera (F3) rise with it?
- [ ] After Apply the keys work in the game at once and stay after quitting; Back without Apply keeps the old ones; *Reset to defaults* + Apply brings back W A S D etc.
- [ ] Do the upgrade screen's "U or Esc to close" and the level-up line show your key for Upgrades?
- [ ] Is anything missing from the list you would like to rebind? Are the names clear?

## Phase 12 play-test checklist, part 4 (owner): options

Screenshots: `out/options_{start,pause}.png` (`tools/screenshot.sh options`). The options are kept in `~/.local/share/godot/app_userdata/DragonLife/options.cfg`.

- [ ] Start menu → Options: change things, Back: nothing changed (open it again). Change them and Apply: they stay after quitting and starting again.
- [ ] Window: Fullscreen, Borderless and back to Windowed; a window size. Does the window do the right thing on your screen?
- [ ] Vsync off: does the game feel smoother or show tearing? (There is no frame-rate display yet.)
- [ ] View distance 50 % and 150 %, quality Low and High in a game (Esc → Options → Apply): does the land in the distance and the frame rate change as you would expect? Is High worth it on your machine?
- [ ] Your name: New game and Join start with it.
- [ ] Autosave Off: no "Saved" line any more; 5 minutes: one every 5 minutes. (There is no sound yet, so the volume sliders do nothing you can hear.)

## Phase 12 play-test checklist, part 3 (owner): the pause menu

Screenshots: `out/pause_menu_{open,hosted}.png` (`tools/screenshot.sh pause_menu`).

- [ ] In a game, Esc opens the menu; the game is paused (the time menu at the top right says Paused); Esc or Resume closes it and you steer again. Esc still closes the upgrade screen (U) and the console first.
- [ ] Save: the line under the buttons says "Saved just now"; reopened a few minutes later it says how long ago.
- [ ] Every minute a quiet "Saved" shows at the bottom right for a moment. Is it too much, or easy to miss?
- [ ] Main menu brings you to the start menu; Load the world: you are where you left. Quit game closes the game; loading it again you are where you left.
- [ ] Hosting (or joined to a friend): the menu says the game runs on, and your dragon stands still while it is open. A joined player has *Leave game* and a greyed *Save*.

## Phase 12 play-test checklist, part 2 (owner): host and join from the menu

Two machines on one network if you can (or two windows on one: `tools/run.sh` twice). Screenshots: `out/menu_join_{connecting,unreachable,host,server_gone}.png` (`tools/screenshot.sh menu_join`).

- [ ] New game with Players "Host: others may join" (port empty = 24555; allow UDP 24555 through a firewall). On the other machine: Join a game, the host's address, a name and a dragon; Join shows "Joining …" and then you are in the host's world.
- [ ] Load game with Host chosen above the list: the friend can join your saved world.
- [ ] Join an address where nothing runs: after about 10 s you are back at the menu with "Could not reach …"; Cancel on the Joining page goes back at once.
- [ ] While joined, the host quits (closes the window): the joined player is back at the menu with "The server closed the connection".
- [ ] A dedicated server (`tools/server.sh`), type `quit` + Enter: it saves and ends at once (it used to wait for another Enter); joined players come back to the menu.

## Phase 12 play-test checklist, part 1 (owner): the start menu

`tools/run.sh` (no arguments) now opens the start menu; anything on the command line (`-- --start=adult`, `--host`, `--save=…`) still starts at once. Screenshots: `out/start_menu_{main,new_game,load}.png` (`tools/screenshot.sh start_menu`).

- [ ] New game: give a world name, a seed (try a word: the same word gives the same world), your name, a dragon, Egg or Adult, Survival or Creative, a difficulty; Start. Are you that dragon in that world (`difficulty` in the console)?
- [ ] Quit (close the window), run `tools/run.sh` again, Load game: your world is listed (dragon, age, when saved); Play brings you back as the same dragon where you left.
- [ ] Delete a save: it asks first, then it is gone from the list (and from `~/.local/share/godot/app_userdata/DragonLife/saves`).
- [ ] Is the menu readable and in the right place at your window size?

## Phase 11 play-test checklist, part 4 (owner): a levelled line and balance

`tools/run.sh -- --start=adult` and play a while; or see `tools/run_scenario.sh bloodline` and the multiplayer test.

- [ ] Hunting now gives twice the XP it did (a deer 40, a rabbit about 1): a dragon that hunts should be about level 5 when grown (day 9), a quiet one level 3. Does a grown dragon reach level 10 at a fair pace (~4 hours of play)?
- [ ] `xp set 1700`, buy something with U, have a young (Phase 10 part 6), then `kill`: you live on as the young with a quarter of the XP (`xp` says 425) and no upgrades: spend the points again.
- [ ] With a friend (`--host` / `--connect`): the client's XP bar moves, a level line appears, and U buys on the client (health bar grows).

## Phase 11 play-test checklist, part 3 (owner): the upgrade screen

`tools/run.sh -- --start=adult`, console `xp set 1700` (level 10, 9 points). Screenshots: `out/upgrade_screen_{level1,open,spent}.png` (`tools/screenshot.sh upgrade_screen`).

- [ ] **U** opens the panel in the middle; the mouse is free, the game runs on; U or Esc closes it and the mouse is caught again.
- [ ] Each row: name, description, rank pips, cost, "now → next" (e.g. "Health 110 → 120"); Buy works and the pips, points and numbers change at once.
- [ ] With no points every Buy is greyed (hover: why). Readable? Too big or small on your screen?
- [ ] Reaching a level says "press U to spend it".

## Phase 11 play-test checklist, part 2 (owner): upgrades

`tools/run.sh -- --start=adult`, then in the console: `xp set 1700` (level 10, 9 points), `upgrade` (list), `upgrade <id>` to buy a rank (or use the screen, part 3), `upgrade reset` to take them all back, `dragon` to see the numbers.

- [ ] `upgrade tough_hide`: the health bar's maximum grows 10 % a rank and the bar keeps its share.
- [ ] `upgrade strong_claws` a few times, then bite a deer or `npc earth adult 4.5`: animals die in fewer bites.
- [ ] `upgrade digger` to rank 5: digging feels faster? (+15 % a rank.)
- [ ] `upgrade inner_fire`: the breath burns harder. `upgrade lean_body`: food and water last longer.
- [ ] `upgrade endurance`: longer flights before you run out of stamina.
- [ ] Buying without points, or past rank 5, says why. Quit and load: the ranks are kept. A new egg (`egg`) has none.
- [ ] Are the per-rank amounts worth a point each? Any upgrade you'd never buy?

## Phase 11 play-test checklist, part 1 (owner): experience

`tools/run.sh -- --start=adult` (or a new game from the egg to see day XP from the start). Console: `xp`, `xp add <n>`, `xp set <n>`, `setting xp_gain <ratio>`.

- [ ] A thin green bar with "Level 1" sits under the vitals bars (none while an egg).
- [ ] Eating fills it a little (0.25 XP per food point); a kill gives a step (a deer 40 XP, a rabbit about 1; 20 before task 4's tuning); `xp` shows the numbers.
- [ ] Each new in-game day of age gives 20 XP (a day is 20 real minutes; the time menu's x8 speeds it up).
- [ ] Reaching a level shows "Level n! You have 1 new upgrade point." at the top left (nothing to spend it on until task 2).
- [ ] Does the pace feel right: about level 5 when grown up (day 9)? Too fast or slow?
- [ ] Quit and load: the level is kept. Die with no young: back to level 1. Live on as your young: a quarter of the XP is kept.

## Phase 10 play-test checklist, part 7 (owner): pairs of players and a family

Two games on one machine: `tools/run.sh -- --host --start=adult --dragon=fire` and `tools/run.sh -- --connect=127.0.0.1 --start=adult --dragon=fire` (give each a name with `--name=…` if they would share one). The console works on the host only: `nest spot`, `nest build`, `nest pair <player>`, `nest leave`, `young …`, `bloodline`, `kill`, `teleport`/`tp` to bring the two together. Single player: `tools/run_scenario.sh family`.

- [ ] Host builds a nest; the client walks within 10 m of the host near it. Host displays (R): the client's HUD says "Host displays to you. Display back (R) to pair with it." The client displays within 8 s: both are told "You and … are a pair! The nest is yours together." The tap report at the nest says "You share it with …" for each.
- [ ] Either of you holds the nest key at the nest to lay; the egg stays warm while either of you is within 4 m, and goes cold when both are away. You cannot hurt each other (even with PvP on), nor the eggs.
- [ ] When an egg hatches both are told; the hatchling eats what either of you brings (fire: lizard meat). A juvenile follows whichever of you is nearer.
- [ ] One of you dies with a young one in the nest: it lives on as the oldest ("… still keeps the nest: it must feed you."). The other must feed it.
- [ ] One of you dies with no young: "Your nest stays with …"; the nest is the other's alone.
- [ ] Single player, with a mate: live on as your hatchling (`kill`), then `grow adult`: "You are grown: your parent leaves the nest. It is yours now; court a mate of your own." Is that the right end for the mate?
- [ ] Balance (`tools/test.sh -gselect=test_family_balance.gd` prints the table): an egg left alone in a full fire nest keeps warm about 75 real seconds, in a poor one 25; a parent warms it to full in about 12 real seconds. A hatchling wants about 2 pieces of meat a game day (20 real minutes), a juvenile 3. Raising a hatchling until it leaves takes about 100 real minutes. Do these feel right?
- [ ] The whole phase: build a valid nest, court, raise a hatchling, die and continue as it.

## Phase 10 play-test checklist, part 6 (owner): bloodline

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try quitting while dead). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate settle`, `young lay`, `young age <days> [id]`, `bloodline` (your generation and who you would live on as), `kill`. Scenario: `tools/run_scenario.sh bloodline`.

- [ ] With a hatchling (or an egg) in your nest, `kill` (or die any way): after the countdown you are the oldest of them, where it was, with its age, health and hunger. The HUD: "You live on as your young hatchling: generation 2." and "Your mate still guards the nest and feeds you." The hatchling you were is gone; the other eggs and young stay.
- [ ] As a young one in your nest: the mate brings food for you too, and sits on the eggs (you do not warm them); the species' mother does not come. Juvenile brothers and sisters do not follow you.
- [ ] Die with no young: "You left no young. You start again as …", "Your line ended after N generations.", "Your nest is given up." The nest is gone and the mate with it.
- [ ] Die, quit before the countdown ends, load again: you start as your young (or, with none, as a new life and without the nest), and `bloodline` shows the generation kept across the reload.
- [ ] Does living on feel right? Should the line end some other way (e.g. keep the nest for a new egg)?

## Phase 10 play-test checklist, part 5 (owner): eggs and young

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try reloading; also `ice`, `earth`, `water`). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate settle`, then `young` (your eggs and young), `young age <days>` (0.1 hatches, 2 a juvenile, 5 grown), `young hungry`, `young cold`, `young lay`, `mate fetch`. Pictures: `tools/screenshot.sh brood` → `out/brood_eggs.png`, `out/brood_hatchling.png`.

- [ ] Without a mate, holding N at your nest says you need one. With a mate, holding N in the nest lays an egg ("You lay an egg (1 of 2 in this clutch)") and costs a quarter of your food; a second egg the same day; a third is refused ("Your next clutch is due on day …"). Tapping N at the nest lists the eggs.
- [ ] Your claws, teeth and breath do not hurt your eggs; a fire breath on a fire egg warms it.
- [ ] Walk away from the nest: the mate goes and stands on the eggs. Send it for food (`mate fetch`) and stay away: after a while "Your egg is getting cold!", and later "Your egg went cold and died." (an ice egg keeps about three times as long as a fire egg). Come back in time and it warms again.
- [ ] An egg hatches about two minutes after it was laid ("An egg hatched!…"). The hatchling stays in the nest, wanders a little, and when hungry eats the meat your mate brings; it leaves other food alone. Kill its prey (lizard for fire) and drop it in the nest: it eats that too. Unfed for long it starves.
- [ ] As a juvenile (`young age 2`) it follows you about within 60 m, flying when you fly, and goes home when you leave it behind.
- [ ] Quit and load again: the eggs and young are back with their age. Fly over 900 m away and back: they are there again (nothing happened to them meanwhile).
- [ ] While the nest holds eggs or young, building a nest elsewhere is refused.
- [ ] Grown (`young age 5`) it leaves: "Your young fire dragon is grown and leaves the nest (1 raised)", and flies off. The nest report counts it.

## Phase 10 play-test checklist, part 4 (owner): the mate

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try reloading; also `earth`, `water`, `ice`). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate` (what your mate is doing), `mate settle` (the follower settles now), `mate fetch` (it fetches food now), `npc earth` (a still stranger). Picture: `tools/screenshot.sh mate` → `out/mate_guard.png`.

- [ ] Win a wild dragon (task 3), fly home: when it comes within 20 m of your nest it settles: "Your mate settles at your nest and guards it." It walks to a spot beside the nest and stands guard, looking about. The nest report (tap N at the nest) ends with "Your mate guards it."
- [ ] It drives off animals near the nest and fights any other dragon that comes within 25 m (also a friend's), and one that strikes it. It never minds you, and your claws and teeth do nothing to it.
- [ ] `mate fetch`: it flies out of sight and comes back with food, which it lays in the nest. (It feeds young from task 5 on; until then it only fetches when asked.)
- [ ] Wild dragons of your species take no notice of your displays: "You have a mate already."
- [ ] Quit and load again: the mate is back at the nest with the health it had. Fly over 900 m away and back: it is there again.
- [ ] Build a new nest: the mate goes to it.
- [ ] Let it be killed (`wild fierce`, a wild dragon near the nest, or strike it as another player): "Your mate was killed. You may court again." A display now courts again.

## Phase 10 play-test checklist, part 3 (owner): courting a wild dragon

Run `tools/run.sh -- --nosave --start=adult --dragon=fire` (also `earth`, `water`, `ice`). New key: **R** (display). Console: `wild fire` (a wild fire adult with its lair where you stand; step 30 m away), `wild go` (to the nearest real lair), `court` (how the wild dragons of your species near you take you), `court display`, `court interest 0.9`, `court accept`, `nest spot`, `nest build`, `nest give …`. Pictures: `tools/screenshot.sh courtship_wild` → `out/courtship_wild_display.png`, `_follow.png`.

- [ ] Press R on the ground: your dragon rears up, spreads its wings high and calls (jaw open) for 1.6 s, standing still; it costs 12 stamina. Does it read as a display? Too long, too short?
- [ ] A wild adult of your species warns you (faces you, snaps). Press R before it attacks: it stops snapping and watches you from 15 m, and answers each display with its own. The HUD: "It watches you display: interest 8 %."
- [ ] Without a nest: "It will go no further: you have no nest." at 50 %.
- [ ] Build a nest, fill it (`nest give dry_grass 9`, `nest give horn 2`, `nest give stick 2` for fire), come back: it watches you at once (no new warning) and your displays count more. About 9 displays with a full nest; with a bare nest you need gifts too. Too many, too few?
- [ ] Gifts: drop (let go of Mouth 1) within 5 m in front of its mouth: a horn of another species is worth most, its favourite food (fire: lizard meat) next, a claw, a scale; its own kind's parts half; a stick or grass nothing ("takes no notice"). Is "in front of its mouth" easy to hit?
- [ ] At 100 %: "The wild fire dragon accepts you! It follows you home." It keeps 7 m behind you, flying when you fly. It does nothing at the nest yet (task 4).
- [ ] Strike it while it watches you: all interest is gone and it fights you.
- [ ] Walk off: after 10 s it goes home; the interest falls slowly (5 % an in-game hour).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two --start=adult`): the client's display is seen on the host and courts a wild dragon there.

## Phase 10 play-test checklist, part 2 (owner): nest materials

Run `tools/run.sh -- --nosave --start=adult --dragon=fire` (also `earth`, `water`, `ice`), `nest spot`, hold N to build. Console: `nest status` (what your nest holds and wants), `nest give <material> [n]`, `thing dry_grass` / `thing stick` (one at your mouth), `part horn` (a horn). Pictures: `tools/screenshot.sh nest_materials` → `out/nest_materials_bare.png`, `_full.png`.

- [ ] Tap N at your nest: "Your nest: place …, comfort 0 %, quality 50 %" and a line per material ("Dry grass 0 / 6"). Readable? Is half the worth for a bare nest right?
- [ ] Strike a dry bush (desert), a bush or reeds with the claw (right mouse): a bundle of dry grass falls in front of you. A dead tree gives sticks (4), other trees one. Is the claw the right way to gather? Can you see which plants give something?
- [ ] Bite to carry it home, let go inside the ring: "The nest takes the dry grass: comfort …", the bundle is gone and lies in the bed. Outside the ring (3.6 m from the middle) it stays on the ground.
- [ ] A part your nest does not want (a scale in a fire nest): "This nest wants no more scale." and it stays.
- [ ] The wishes: fire dry grass 6, horn 2, stick 2; water dry grass 8, scale 2, stick 2; ice stick 4, scale 4; earth dry grass 6, stick 4, claw 2. Too much carrying, too little? Horns need a dead dragon (`wild` or `dragoncorpse`).
- [ ] With everything (`nest give dry_grass 9`, …): the bed is heaped, sticks lie on the ring, horns stand round it, claws lie on it, scales in the bed. Does it look furnished? (Comfort does nothing yet; courtship and eggs use it from task 3.)
- [ ] Quit and start again without `--nosave`: the nest keeps its materials; loose sticks and grass lie where they were.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client knocks grass off a bush, carries it to its nest and both see the nest take it.

## Time menu play-test checklist (owner request, between Phase 10 tasks 1 and 2)

Run `tools/run.sh` (or `-- --save=playtest-2026-11-14`). Top right: the day and hour, and five buttons: play, pause, x2, x4, x8 (the current one is orange). Keys: P pauses / plays again, `]` faster, `[` slower. Press Esc first to free the mouse for clicking. Console: `speed`, `speed 4`, `speed pause`. Pictures: `tools/screenshot.sh time_menu` → `out/time_menu_menu.png`, `_paused.png`.

- [ ] x8: the sun moves, the egg's "Hatching in" counts down 8 times as fast, the mother brings food more often. Your food and water drain at the normal rate (only in-game time is sped up, not movement or vitals). Is that what you wanted, or should hunger speed up too?
- [ ] Pause: everything stops (the dragon, animals, the clock) and the mouse is free; play or P goes on.
- [ ] Host or join a game: only the clock shows, no buttons.

Also fixed: "ObjectDB instances were leaked at exit" on quitting. Every mother and wild dragon stayed in memory (also when removed during play) because its NPC's `on_death` callback held it; it is now bound to a key. The warning should no longer appear when you quit.

## Phase 10 play-test checklist, part 1 (owner): building a nest

Run `tools/run.sh -- --nosave --start=adult --dragon=earth` (also `fire`, `water`, `ice`). New key: **N**. Tap it: the top left of the screen shows what the spot you stand on is like as a nesting place for your species (8 s). Hold it 1.5 s: you build a nest there if the spot is good enough (50 %). Console: `nest check` (the same report, with the measured numbers; `nest check water` for another species), `nest spot` (moves you to the nearest place that suits your species; for earth and ice it digs a hollow for you), `nest spot 100` (one at least 100 m away), `nest build`, `nest list`, `nest remove`. Pictures: `tools/screenshot.sh nest_build` → `out/nest_build_report.png`, `_built.png`.

- [ ] Earth, on open forest or plains ground, tap N: "Shelter: too open", "Depth: not deep enough", "Not good enough". Is the report readable and in a good place on the screen? Do you understand what to do?
- [ ] Dig yourself a home (hold E, look down): an earth dragon needs to be 3 m down and 60 % enclosed (a pit about 7 m wide and 6 m or more deep, or a tunnel with a chamber). Tap N as you go: the percentages rise. Is it too much digging, too little? (`nest spot` shows a hollow that is good enough: 9 m deep.)
- [ ] Hold N in the hollow: "You built a nest here", and the nest (the same ring of sticks and stones as your species' nest) lies on the floor. Is 1.5 s of holding right? Should building take time, or cost something?
- [ ] Build a second nest elsewhere: the first disappears ("Your old nest is given up"). One nest a player: right?
- [ ] The other species (`--dragon=fire`: hot open land in the desert or volcanic land; `water`: within 30 m of water on the coast or in a swamp, not underground; `ice`: in the snow, 45 % enclosed, e.g. a cleft, a cave mouth or a dug hollow). `nest spot` takes you to one. Are the four different enough? Is any too easy (fire and water need no digging) or too hard?
- [ ] As a juvenile (`grow juvenile`): "Too young to build a nest". Within 25 m of your species' nest or another player's nest: "Too close".
- [ ] Quit and start again without `--nosave` (a throw-away save: `-- --save=nesttest --start=adult --dragon=earth`): the nest is still there.
- [ ] The nest does nothing yet (you still start again as an egg in the species' nest when you die). Materials, a mate, eggs and living on as your offspring come in the next tasks.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client taps and holds N the same way; each sees the other's nest.
- [ ] An older problem fixed on the way: dig a hole, fly about 350 m away and come back. Before, you could be stuck unable to move beside your hole; now you should never be. If you ever stand frozen after flying back to a dug place, tell me.

## Phase 9 play-test checklist, part 7 (owner): chased and fighting

The phase's play-test: **get chased as a juvenile; win a fight as an adult.** Console: `wild earth` makes a wild adult whose lair is where you stand (`wild fire adolescent` for another species and age); `wild` shows what each does; `npc` shows health. Pictures: `tools/screenshot.sh chased` → `out/chased_chase_earth.png`, `_chase_fire.png`; `tools/screenshot.sh fight` → `out/fight_fight.png`, `_won.png`.

- [ ] Chased: `tools/run.sh -- --nosave --start=juvenile`, type `wild fire`, walk or fly 100 m off and come back into its sight (120 m). It attacks at once. Fly away and keep flying (flap up, glide, flap again; your stamina lasts 10 s of flapping): it follows a little slower than you glide and gives up 576 m from its lair, about 40 s. Is that a chase? Too easy, too long?
- [ ] Land, turn back or fly at a hillside while chased: it catches you and you die in a few seconds. Fair?
- [ ] On the ground within 30 m of a wild earth adult a juvenile dies of the first rock (45 damage, your health is 45). In the air it does not spit rocks at you. Is the rock too much against the small?
- [ ] Fight: `tools/run.sh -- --nosave --start=adult`, `wild ice adolescent`, walk 25 m off. It warns you (it no longer flees from an adult). Attack it: it fights back with claw, teeth and frost; four hits kill it and cost you about a quarter of your health. Is that a fight or a slaughter?
- [ ] `wild fire` (an equal): strike first and keep striking (left and right mouse in turn): you win in about 4 s with half your health; it flees at 30 % health and usually dies of your last hits. Stand still instead: its strikes come 1.2 s apart and kill you in about 5 s, sooner with its fire. Can you win without knowing the numbers? Should an equal be this beatable?
- [ ] `wild earth` (130 health, 7 hits): it flees after 5 and flies off; you cannot follow fast enough on foot. Chase it by air: can you finish it? Should you be able to?
- [ ] Eat from the body (hold F) and take a horn (left mouse at its head).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client is warned, attacked and hurt by the wild dragon like the host; both can fight it together (not tested: it minds one of you at a time).

## Phase 9 play-test checklist, part 6 (owner): dragon parts

Run `tools/run.sh -- --nosave --start=adult`. Console: `dragoncorpse earth` puts a dead earth dragon in front of you (`dragoncorpse ice 0.5` a small one); `parts` shows what the nearest body still holds, what you carry and how many you tore off; `part horn` (or `claw`, `scale`, then a species and a size) puts a loose part at your mouth. Pictures: `tools/screenshot.sh dragon_parts` → `out/dragon_parts_whole.png`, `_horn.png`, `_stripped.png`, `_closeup.png` (a whole and a stripped body from above), `_loose.png` (scale, claw, horn on the ground).

- [ ] Stand at the dead dragon's head and bite (hold left mouse): a horn comes off into your mouth and the body has one horn less. Let go: it lies on the ground. Is one bite per part too easy? Should tearing take time or stamina?
- [ ] At the feet you get claws (four), at the middle of the body scales (six, each leaves a dark red patch on the flank). Can you tell where to stand for which part? When a kind is gone you get the next nearest.
- [ ] A dropped part beside the body is picked up by the next bite, before anything else is torn off: to take a second part you must step away from the first (2.5 m) or carry it off. Annoying?
- [ ] The parts are life-size (a horn about half a metre) and have no name on screen. Can you find a dropped one in grass? Do they need a glint, a label or a place on the HUD?
- [ ] Carry a part while flying: it weighs nothing to speak of (6, 2 and 1 kg). Right?
- [ ] Hold F at a loose part: nothing is eaten. Parts never rot; a body rots after 15 minutes and takes the parts still on it with it, and so does a body eaten up. Should horns be left behind when the body goes?
- [ ] Every dragon now has a claw on each foot. Do they look right on the living ones (walking, in flight)?
- [ ] Kill a wild dragon (`wild earth`, `creative on`) and strip it. `dragoncorpse ice 0.5`: a small body gives small, lighter parts; stripped, it can be carried off whole.
- [ ] Quit and start again without `--nosave`: the body has the parts it had, loose parts lie where they lay.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the other player sees the horn in your mouth, the part you drop, and the body without it; both can strip the same body.

## Phase 9 play-test checklist, part 5 (owner): dangers at the nest

Run `tools/run.sh -- --nosave` (you are an egg in your nest; your mother flies in within 20 s). Console: `mother off` sends her away (`mother on` brings one back), `spawn wolf 1 15` puts a wolf 15 m in front of you, `npc ice juvenile 20` a still dragon of another species 20 m in front of you (`npc ice adult 30`, `npc clear`), `mother` shows what she does (fights, bites, the dragon she is at), `timescale 30` hatches the egg in 4 s. Pictures: `tools/screenshot.sh nest_danger` → `out/nest_danger_broken.png`, `_fight.png`.

- [ ] `mother off`, then `spawn wolf 1 15`: the wolf runs up and bites the egg; four bites (under 5 s) kill it. The egg is gone, pieces of shell lie in the nest (90 s), "You died", and 5 s later you are a new egg beside them. Do the pieces read as a broken egg? Is dying as an egg, with nothing you can do, acceptable (it only happens without a mother)?
- [ ] `spawn deer 2 10` as an egg: the deer are not afraid of you.
- [ ] `mother on`, wait until she stands at the nest, `spawn wolf 1 20`: she runs at it and it flees or is clawed; the egg lives. Does the nest feel guarded? With several wolves (`spawn wolf 3 20`)?
- [ ] `npc ice juvenile 20`: she goes for it at once and kills it in a few seconds (claw, bite, her breath or rocks). `npc ice adult 30`: the same against an adult, no warning. Right that she never warns? Is 40 m round the nest the right range?
- [ ] `npc ice adult 60`: she leaves it alone (beyond 40 m).
- [ ] Hatch (`timescale 30`, then `timescale 1`) and walk about: she never turns on you. A strange dragon standing near you is still attacked; her claw and breath do not hurt you.
- [ ] Two windows with different species (`tools/run.sh -- --host --nosave` and `-- --connect=127.0.0.1 --name=Two --dragon=ice`; grow the visitor with `timescale 120` on the host until it flies): the visitor that comes within 40 m of the host's nest is attacked by the host's mother, and she follows it to 80 m; a visitor that strikes her from further off is chased as long as it keeps hurting her. She fights to the death (hers leaves the nest orphaned for a day). Too fierce for friends who play different species together?
- [ ] As a juvenile at your nest, with a wild adult about (`wild earth` 100 m from the nest): it leaves you and your mother alone. `grow adult` at the nest: now it warns and attacks you there (the nest shelters only the young).

## Phase 9 play-test checklist, part 4 (owner): aggression by size

Run `tools/run.sh -- --nosave --start=adult`. Console: `wild earth` makes a wild adult whose lair is where you stand (walk 30 m off first, or it starts on top of you); `wild fire juvenile`, `wild ice adolescent` for other species and ages; `grow juvenile` makes you small; `npc fire juvenile 40` puts a still dragon 40 m in front of you for it to attack; `wild` shows what each does (warnings, attacks, flights, whom it minds); `wild calm` makes them all take no notice of dragons, `wild fierce` ends that; `creative on` keeps you alive. Pictures: `tools/screenshot.sh wild_aggression` → `out/wild_aggression_warning.png`, `_attack.png`, `_fleeing.png`.

- [ ] As an adult, come within ~120 m of a wild adult inside its territory: it walks or flies up to 15 m from you, faces you and snaps its jaws. Can you tell it is a warning? (No sound or HUD sign yet.) Leave its territory (384 m from the lair) or get out of its sight: it goes home.
- [ ] Stay 10 s: it attacks: runs in, claw and bite in turn (1.2 s apart since task 7), fire, frost or water breath in reach, an earth dragon spits rocks from up to 30 m (2.5 s apart, 45 each). Too deadly, too tame? Can you win as an adult (`npc` and `wild` show its health)?
- [ ] Hit it first: it attacks at once, no warning. At 30 % health it flees (flies to the far side of its territory); after ~10 s unhurt it heals slowly.
- [ ] `grow juvenile`, then go near a wild adult: it attacks at once. Fly away: can you get away? It gives up 576 m from its lair, or when you are 200 m ahead of it.
- [ ] As an adult, go near a wild juvenile (`wild ice juvenile`): it flees from you, and comes back when you are gone (since task 7 an adolescent stands up to you instead: it warns, then attacks). Chase it: is it catchable? Should it be?
- [ ] `npc fire juvenile 40` near a wild adult: the wild one kills it. Two wild dragons (`wild earth`, walk 60 m, `wild fire adolescent`): the smaller flees or they fight.
- [ ] At your own species' nest (within 60 m) wild dragons leave you alone unless you struck them; since task 5 only while you are young (egg, hatchling, juvenile).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the warning, the attack, the wild dragon's breath or rocks, and is hurt by them.

## Phase 9 play-test checklist, part 3 (owner): hunting, eating, drinking

Run `tools/run.sh -- --nosave --start=adult`. Console: `wild earth` makes a wild dragon whose lair is where you stand (or `wild go` to the nearest real one); `spawn deer 2 60` puts deer 60 m in front of you; `wild hungry` makes every wild dragon hungry now, `wild thirsty` thirsty; `wild` shows hunger, thirst, hunts, kills, meals, drinks and how far its water is; `corpse deer` and `dragoncorpse fire` put bodies down. They still take no notice of you (aggression is next). Pictures: `tools/screenshot.sh wild_hunt` → `out/wild_hunt_eating.png`, `_drinking.png`.

- [ ] `spawn deer 2 60`, then `wild hungry`: it takes off or runs at a deer, lands near it, runs it down and claws it (about 15 to 25 s for a deer), then lowers its head and eats the body (~2.5 s for a whole deer), then goes home. Does the hunt look like a hunt? Is eating too quick to see?
- [ ] It often strikes while still landing (a swoop). Good, or does it look wrong without a swoop animation?
- [ ] `corpse deer` near a hungry one: it walks over and eats it. It also eats your kills if you leave them in its territory, and dead dragons (its fill: about a fifth of an adult's body). Wanted?
- [ ] `wild thirsty`: it flies to the nearest water (within 600 m of its lair), stands in the shallows, drinks for ~3 s and flies home. Too short a drink to notice?
- [ ] Left alone it eats about once and drinks about twice an in-game day (hungry 18 hours after a full meal, thirsty every 12). With no animals in its territory it just stays hungry (it never starves). Too little hunting to ever see, too much?
- [ ] Stand in front of it while it claws a deer: its strike hurts you too (the same rule as your own claw). Acceptable?
- [ ] The mother still drives a wolf off the nest (`spawn wolf 1 15` as an egg or hatchling): she now strikes with the same claw rule and cannot hurt her own young.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the hunt, the head go down, the body shrink.

## Phase 9 play-test checklist, part 2 (owner): wild dragons

Run `tools/run.sh -- --nosave --start=adult`. Wild dragons now live in every normal game (not only with the console). Console: `wild` lists the ones near you and says where the nearest territory is; `wild go` puts you 30 m from the nearest lair; `wild patrol` sends every wild dragon on its round now; `wild earth juvenile` makes one whose lair is where you stand; `wild off` / `on`. They take no notice of you yet and do not fight back (hunting is next, aggression after). Pictures: `tools/screenshot.sh wild_dragon` → `out/wild_dragon_resting.png`, `_patrol.png`.

- [ ] `wild go`: a dragon stands at its lair and looks about. The lair itself is not marked by anything. Does a resting dragon need more to do (lie down, sleep at night)?
- [ ] `wild patrol`: it takes off, flies a circle 200 m out and 40 m up (about 2 minutes), comes back and lands. Does the flight look acceptable from the ground and from the air beside it?
- [ ] Left alone it flies a round after every 4 to 8 in-game hours of rest (3 to 7 minutes), about three a day. Too often, too seldom?
- [ ] Fly across the land from the start (seed 1: the nearest is a fire adolescent 680 m away, lair at x -401, z 550): about one territory per 2.5 km², 2 in 5 cells of 768 m. Too many dragons, too few? Half are adults, a third adolescents, a quarter juveniles.
- [ ] They appear standing at the lair when you are within 600 m and vanish when you are 900 m away. Do you see them pop in?
- [ ] Species by biome: fire in desert and volcanic land, water on coasts and in swamps, ice in snow, earth in forest and plains. No lair within 300 m of a nest.
- [ ] Kill one (it does not fight back): its body stays, and no dragon lives there for two in-game days (40 minutes). Right?
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the same wild dragons rest and fly.

## Phase 9 play-test checklist, part 1 (owner): dragons hurt dragons

Run `tools/run.sh -- --nosave --start=adult`. Console: `npc earth` puts a still earth dragon 12 m in front of you (`npc ice juvenile`, `npc fire hatchling 6` for other species, ages and distances); `npc` lists them with their health; `npc clear` removes them. They do not fight back yet (wild dragons come next). Pictures: `tools/screenshot.sh dragon_combat` → `out/dragon_combat_still.png`, `_burning.png`, `_body.png`.

- [ ] Walk up to the still dragon and bite (left mouse) and claw (right mouse): `npc` shows its health go down (bite 25, claw 18 for a fire adult). Is it easy enough to be in reach? You can stand inside it (dragons do not collide).
- [ ] An adult takes about 6 hits (130 health for earth, 100 fire and water, 110 ice); a juvenile about 3; a hatchling one or two. Too quick, too slow?
- [ ] Breath and rocks hurt it (Q): fire sets it burning, frost slows it, the water jet shoves it along the ground. It shows no sign of being hit or burning (no flash, no tint, no health bar): how much does that matter for now?
- [ ] Kill it: it is replaced at once by its body (a dead dragon you can eat). Acceptable without a death animation?
- [ ] Left alone for 10 s it heals slowly.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): bite and claw the other player; it loses health. `setting pvp 0` on the host: nothing you do hurts, burns, slows or pushes the other player; `setting pvp 0.5` halves it. Should PvP be on or off by default?
- [ ] The mother can be killed, but not by players of her own species. Two windows: the host starts as an egg (`tools/run.sh -- --host --nosave`), a visitor of another species joins (`-- --connect=127.0.0.1 --name=Two --dragon=ice`; it is an egg in its own nest and cannot be made an adult from the host's console yet, so wait until it can fly, or use `timescale 120` on the host) and kills the host's mother: her body stays and no mother comes for one in-game day (`mother` says so, `mother on` brings one). Too harsh?

## Phase 8 play-test checklist, part 5 (owner): a whole young life

Run `tools/run.sh -- --nosave`. You are an egg in your nest; your mother flies in. Play it through without `grow`: `timescale 20` makes the egg hatch in 6 s and a day pass in a minute (hunger and thirst stay at normal speed, so growing is the only thing that speeds up); `timescale 1` to play at the real pace. `age` shows when you grow next, `mother` what she is doing. Pictures: `tools/screenshot.sh life` → `out/life_hatchling_fed.png`, `out/life_juvenile.png`.

- [ ] The play-test of the phase: egg → hatch → eat what your mother brings → walk to the water and drink → juvenile (day 2; at `timescale 20` about 2 minutes after hatching) → first flight. Does it hang together? Anything confusing without the console?
- [ ] Eating your mother's meat as a hatchling now takes under 3 s (it was 8 s). Right?
- [ ] At normal speed (`timescale 1`) a hatchling's food bar lasts 20 minutes and its water 13 minutes standing still; one meal from the mother fills two thirds of an empty food bar and she always has the next one there within ~3 minutes of you eating. So food is easy while you stay near the nest and water is your own job. Too easy? Should the mother bring less, or less often?
- [ ] Times at normal speed: egg 2 min, hatchling (cannot fly) 38 min, juvenile 60 min, adolescent 80 min, adult after 3 hours. Is 38 minutes on foot too long? Would you rather play young stages at a faster growth speed by default (`setting growth_speed 2`)?
- [ ] A juvenile's meal takes ~10 s while its ability bar has room (its own species' meat refills the bar) and ~3 s when the bar is full. OK?
- [ ] Two windows (`-- --host` and `-- --connect=127.0.0.1 --name=Two`): both start as eggs in one nest with one mother. Type `grow adult` on the host and watch the other window's egg from outside: it hatches, the mother feeds it, it grows (use `timescale 20` on the host). Does the mother look right on the client's screen too?

## Phase 8 play-test checklist, part 4 (owner): the mother

Run `tools/run.sh -- --nosave` (you start as an egg in the nest). Your mother flies in within 20 s and stands beside the nest. `timescale 30` hatches the egg in 4 s (then `timescale 1`). Console: `mother` (what she is doing, when the next trip is), `mother feed` (fetch food now), `mother off` / `on`, `spawn wolf 1 15` (a wolf 15 m in front of you), `grow adolescent` (she leaves), `egg` (she comes back). Pictures: `tools/screenshot.sh mother` → `out/mother_guard.png`, `_food.png`, `_wolf.png`.

- [ ] She flies in, lands and stands at the edge of the nest, looking about. Does the flying and landing look acceptable (she is moved by simple rules, not by the player's flight model)?
- [ ] When you hatch she flies off (250 m, out of sight for ~8 s) and comes back with meat in her mouth, about 45 s in all, then lowers her head and lays it in the nest. Walk to it and hold F. Is leaving right at the hatch good, or should she arrive with food?
- [ ] After that she fetches food every 3 in-game hours (2.5 minutes), but not while the last meat still lies there. Enough? The meat (half a portion for a hatchling) rots after half a day.
- [ ] A wolf or deer that comes within 25 m of the nest is run at and clawed. Does the nest feel safe? Is 25 m right?
- [ ] She cannot be hurt and takes no notice of other players. Acceptable until Phase 9?
- [ ] When you become an adolescent (day 5) she flies away for good. Too early, too late? (A juvenile, day 2–5, can fly and is still fed.)
- [ ] Two windows of the same species: one mother for both; another species' player has its own mother at its own nest. The client sees her fly, land, carry food and claw.

## Phase 8 play-test checklist, part 3 (owner): a new game

Run `tools/run.sh -- --nosave` (a new player; your `seed1` save keeps its adult, a new name also starts fresh: `-- --name=Egg`). You start as an egg in your species' nest. `timescale 30` hatches it in 4 s. Console: `nest` (where your nest is), `nest ice go` (fly to another species' nest), `kill`. `-- --start=adult` starts as before (adult at the spawn point); `--start=hatchling` starts in the nest already hatched. Pictures: `tools/screenshot.sh new_game` → `out/new_game_nest_egg.png`, `_nest_hatchling.png`, `_nest_new_egg.png`.

- [ ] The nest: a straw bed in a ring of sticks and stones, about 7 m across. Does it look like a nest? Easy to find again?
- [ ] Where the nests are (seed 1: fire in the desert ~340 m from the start, water on the coast, ice in the snow ~1.2 km out, earth next to the spawn): good places? Is water close enough for a hatchling (it walks ~40 m to the sea from the fire nest)?
- [ ] Die as a hatchling or older (`kill`): your body stays where you died and after 5 s you are a new egg in the nest. Right, or too harsh before Phase 10's offspring?
- [ ] Two windows of the same species (`-- --host` and `-- --connect=127.0.0.1 --name=Two`): two eggs side by side in one nest. Another species' player starts in its own nest.
- [ ] Is starting as an egg every time a good default for play-testing, or should `--start=adult` be the default until the mother exists (task 4)?

## Phase 8 play-test checklist, part 2 (owner): the egg

Run `tools/run.sh`. You still start as an adult; type `egg` in the console to become a fresh egg where you stand. `timescale 30` hatches it in 4 s. Pictures: `tools/screenshot.sh egg` → `out/egg_egg.png`, `egg_egg_rocking.png`, `egg_hatched.png`.

- [ ] The egg: speckled, in your species' colours (also `-- --dragon=water`, `ice`, `earth`), about 1.3 m tall. Does it look like a dragon egg? Is the camera right for it?
- [ ] W A S D (and Space, C) only rock the egg; nothing else works (eat, bite, claw, dig, Q). Is rocking enough to do for 2 minutes, or is 2 minutes too long?
- [ ] The HUD shows "Hatching in m:ss" instead of the bars. Readable?
- [ ] It hatches into a hatchling on the spot; the two shell halves lie there for 90 s. Good enough?
- [ ] Two windows: the other player sees your egg, sees it rock, and sees it hatch (shells too). On the client, the countdown is right.

## Phase 8 play-test checklist, part 1 (owner): growing up

Run `tools/run.sh`. You still start as an adult. Console: `grow hatchling` (also `juvenile`, `adolescent`, `adult`, or a day number like `grow 1.9`), `age` shows age, stage and when it grows next; `timescale 30` makes a day pass in 40 s. Pictures: `tools/screenshot.sh growth` → `out/growth_*.png`.

- [ ] Hatchling (3 m long, big head): slow (about half speed), cannot fly (Space does nothing; off a cliff it glides down steeply), no ability (Q), weak bite and claw, small bars. Does it feel like a baby? Is the camera close enough?
- [ ] Juvenile (half size): flies, weaker ability, shorter breath reach. Adolescent (three quarters): nearly an adult.
- [ ] With `timescale 30`, `grow 1.95`: after a few seconds it becomes a juvenile (the model and bars change; each bar keeps its share).
- [ ] Days to grow up (adult on day 9 = 3 hours of play at normal speed): too slow, too fast?
- [ ] `kill` as a juvenile: the body left behind is half size. (Since task 3 you then start again as an egg in the nest.)
- [ ] Two windows: the other player sees you shrink and grow when you use `grow` on the host (only the host can).

## Phase 7 play-test checklist, part 5 (owner): dead dragons

Run `tools/run.sh` (fire; also `-- --dragon=water` etc.). Console: `dragoncorpse fire` (or `water`, `ice`, `earth`; `dragoncorpse fire 1 30` rots in 30 s) puts a dead dragon in front of you; `setvital energy 5` empties the bar; hold F to eat. `kill` (wait 5 s): your body stays where you died. Pictures: `tools/screenshot.sh ability_fire` (also `_water`, `_ice`, `_earth`) → `out/ability_*_dragon_corpse.png`.

- [ ] A dead dragon looks like that species lying on its side, a little darker. Good enough?
- [ ] Eating a dead dragon of your own species fills the bar fast (~25 a second; a whole one is 540, five bars); another species' body gives food only. Too strong?
- [ ] It is 360 food (9 portions), cannot be carried (900 kg), rots in 15 minutes. Fire cooks it, frost freezes it, wolves come to eat it.
- [ ] Die (`kill`) and come back: your old body lies where you died. Is leaving a body behind wanted (until Phase 8 makes death an egg)?
- [ ] Two windows: the client sees the dead dragon and sees it shrink as the host eats it.

## Phase 7 play-test checklist, part 4 (owner): recharging the bar

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Console: `setvital energy 5` empties the bar, `food lizard_meat` (also `fish_meat`, `goat_meat`, `boar_meat`, `fire_pepper`, `reed_shoots`, `frost_berries`, `crystal`) puts a portion in front of you, hold F to eat. Pictures: `tools/screenshot.sh ability_fire` (also `_water`, `_ice`, `_earth`) → `out/ability_*_<plant>.png`.

- [ ] Fire: lizards (desert, volcanic) give ~30 each; fire pepper bushes (red, volcanic and desert) ~36 a bush. Water: fish ~30 each; reeds (swamp, coast) ~30. Ice: a goat (snow) ~45; frost berry bushes (pale blue, snow) ~36. Earth: a boar (swamp, forest) ~44; crystal outcrops (grey rock with green crystals, forest and plains) ~36. Enough? Too easy to find?
- [ ] Eating your own food while full of food and water still works (for the bar); other species' food gives food only. Crystal is eaten only by earth dragons.
- [ ] Energy-rich food takes longer to eat (25 energy a second) while the ability bar has room; with a full bar it is eaten as fast as plain meat (changed in Phase 8 task 5). OK?
- [ ] Do the new plants look like what they are? Are they too rare or too common?

## Phase 7 play-test checklist, part 3 (owner): what abilities do

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Console: `spawn deer 3` puts animals in front of you, `corpse deer` a corpse, `ability` shows hits and counts, `creatures` shows burning/slowed animals, `setvital energy 100` refills. Pictures: `tools/screenshot.sh ability_fire` (also `ability_water`, `ability_ice`, `ability_earth`) → `out/ability_*.png`.

- [ ] Fire on a deer: it takes ~20/s, turns orange and keeps burning 4 s after (5/s), and runs from you. A rabbit burns to death and leaves a corpse. Too strong, too weak?
- [ ] Fire on a corpse: it turns dark (cooked) and gives half as much food again (only once).
- [ ] Fire on a berry bush: the berries are gone (the bush still shows them, a known issue); eating there gets nothing.
- [ ] Water jet on a deer: little damage (6/s), but it is shoved away along the jet. Water on a bush you ate bare: it is full again at once.
- [ ] Frost on a deer: 12/s, it turns pale blue and crawls at 30 % speed for 5 s. Frost on a corpse: pale blue, does not rot for 10 minutes.
- [ ] Earth: a rock on an animal hits for 45 (a deer twice); one landing next to an animal hurts it too (1.5 m); every rock on the ground knocks a small crater. Too many craters?
- [ ] Earth: hold E to dig, then also hold Q: bigger, faster bites (×1.6), the bar drains (~10 s from full), no rock is shot. Useful?
- [ ] Two windows: the other player's breath hurts you (fire burns, frost slows you, water shoves you); damage between players follows the `damage` setting. Is being slowed or pushed by another player annoying?

## Phase 7 play-test checklist, part 2 (owner): the ability key

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Hold **Q**. The bar is the violet one, now labelled "Ability". The breath does nothing to animals or plants yet (next task); this is about feel and look. Console: `ability` (bar, seconds breathed, shots), `abilities` (all numbers), `setvital energy 100` to refill, `ability water_jet` to try another breath on the same dragon. Pictures: `tools/screenshot.sh ability` → `out/ability_*.png`.

- [ ] Fire: hold Q: orange puffs stream from the mouth where you look, jaw open. A full bar lasts about 8 s. Does it look like fire breath? Too big, too small, too sparse?
- [ ] Water jet (narrow, long, blue) and frost breath (wide, short, white): different enough?
- [ ] Hold Q until the bar is empty: the breath stops and does not restart until you let go and press again; with an empty bar a press only gives a small grey puff.
- [ ] The bar comes back by itself very slowly (0.2/s, ~8 min empty to full). Eating the right food will be the real refill (task 4). Is the slow trickle acceptable meanwhile?
- [ ] Earth: each press spits a rock (~15 from the bar, 0.8 s apart, six from full) on an arc toward where you look; dust where it lands. Aiming fine? Rock too big?
- [ ] Creative mode: abilities cost nothing.
- [ ] Two windows: the other player's breath and rocks are visible.

## Phase 7 play-test checklist, part 1 (owner)

Play each species: `tools/run.sh -- --dragon=water` (also `ice`, `earth`; `fire` is the default). Console `dragontypes` lists the numbers. Pictures without playing: `tools/screenshot.sh dragon_types` → `out/dragon_types_*.png`.

- [ ] Do the four look different enough (colours, horns, back ridge, tail end: fire spade, water fin, ice spikes, earth club; water has head fins, earth is bulky with short wings)?
- [ ] Water: swims much faster (7.5 / 11 m/s with Shift) and goes up and down fast; slower on land and in the air.
- [ ] Ice: glides further (sinks 1.7 m/s instead of 2.2), more stamina (120), hunger slower.
- [ ] Earth: slow in the air (sprint 20 m/s, climbs slower), strong bite and claw (a deer in two claws), carries more, digs much faster (3 bites a second, bigger).
- [ ] Are the differences too small, too big? Any species no fun?
- [ ] Ability key: `Q` was chosen for abilities because `F` is already eat. OK, or would you rather have another key?

## Phase 6 play-test checklist, second half (owner)

Run `tools/run.sh`. Console: **`** (backquote).

- [ ] Hunt, carry home, eat: kill a deer (bite and hold, or claw), keep holding Mouse 1 and fly it somewhere, release, hold F. The corpse shrinks while you eat and goes when eaten up; the food bar rises by ~60 for a deer.
- [ ] Corpses look like the animal lying dead on its side (`corpse deer`, `corpse boar 1.3`, `corpse wolf`, `corpse fish`…). Good enough?
- [ ] A corpse left alone rots away after 10 minutes of game time (`corpse rabbit 1 20` rots in 20 s). Is 10 min right? (Corpses do not look different while rotting.)
- [ ] Wolves come and eat a corpse you leave lying (`spawn wolf 2` near one).
- [ ] Leave a half-eaten corpse, quit, start again: it is still there, the same size.
- [ ] Two windows: the client sees the corpse shrink when the host eats it, and both see it rot away.

## Phase 6 play-test checklist, first half (owner)

Run `tools/run.sh`. Console: **`** (backquote). New controls: **left mouse** = bite (hold = keep gripping / carry / cling to a tree), **right mouse** = claw strike. Animals appear by themselves round you.

- [ ] Walk or fly round forest, plains, snow, desert, swamp and the coast: are there animals (deer, goats, boars, rabbits, lizards, wolves, fish)? Too many, too few? (`fauna` counts them; `creatures` lists the nearest.)
- [ ] Do the animals look like what they are? (`spawn deer 3`, `spawn wolf`, `spawn rabbit`… puts them in front of you.)
- [ ] Deer and goats run from you in herds, rabbits zigzag, wolves chase deer and rabbits and eat the kill, fish scatter when you swim or skim the water. Believable?
- [ ] Land next to a deer and bite (left click): it is held and dies in your jaws; keep holding and fly: it hangs from your mouth and you climb slower. Release to drop it. Is the bite reach (2.5 m from the lowered mouth) easy enough to hit?
- [ ] Swoop down on a rabbit and bite it in passing. Possible?
- [ ] Claw (right click) at animals in front of you: hits feel right? Three strikes for a deer.
- [ ] Drop the corpse and hold F to eat it (it is a meat lump for now). 
- [ ] Find a berry bush (dark-red dots on a bush, forest and plains) and hold F at it: food goes up, then the bush is bare for a while. Cacti in the desert give water.
- [ ] Fly next to a tree trunk and click with nothing to bite: the dragon clings to the tree; release to drop off. Useful? Does it look acceptable?
- [ ] Two windows (host + client): the client sees the same animals moving, sees the host carrying a corpse, and can bite and carry itself.
- [ ] Frame rate with animals about (it should not change).

## Phase 5 play-test checklist, second half (owner)

Run `tools/run.sh`, open the console with **`** (backquote).

- [ ] `kill`: the dragon drops and lies on its side, "You died. Back in 5 s", then it is back at the spawn point with full bars. Is 5 s right? Does the body look dead enough?
- [ ] `hurt 30` takes 30 health; it comes back slowly while food and water are above half.
- [ ] Fly high, hold C to dive straight into the ground: you lose ~16 health (gliding or braking down costs nothing). Too harsh, too soft?
- [ ] `setvital food 0` and `setvital water 0`: you starve to death in about 50 s, then respawn.
- [ ] `difficulty easy` / `hard`, `settings`, `setting hunger 3`: drain changes as expected? Are the presets sensible?
- [ ] `creative on`: bars fill, "Creative" tag, nothing drains, you can flap forever, dives and `kill` do nothing. `creative off` brings it all back. Creative mode is safe?
- [ ] Quit while hungry (`setvital food 20`), start again: still hungry, same difficulty.
- [ ] Two windows (host + client): when the client dies (`kill` works only on the host's own dragon, so starve the client: let the host type `setting hunger 100` and wait), the host sees its body on its side; the client sees the death message and comes back. `setting` changes on the host show on the client (Creative tag).

## Phase 5 play-test checklist, first half (owner)

Run `tools/run.sh`. Press **`** (backquote, left of 1) for the debug console: `help` lists commands; `vitals`, `setvital <stat> <value>`, `food [meat|berries] [count]`. Hold **F** to eat food in front of you or drink at water.

- [ ] HUD bars (bottom left): readable, in the way, right size? The small dot in the screen centre helps aiming (digging, eating)?
- [ ] Food runs out in 30 min and water in 20 min standing still (faster when busy). Too fast, too slow? (`setvital food 5` to try being hungry.)
- [ ] `food meat` puts a chunk in front of you; hold F: the head goes down and food fills. Is F a good key?
- [ ] Walk to the shore or swim, hold F: water fills. Should sea water count as drinkable?
- [ ] With food at 0 (`setvital food 0`) health drops ~1 per second.
- [ ] Hold Space + Shift + W: after ~7–8 s of sprint-flapping you are exhausted (stamina bar flashes) and cannot climb; you can still glide. Normal flapping lasts ~12 s. Feels right? Should gliding recover stamina?
- [ ] Exhausted on the ground you cannot run (Shift does nothing) until stamina is back to a quarter.
- [ ] Digging costs a little stamina per bite (~25 s of non-stop digging from full).
- [ ] Two windows (host + client): the client's bars move, it gets exhausted too, and the host sees the client's dragon eating.

## Phase 4 play-test checklist (owner)

Run `tools/run.sh`. The world is now saved: in `~/.local/share/godot/app_userdata/DragonLife/saves/seed1/` (another world: `-- --seed=5` saves to `seed5`; `-- --nosave` for a throw-away game). Hold **E** to dig where the screen centre points (within ~5 m of the dragon's chest).

- [ ] Is **E** a good dig key? Is aiming with the camera centre easy enough without a crosshair?
- [ ] Dig straight down into a pit, then a sloping tunnel (look ahead and down, hold E, walk forward). Digging speed (2 bites a second, each ~3.6 m wide) too fast or too slow?
- [ ] Dig a chamber big enough to turn around in. Do you get stuck on bumps in your own tunnel?
- [ ] Debris thrown out of the hole, claws raking: visible and good enough? Tunnel walls turn rock-coloured a few metres down.
- [ ] Trees and bushes standing where you dig disappear?
- [ ] Quit (close the window), start again: the tunnel and chamber are still there, and the dragon is back where it was.
- [ ] With a second window (`tools/run.sh -- --host` and `tools/run.sh -- --connect=127.0.0.1 --name=Two`): the other player sees your holes being dug (and the debris); a player joining later sees holes dug before they joined.
- [ ] Dedicated server: `tools/server.sh`, join, dig, type `quit` + Enter in the server's terminal, start it again and join: holes still there.

## Phase 3 play-test checklist (owner)

Two copies of the game on one computer (or two computers on the same network; the host's firewall must let UDP port 24555 in):

1. `tools/run.sh -- --host` (first window, the host plays too)
2. `tools/run.sh -- --connect=127.0.0.1 --name=Two` (second window; from another computer use the host's IP address)

Or a headless server and two players: `tools/server.sh`, then `tools/run.sh -- --connect=127.0.0.1` twice.

- [ ] Both windows show both dragons, standing a few metres apart at the start.
- [ ] Fly around each other. Does the other dragon move smoothly (no jerks or stutter), flap, glide and land like your own?
- [ ] Does your own dragon still feel exactly like singleplayer (no lag, no snapping back)?
- [ ] Fly more than 1.5 km apart: the other dragon disappears; fly back and it reappears.
- [ ] Close the second window: its dragon disappears from the first.
- [ ] Close the host while the other is connected: the other window closes (there is no menu to fall back to yet).
- [ ] Optional, between two computers: does it still feel smooth?

## Phase 2 play-test checklist (owner)

Run `tools/run.sh` (another world: `tools/run.sh -- --seed=5`). Click to capture the mouse, Esc to release.

Controls: mouse = look, W A S D = move, Shift = run / fly faster, Space = take off and flap (hold), release Space = glide, C = dive (in water: swim down), S in the air = brake, mouse wheel = zoom, F3 = free camera.

- [ ] Stand still and move the mouse: does the head look around while the body stays? Feels right?
- [ ] Walk and run (Shift). Speeds right? Turning too slow or too fast? Does the leg animation look acceptable?
- [ ] Hold Space to take off; hold W + Space to fly; release Space to glide. Is the glide too floaty or too short (now 8 m forward per 1 m down)?
- [ ] Glide down a mountain, dive with C and pull out. Hold S to brake and land. Is landing easy enough?
- [ ] Steering in the air (the dragon turns toward where the camera looks while W is held): good, or would you rather steer differently?
- [ ] Swim: walk into the sea, swim, C to go under, Space at the surface to take off.
- [ ] The dragon's look: shape, size next to trees, colours, folded wings, flapping.
- [ ] Camera: distance, height, behaviour near cliffs and in caves.
- [ ] Any stutter or jitter of the dragon or camera while moving?

Pictures without playing: `tools/screenshot.sh dragon_model` (every pose), `dragon_flight`, `dragon_swim`, `dragon_walk` → `out/`.

## Phase 1 play-test checklist (owner)

F3 switches to the free camera (WASD, Space up, C down, Shift fast) — or just fly the dragon.

- [ ] Fly over forest, plains, desert, swamp, coast, snow and volcanic land. Do they look different enough? Are biomes too small or too large (now roughly 1 km patches)?
- [ ] Mountains and valleys: good shapes? Too steep, too tall, too rare?
- [ ] Find a cave mouth and go inside. Big enough for the dragon? Too many or too few?
- [ ] Sea and lakes look acceptable?
- [ ] Trees, bushes, rocks: density and size right next to the dragon (about 9 m long)?
- [ ] Does the frame rate hold while flying fast?

There is no on-screen console yet, so biomes cannot be jumped to in a normal run; screenshots of each are produced by `tools/screenshot.sh biomes` and `tools/screenshot.sh flora` in `out/`. Day and night: `tools/screenshot.sh daynight` (a full day takes 20 minutes in a normal run).
