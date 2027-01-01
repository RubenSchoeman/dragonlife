# Polish and release build (Phase 13)

Goal: the game sounds alive, holds its frame budget with everything running, has its numbers checked against one another, and can be handed to someone else as a Linux or Windows build with a dedicated-server start script.

Play-test of the phase: **a whole life with the sound on; a hosted game from the Windows build joined from Linux; a dedicated server started from the release folder.**

Performance and gameplay come before looks and sound: nothing in this phase may cost a dedicated server anything, and sound may not cost a frame.

## Sound is made in code

Rule 8 says art is generated in code; sound follows it. There are no audio files: every sound is a *recipe* — a `SoundDef` resource in `content/sounds/<id>.tres` (data-driven, rule 3) — that a plain synthesiser turns into samples once, when first needed. External audio (recorded effects, music files) needs the owner's yes first and is not planned.

- **`SoundDef`** (`content/sounds/`): a few *layers*, each a wave (`sine`, `triangle`, `saw`, `square`, `noise`) with a start and end frequency, a start and end low-pass cutoff (noise is shaped by the filter), an attack and a decay (seconds to fade to −40 dB), a start delay, a volume and an optional wobble (frequency vibrato: rate and depth, for growls). The sound has a length, a loudness (`volume_db`), how many *variants* to bake (each with its own noise and a small pitch shift, so a footstep is not the same footstep every time), a pitch jitter at play time, whether its pitch follows the dragon's size (bigger is lower), the distance it carries (`max_distance`) and its bus.
- **`SoundSynth`** (plain, unit-tested): `render(def, variant, mix_rate) -> PackedFloat32Array`, deterministic for a variant, peak-normalised to 0.9; `to_stream()` makes a 16-bit mono `AudioStreamWAV`. 22 050 Hz: effects are short and low; half the work of 44.1 kHz.
- **`SoundBank`** (static cache): the baked streams by id and variant, baked on first use; `warm()` bakes everything at game start on a machine with a screen (never on a dedicated server, which plays nothing).

All sounds play on the buses from Phase 12: effects on *Effects*, music on *Music*, both under *Master* (`GameOptions.ensure_buses`).

## Where sounds come from

The server already sends every peer what each nearby dragon is doing (`DragonState` flags: flapping, digging, eating, biting, clawing, breathing, dead, rocking, displaying, plus mode and velocity). So **the body sounds of any dragon are derived on each machine from the state it already has** — no new network traffic, the same code for the player's own dragon, other players and NPCs:

- **`DragonSoundCues`** (plain, unit-tested): fed the dragon's state each frame (mode, speed, vertical speed, the flags, egg or not, its wing-beat and stride phases), returns the cues due this frame with a loudness: a wing beat at the start of each down-stroke while flapping in the air; a footfall twice per stride on the ground (louder running); a thud on landing from a fall (by the vertical speed); a splash on going into water; a crunch every 0.35 s while digging; a chomp every 0.45 s while eating or drinking; a snap at a bite, a swipe at a claw; a groan at death; a knock as an egg rocks; a call at a courtship display.
- **`DragonSounds`** (thin node, child of the dragon, only where there is a screen): a few `AudioStreamPlayer3D` channels (wings, feet, mouth, voice), plays the cues at the dragon's size (pitch and carry scale with size). The player's own dragon also gives a hurt grunt when its health falls (the owner's client holds its vitals). Counts what it played, for scenarios.

Things only the server knows — that a bite *hit* something, an animal's cry as it is hurt, a rock landing — need a sound cue sent from the server: **`Session.cue(id, position)`** plays it on the host (if it has a screen) and sends it, unreliable, to the clients that can hear it (within the sound's distance of their dragon). One RPC per event, tiny; nothing for clients far away. (Task 2.)

## Ambience

The world's background is heard where this machine's camera is, and is worked out there from what every peer already has: the seed's terrain formula, the dug holes, the clock and the player's body. One listener-side node, **`Ambience`** (child of Main, only with a screen and a player), measures four times a second and lets the levels glide between measurements; **`AmbienceRules`** (plain, unit-tested) holds the numbers.

- **Wind** (reworked 2026-12-30, owner: "very noisy and becomes annoying"): three loops by the **air speed past the player's body**, `AmbienceRules.air_speed` = the local body's velocity against the wind where the body is. The camera's place and movement never count (owner, 2027-01-01: spinning it zoomed out past 30 m made wind); only the free debug camera hears the wind of its own flight. The wind there is the fair-weather breeze (`WindField` strength × its travelling gust × 9 m/s) plus a storm's (`StormWind`, the same gusts the flight feels), times its **exposure**: 0.6 of it on the ground, all of it from 40 m up, none half way into a cave (`shelter`). **Breeze** (`wind`: a deep two-pole rumble) 1.5→16 m/s of air, at most 0.55: still air is silent. **Rush** (`wind_rush`: band of noise 220–1300 Hz) 12→45 m/s: flapping a little, a dive loud; pitch rises with speed. **Howl** (`wind_howl`: two resonant noise bands at 380 and 610 Hz that sway, over a low rumble) by the storm wind's own speed 4→18 m/s, at least 0.3 × the storm's strength there; fair weather never howls; its pitch follows the gusts. All three are gone in a cave (also flying a tunnel). Loops are 8 s; a silent loop is paused (no mixing). New synth keys: `poles` (1–4), `highpass`, `band` / `band_q` (baked once, no cost in play).
- **Rain** (reworked 2026-12-30, owner: "too loud and also annoying"; was bright hiss with a 7 Hz flutter at full level in any rain): `rain` is a soft **patter**, a quiet wash and a low body (220 Hz) under random drop ticks in three sizes (2.2 kHz, 1.1 kHz, 500 Hz; owner play-test 2026-12-30: "a little sharp", so less treble and more bass) (synth wave `drops`: noise ticks at random times, `density` a second, each fading over `drop_decay`), at most 0.6 (full from rain 0.6 on); `rain_heavy`, a **downpour** (a fuller wash, a low rumble, dense drops), comes in only deep in a storm (storm strength 0.2→0.8), at most 0.7. In a cave both are muffled and duller (pitch × 0.7) at the mouth and fade out from 8 to 25 m below the surface.
- **Water**: a surf loop, by how much of the ground round the ear (rings out to 60 m) is sea or lake, fading with distance and height.
- **Wildlife**: each biome names its day calls (birds, gulls, crows, cicadas) and night calls (crickets, frogs, owls) with weights and a rate; calls come at random times from 12–45 m round the ear, by daylight, and fall silent high in the sky.
- **Caves**: below the surface and closed in (the nest survey's enclosure rays), wind, water and wildlife fade out, every effect echoes (a reverb on the Effects bus, wet by how far in), and sounds from sources out in the open fade with them: deep in, the world outside is not heard at all. (Play-test 2026-11-15 replaced the first build's hum and drips, which were too noisy.)

Loops are recipes too: a `loop` sound has no envelope, only a tremolo (swells), and its end is cross-faded into its start.

## Music

Procedural too: a slow generative piece built from the same synthesiser — a drone and a few notes of a pentatonic scale on soft pads and plucks, chosen by a seeded random walk; calmer at night, a different mode in danger (a hostile dragon close, low health). Plays on *Music* between quiet stretches, not all the time. (Task 4.)

## Performance pass

Budgets (DECISIONS): 60 fps with everything running; the `flythrough` average under 8 ms and 99th percentile under 16.6 ms; worst frame was 13–16 ms against the old 8 ms terrain goal. The pass measures a *full* scene (fauna, wild dragons, mother, sound on) on the reference machine and on the dedicated server (tick time with players spread out), finds the top costs with the profiler, and fixes what is over budget; known suspects: animal steps (terrain noise per step), the voxel mesher at high speed, flora cell changes. Results go in DECISIONS. (Task 5.)

## Balance pass

The tunings so far came from models and scripted bots. The pass gathers every number a player meets in one life (drain, food values, growth times, XP per level, fight power by stage, wild dragons, the mother's food) into one table (`balance` console command and a doc section), checks the relations the design notes promised with unit tests, and fixes the outliers (for example, the mother bringing far more food than needed). The owner's play-test feedback, when it comes, goes first. (Task 6.)

## Release builds

`export_presets.cfg` for Linux (x86_64) and Windows (x86_64) with the pinned Godot's export templates (downloaded by `tools/setup.sh`), the voxel add-on's library for each platform, and the content folder included. `tools/export.sh` builds both into `build/<version>/`, with a `server.sh` / `server.bat` beside the game that starts the dedicated server (`--server`, port, seed, save), and a short README. A smoke test runs the exported Linux build headless (a scenario and a server that answers a bot). (Task 7.)

## Tasks

1. **Sound engine and the dragon's body sounds**: `SoundDef` + `content/sounds/`, `SoundSynth`, `SoundBank`, `DragonSoundCues`, `DragonSounds`; wing beats, footfalls, landing, splash, digging, eating, bite, claw, death, egg, display call, the player's hurt grunt; console `sound` (list, play one at the dragon); unit tests, scenario `sounds`.
2. **Server cues and the rest of the effects**: `Session.cue` (+ multiplayer check); hits on animals and dragons, animal cries and deaths, breaths and rocks per ability, wild dragons' warning growl, the mother's call, egg cold warning, level up, nest built, menu clicks.
3. **Ambience**: wind by speed and height, sea and lakes near the listener, birds by day and insects by night by biome, quiet caves; one listener-side node, nothing networked.
4. **Music**: the generative score above.
5. **Performance pass** against the budgets.
6. **Balance pass** (and owner feedback).
7. **Linux and Windows exports; dedicated-server start script**; `tools/export.sh` and a smoke test.

## As built

### Task 1: sound engine and body sounds

- `src/audio/`: `SoundDef` (recipe, `layer(i)` with defaults, `problems()`), `SoundSynth` (`render`, `variant_pitch`, `to_stream`), `SoundBank` (static cache, `warm()`, `bake_msec`), `DragonSoundCues` (plain), `DragonSounds` (node: channels Wings, Feet, Mouth, Voice, each an `AudioStreamPlayer3D` on Effects with polyphony 3), `SoundCommands` (`sound`). The registry has a `sounds` kind.
- 13 recipes: `wing_beat`, `footstep`, `land`, `splash`, `paddle` (a swim stroke, added), `dig`, `chomp`, `bite_snap`, `claw_swipe`, `dragon_death`, `dragon_call`, `dragon_hurt`, `egg_knock`. Baked at game start in ~0.4–0.5 s.
- A dragon adds its `DragonSounds` in `_ready` when there is a screen (`Dragon.ensure_sounds()`; headless scenarios call it). The phases come from the drawn animation (`DragonAnimator.flap_phase()` / `walk_phase()`: a wing beat at the start of each down-stroke, a footfall as each pair of feet comes down); without a model (headless) the cues keep their own at the same rates. `Main` marks the local dragon's sounds `hear_health` (the hurt grunt).
- Loudness: footfalls by speed (8 m/s is full), a landing by the fall speed (15 m/s is full; under 3 m/s silent; the fall speed is the recent peak in the air, fading 40 m/s a second, since the touchdown stops the fall a tick before the mode changes), a hurt grunt by the health lost. Loudness 0..1 is up to 18 dB down.
- Eating and drinking share the chomp (a puppet's state does not say which).

### Task 2: server cues and the other effects

- `SoundCueRules` (plain): `reach(def, size)`, `pitch(def, size)`, `hears`, `hearers(at, reach, listeners, except)`, `allow(key, now, every)` (per-target gate) and `prune`. `SoundCues` (node, `Session/Cues`): 8 round-robin `AudioStreamPlayer3D` + one flat `AudioStreamPlayer`, on Effects; counts `played`.
- `Session.cue(id, at, loudness, size, except)` (server; protocol 18): plays on the host if its dragon is in reach, sends `sound_cue` unreliable to clients in reach. `cue_for(peer, id)`: `sound_for`, reliable, flat. `cue_gated(key, every, ...)`. `play_local(id, at)`: any machine, no network (shots).
- Cued: a blow on a dragon (`hit` + its grunt to everyone but its owner, `CombatService._cue_hit`, from `hurt_dragon`: bites, claws, shots, breath, animals' bites; burning is silent); an animal hit (`hit` + its `FaunaDef.cry_sound`) and its death (the cry, lower); the wild dragon's `growl` every second jaw snap while it warns; the mother's (and mate's) `mother_call` as she puts food in the nest; `egg_cold` to the nest's family with the cold warning; `level_up` to the player; `nest_built` where a nest is built.
- Local: a held breath repeats its ability's `sound` every 0.3 s (`DragonSoundCues.BREATH` from the `breathing` flag); a shot plays its `sound` at launch and `hit_sound` where it lands (`AbilityService._launch` / landing, on every machine that flies it). Menus: the `UiSounds` autoload clicks every button.
- 16 new recipes: `hit`, `cry_squeak` (rabbit, lizard), `cry_bleat` (deer, goat), `cry_grunt` (boar), `cry_yelp` (wolf), `breath_fire`, `breath_frost`, `breath_water`, `rock_spit`, `rock_crash`, `growl`, `mother_call`, `egg_cold`, `level_up`, `nest_built`, `ui_click`. Fish are silent.

### Task 3: ambience

- `SoundDef.loop` and the layer keys `tremolo_rate` / `tremolo_depth`; `SoundSynth` renders a loop steadily with a linear cross-fade of its end into its start, `to_stream(..., loop)` makes a forward-looping stream.
- `AmbienceRules` (plain): `wind`, `wind_pitch`, `water_nearness` (rings 0/12/30/60 m of 8 points, water ≥0.5 m deep, gone at 100 m), `water`, `cave` (1.5 m below the surface and enclosure 0.35→0.75), `call_rates` (per biome, by daylight, cave and height; drips 5 a minute in a cave), `next_wait` (random arrivals), `pick`, `call_offset`, `level_db`.
- `Ambience` (node, `Main/Ambience`, made with the local dragon when there is a screen; `Main.ensure_ambience()`): three flat looping players (`Wind`, `Surf`, `CaveHum`) on Effects and four 3D players for calls; the ear is the current camera; `busy` (a ratio on the call rates); counts `played`; `describe()`. Nothing networked, nothing on a dedicated server.
- `BiomeDef`: `day_calls`, `day_call_rate`, `night_calls`, `night_call_rate` (the registry checks the ids). Forest: warbles, chirps, crows / crickets, owls; plains: chirps, larks' warble, crows / crickets; coast: gulls / few crickets; swamp: chirps, cicadas, frogs / frogs, crickets; desert: cicadas / crickets; snow: a rare crow; volcanic: none.
- 12 new recipes: loops `wind`, `surf`, `cave_hum`; `drip`; `bird_chirp`, `bird_warble`, `gull`, `crow`, `owl`, `crickets`, `frog`, `cicada`.
- Baking: `SoundBank.warm(skip)` leaves out `Ambience.sound_ids()`; the ambience bakes them with `SoundBank.bake_in_background` / `finish_background` (worker threads) and starts each loop when it is ready (`is_ready()`), ~30 frames. Game start bakes the rest in ~1.0 s.
- Console `ambience` (what is heard here), `ambience <id>`, `ambience busy <x>`.
- Play-test 2026-11-15: `cave_hum` and `drip` removed. `AmbienceRules.echo` (wet 0..0.45 by `in_cave`), `is_outside` (a source less than 1.5 m under the surface over it), `outside_gain` (1 − in_cave for an outside source more than 8 m away; 1 otherwise). `Ambience.current` (static), `gain_from(at)` / `heard_from(at)`; the echo is an `AudioEffectReverb` added to the Effects bus when first needed and bypassed outside caves (music, on its own bus, does not echo). `SoundCues.play_at` and `DragonSounds.play` lower a source by `heard_from` and skip it when it is silent (counted in `muted`).


### Task 4: music

- `MusicRules` (plain): `MOODS` (day, night, danger: scale, root, beat length, melody instrument, note and pad chances, pulse, loudness, drone level, melody range), `danger(health_fraction, since_hurt, since_growl, dead)`, `mood_for(daylight, danger)`, `semitone(mood, degree)`, `walk`, `home`, `pitch`, `piece_seconds`, `gap_seconds`, `note_db`, `drone_semitone`.
- `MusicComposer` (plain, seeded per piece from the world seed and the piece number): `next_beat(mood)` gives the beat's notes (`sound`, `semitones`, `loudness`): a pad chord opening most 8-beat phrases, a low pulse in danger, the melody's random walk, the phrase's last note on the root.
- `Music` (node, `Main/Music`, made with the local dragon when there is a screen; `Main.ensure_music()`): states quiet and playing; a looping `Drone` player that fades out, changes to the new mood's root while silent and fades back in; 8 flat `Voice` players; all on the Music bus. Watches its dragon's health (low, or 1+ lost at once) and `SoundCues.count("growl")` 4 times a second. Counts `played` by instrument, keeps the last 64 notes in `history`.
- 4 recipes: `music_drone` (loop), `music_pad`, `music_pluck`, `music_bell`, all written at C and played at other pitches. `SoundBank.warm` skips `Music.sound_ids()`; the music bakes them on worker threads (~40 frames).
- Console `music` (what it is doing), `music play`, `music stop`, `music mood <day|night|danger|auto>`.

### Task 5: performance pass

- `PerfStats` (static: per part calls, average and worst call, ms per second of play, `frame_parts()` for one frame), console `perf [reset]`. Measured parts: the session's tick in laps (`puppets`, `combat`, `abilities`, `vitals`, `npcs`, `mothers`, `mates_brood`, `courtship`, `wild`, `snapshots`, `fauna`, `entities`; inside fauna `fauna_spawn`, `fauna_step`, `fauna_send`; `wild_check`), and per node `dragon_physics`, `dragon_anim`, `dragon_pose`, `animal_views`, `items`, `nests`, `world_focus`, `sky`, `hud`, `dragon_sounds`, `ambience`, `music`.
- Scenario `perf_full` (headless: the server's tick and all logic under their budgets; with the renderer, `tools/screenshot.sh perf_full`: the frame budgets) and the server measurement `tools/run_perf_server.sh` (`tests/multiplayer/perf.gd`, 4 bots by default, `PERF_BOTS=<n>`). `flythrough` lists its slow frames.
- Results and the fixes (animals 10 steps a second near players, one terrain sample per animal step, animal states packed once per send, the game-start sound bake in parallel) are in DECISIONS (Phase 13 task 5). Everything was within budget before the fixes; they cut the biggest server cost, which grows with players.

### Task 6: balance pass

- No play-test feedback had been given; the pass worked from the content and the design notes' promises.
- `BalanceTable` (plain, `src/progression/`): every number a player meets in one life worked out from the content: stages (bars, minutes full to empty, speed, bite, claw, fight power = health × best hit, the ability), foods and prey (meat, kill XP, how long a kill feeds an adult), the mother's food, levels along a typical life (drain × 1.3, the mother's food, then deer: the model `test_levelling_balance` used, now shared), and fights against wild dragons by stage. Console `balance [stages|foods|mother|levels|fight] [species]` prints it as markdown tables (the table below).
- `test_balance_table` checks the relations on it for every species: each stage has more health, bars, speed and fight power than the last (a juvenile under half an adult's power, an adolescent 30–80 %); the mother goes again while her young is over half full, a busy young one does not go empty before her worst trip is back, what it has no room for is eaten before it rots, at rest its hunger and not her clock sets the pace; level 2 within 30 real minutes of hatching; a deer feeds an adult 8–25 minutes, small prey is a snack, no single kill is a level; an older wild dragon (or player) wins clearly (power ×1.5), a younger one should flee (×0.67), equals are not killed in under 4 strikes.
- Outliers fixed:
  - **The mother's food.** She flew every 3 in-game hours (2.5 real min) whenever the last share was eaten: a hatchling was brought ~3× and a juvenile ~4.5× what it uses (more if it ate every share). Now, after the first meal of each new mouth (a hatch; `feed_now`), a trip waits until some young one has room for half its share (`MotherBrain.HUNGRY_ROOM` 0.5, `is_hungry`; the needs carry a `hungry` count: players by their food bar, a nest's NPC young by their hunger). So she brings what they eat: a hatchling's share every ~6.7 min at rest, a juvenile's every ~9.6 min. The 3-hour clock stays as the least gap. The same rule holds for a mate feeding its nest.
  - **The first level.** A new player's first level came only at the end of the hatchling stage (~40 real minutes in: 59 XP of 60 by day 2). New `LevellingDef.xp_stage` (30): XP for growing into each new stage, hatching too (`Session._grow`; the `grow` command gives none). Level 2 now comes ~21 minutes after hatching (ice ~25: it drains slower and so eats less); a hunting life is level 5 on the adult day for every species (ice was 4), a quiet one level 4 (was 3).
- Looked at and kept: fight power by stage (5 %, 20 %, 52 %, 100 % of an adult), the food bars and their minutes, prey values, an adult's XP a day (~99, ice ~86), the wild dragons (the Phase 9 balance test still holds).

### Task 7: release builds

- Version `0.13.0` in `project.godot` (`application/config/version`; the folder and archive names, the README, the `release` scenario's notes). Network compatibility stays `Session.PROTOCOL_VERSION`.
- `export_presets.cfg` (committed now; it holds no secrets): presets *Linux* and *Windows* (x86_64), all resources, leaving out `addons/gut`, `tests/unit`, `tests/integration`, `spikes`, `docs`, `tools`, `out`, `build`; scenarios and the multiplayer scripts stay in so the build can test itself. Pack beside the binary (not embedded); scripts as compressed binary tokens. Windows: a console wrapper (`DragonLife.console.exe`) also in release, for the server's window and stdin; `application/modify_resources` off (no rcedit on Linux, no icon yet). The voxel add-on's `.gdextension` brings `libvoxel.<platform>.template_release.x86_64` beside each game.
- `tools/setup.sh --templates`: downloads the pinned version's templates (1.3 GB) once and keeps only `linux_release.x86_64`, `windows_release_x86_64.exe`, `windows_release_x86_64_console.exe` in Godot's own template folder (`~/.local/share/godot/export_templates/4.7.2.stable/`).
- `tools/export.sh`: `build/<version>/DragonLife-<version>-linux-x86_64/` (game, `.pck`, `.so`, `server.sh`, `README.txt`; 82 MB, 33 MB as `.tar.gz`) and `…-windows-x86_64/` (`DragonLife.exe`, `DragonLife.console.exe`, `.pck`, `.dll`, `server.bat`, `README.txt` with CRLF; 116 MB, 42 MB as `.zip`); ~40 s for both. Sources of the start scripts and README in `tools/release/`.
- `server.sh` / `server.bat` start the game headless with `--server` and pass every argument on (`--port=`, `--seed=`, `--save=`, `--start=`, `--nosave`); `quit` + Enter saves and stops. `server.bat` pauses at the end so its window stays readable.
- `application/run/flush_stdout_on_print` on: release builds otherwise buffer stdout, so a server's log (and the smoke test's wait for its "on port" line) showed nothing until it quit.
- Smoke test (end of `tools/export.sh`; `--smoke-only` reruns it, `--no-smoke` skips it): the exported Linux game runs scenario `release` (every content kind loaded, the voxel library, terrain made under the dragon, walking, a sound baked; notes say exported + release); then the build's own `server.sh` (port 24557, seed 7, adults, save `smoke_export`) is joined by the exported game as a bot (`tests/multiplayer/smoke.gd`: welcomed, lands, walks with its moves accepted), the server is sent `players` and `quit` on stdin, and must log the join and save; the save is deleted afterwards. Logs in `out/export/`.
- `tools/check.sh export` runs it; the full check runs it when the templates are installed (and says it is skipped otherwise).
- Not tested here: the Windows build runs (no Wine on the reference machine): the owner's play-test.

### Balance table (fire; `balance` in the console)

The other species have the same numbers except where their content differs (ice: slower food drain).

*Stages (fire; real minutes at time scale 1, bars at rest)*

| Stage | From day | Lasts min | Size | Health | Food | Food min | Water | Water min | Run m/s | Flies | Bite | Claw | Fight power | Of adult | Ability |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| egg | 0.0 | 2 | 0.30 | 30 | 30 | – | 30 | – | 0.0 | no | 0.0 | 0.0 | 0 | 0 % | 0.0 |
| hatchling | 0.1 | 38 | 0.30 | 25 | 30 | 20 | 30 | 13 | 6.1 | no | 5.0 | 3.6 | 125 | 5 % | 0.0 |
| juvenile | 2.0 | 60 | 0.50 | 45 | 50 | 24 | 50 | 16 | 8.2 | yes | 11.2 | 8.1 | 506 | 20 % | 10.0 |
| adolescent | 5.0 | 80 | 0.75 | 70 | 75 | 27 | 75 | 18 | 9.9 | yes | 18.8 | 13.5 | 1312 | 52 % | 16.0 |
| adult | 9.0 | – | 1.00 | 100 | 100 | 30 | 100 | 20 | 11.0 | yes | 25.0 | 18.0 | 2500 | 100 % | 20.0 |

*Foods*

| Food | Food | Water |
|---|---|---|
| berries | 10 | 8 |
| boar_meat | 40 | 5 |
| cactus_pulp | 4 | 15 |
| crystal | 0 | 0 |
| dragon_meat | 40 | 6 |
| fire_pepper | 6 | 3 |
| fish_meat | 40 | 10 |
| frost_berries | 8 | 8 |
| goat_meat | 40 | 5 |
| lizard_meat | 40 | 5 |
| meat | 40 | 5 |
| reed_shoots | 3 | 6 |

*Prey (one kill, scale 1; against an adult fire)*

| Animal | Health | Meat | Food | Kill XP | Adult bars | Adult min |
|---|---|---|---|---|---|---|
| boar | 60 | 70 | boar_meat | 45 | 0.70 | 16.2 |
| deer | 50 | 60 | meat | 40 | 0.60 | 13.8 |
| fish | 6 | 12 | fish_meat | 2 | 0.12 | 2.8 |
| goat | 35 | 40 | goat_meat | 25 | 0.40 | 9.2 |
| lizard | 10 | 10 | lizard_meat | 3 | 0.10 | 2.3 |
| rabbit | 8 | 8 | meat | 1 | 0.08 | 1.8 |
| wolf | 45 | 30 | meat | 20 | 0.30 | 6.9 |

*The mother's food (fire; real minutes; per real hour at a typical drain ×1.3; before: the clock alone, every trip eaten)*

| Stage | Share | Bar | Goes again at | Full→hungry rest min | busy min | Trip min | Food left busy min | Leftover eaten in min | Rots in min | Brought = used /h | Before /h |
|---|---|---|---|---|---|---|---|---|---|---|---|
| hatchling | 20 | 30 | 20 | 6.7 | 3.3 | 3.3 | 6.7 | 5.1 | 10 | 117 | 364 |
| juvenile | 40 | 50 | 30 | 9.6 | 4.8 | 3.3 | 7.2 | 7.4 | 10 | 163 | 727 |

*Levels (a typical hunting life: mother's food, then deer)*

| Day | Stage | XP | Level |
|---|---|---|---|
| 0.1 | hatchling | 30 | 1 |
| 2.0 | juvenile | 119 | 2 |
| 5.0 | adolescent | 249 | 3 |
| 9.0 | adult | 621 | 5 |
| 14.0 | adult | 1119 | 8 |
| 19.0 | adult | 1616 | 9 |
| 29.0 | adult | 2610 | 13 |
| 49.0 | adult | 4599 | 19 |

XP for level 2: 60, 3: 170, 5: 480, 7: 882, 10: 1620, 15: 3143, 20: 4969, 30: 9370

*Fights (fire player against a wild fire, no upgrades; power ratio > 1: the player wins a trade of blows)*

| Wild | Player | Power ratio | Player's strikes to kill | Wild's strikes to kill |
|---|---|---|---|---|
| adult | hatchling | 0.05 | 24 | 1 |
| adult | juvenile | 0.20 | 11 | 3 |
| adult | adolescent | 0.53 | 7 | 4 |
| adult | adult | 1.00 | 5 | 5 |
| adolescent | hatchling | 0.10 | 17 | 2 |
| adolescent | juvenile | 0.39 | 8 | 3 |
| adolescent | adolescent | 1.00 | 5 | 5 |
| adolescent | adult | 1.90 | 4 | 7 |
| juvenile | hatchling | 0.25 | 11 | 3 |
| juvenile | juvenile | 1.00 | 5 | 5 |
| juvenile | adolescent | 2.59 | 3 | 8 |
| juvenile | adult | 4.94 | 3 | 11 |
