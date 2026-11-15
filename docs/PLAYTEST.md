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
