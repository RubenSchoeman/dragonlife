# Playtest issues

Issues found while play-testing. One line per issue; tick when fixed (with the commit).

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

