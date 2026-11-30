# DragonLife

A third-person, multiplayer, open-world dragon survival game made in Godot 4.

You start as an egg in your species' nest. You hatch, your mother feeds you, and you grow up. Then you hunt, dig caves, fight, court a mate, build a nest and raise young. When you die, you live on as your oldest young. Two dragons of different elements can have hybrid young. Humans build castles and farms, and they raid dragon nests. You can also play as a human. Play alone or with friends.

All art is made in code: procedural, flat-shaded, low-poly meshes and animation. The terrain is smooth voxel terrain that you can dig, generated from a seed.

Status: in active development. See [docs/PROGRESS.md](docs/PROGRESS.md) for the current phase and [docs/ROADMAP.md](docs/ROADMAP.md) for the plan.

## Getting started

Linux (x86_64) is the main platform. Windows builds come from `tools/export.sh`.

```bash
git clone git@github.com:RubenSchoeman/dragonlife.git
cd dragonlife
tools/setup.sh      # once: downloads the pinned Godot (4.7.2) and the godot_voxel add-on
tools/run.sh        # start menu
```

`tools/setup.sh` puts Godot in `.tools/godot/` and the voxel add-on in `addons/zylann.voxel/`. Neither is checked in. Set `GODOT=/path/to/godot` to use a different binary.

| Purpose | Command |
|---|---|
| Play (start menu) | `tools/run.sh` |
| Play a seed straight away | `tools/run.sh -- --seed=1` (`--nosave` to not save) |
| Open the editor | `tools/run.sh --editor` |
| Host / join a game | `tools/run.sh -- --host` / `tools/run.sh -- --connect=<ip>[:port]` |
| Dedicated server | `tools/server.sh [--port=24555] [--seed=1] [--save=<name>]` |
| Unit tests | `tools/test.sh` |
| One scenario (scripted bot, headless) | `tools/run_scenario.sh <name>` → `out/<name>.json` |
| Quick check (unit tests + named scenarios) | `tools/check.sh <scenario>... [mp]` |
| Release builds | `tools/setup.sh --templates`, then `tools/export.sh` → `build/<version>/` |

The full `tools/check.sh` (every scenario, the multiplayer test and the export) takes over an hour, so it is only run when there's a reason to; see [CONTRIBUTING.md](CONTRIBUTING.md#when-to-ask-for-a-full-check).

## How to play

The player wiki is in [docs/wiki/](docs/wiki/README.md). Begin with [Getting started](docs/wiki/getting-started.md) and [Controls](docs/wiki/controls.md). The [debug console](docs/wiki/console.md) takes you to any game state quickly (grow up, teleport, set the time of day, start fires and more).

## Project layout

```
src/      game code: core, net, world, dragon, vitals, combat, abilities, ai, life, progression, ui
content/  data-driven content (dragons, abilities, foods, fauna, flora, biomes, upgrades, ...) as .tres resources
tests/    unit tests (GUT), scenarios (scripted bots), integration
tools/    shell scripts for setup, running, testing and exporting
docs/     roadmap, progress, decisions, design notes, player wiki
spikes/   throwaway experiments, never imported by src/
```

## For contributors

Work happens on `feature/` and `fix/` branches made from `staging`, merged into `staging` by pull request, and `staging` is merged into `main` once it's tested. Nobody commits straight to `main` or `staging`. See [CONTRIBUTING.md](CONTRIBUTING.md) for the workflow.

- **The server is in charge.** All gameplay state lives on the server. Singleplayer runs a local server in the same process, so there is only one code path.
- **Terrain is deterministic from the seed.** Only terrain edits go over the network and into saves.
- **Content is data.** Adding a dragon, food, animal or ability means adding a resource under `content/`, not changing core code. See [docs/ADDING_CONTENT.md](docs/ADDING_CONTENT.md).
- **Game rules are plain classes** that don't depend on the scene tree, so they can be unit-tested headless. Every rule class has a unit test, and every player-facing feature has a scenario.
- Use typed GDScript. Engine and design decisions are recorded in [docs/DECISIONS.md](docs/DECISIONS.md), and each system's design notes are in [docs/design/](docs/design/).
- After adding a new `class_name` script, run once with `REIMPORT=1` (e.g. `REIMPORT=1 tools/test.sh`).

[CLAUDE.md](CLAUDE.md) has the full working rules.
