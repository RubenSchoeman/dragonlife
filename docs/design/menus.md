# Menus, saves, options (Phase 12)

Goal: the game starts at a menu, not straight in a world. From there a player starts a new world (seed, dragon type, mode, difficulty), loads or deletes a saved one, hosts or joins a shared game, and changes the options (sound, keys, picture). In the game, Esc opens a pause menu (resume, options, save, back to the menu, quit). Until now all of this was the command line; the command line keeps working (scenarios, the dedicated server and the multiplayer test use it).

Play-test of the phase: **the whole way from launch into a game and back; rebind a key; delete a save.**

The rules (what a new game is made of, the list of saves, option values, key bindings) are plain classes with unit tests (rule 4); the screens are thin `Control` trees built in code, like the upgrade screen. Nothing here changes the game rules or the network protocol, except that a client can go back to the menu.

## The way in

`Main` decides at start whether to show the start menu: with no game argument on the command line (`NetConfig.wants_menu(args)`: none of `host`, `server`, `connect`, `scenario`, `seed`, `save`, `nosave`, `dragon`, `start`, `name`) it shows `StartMenu`; otherwise it starts the game at once, as before. A scenario that tests the menus declares `const MENU := true` (read like `DRAGON_TYPE`). The menu hands `Main.start_game(config)` a `NetConfig`, built by the plain `GameSetup` (new game) or from a save's summary (load); `start_game` is what `_ready` used to do after reading the command line.

Going back to the menu (task 2) reloads the main scene (`get_tree().reload_current_scene()` with a static "show the menu" flag): the session, world, dragons and screens are freed by Godot, so no teardown code can miss anything. The session saves on leaving the tree (it already does).

## Saves

A save is still a folder `user://saves/<name>/` (Phase 4). The menu shows them through `SaveCatalog` (plain): `list()` reads only `world.json` and `players.json` of each folder (through the migrations) into a summary — folder name, seed, saved at, the player who played it and that player's dragon type, age (day) and generation — newest first; a folder that cannot be read is listed as damaged (it can be deleted, not loaded). `delete(name)` removes the folder's files and the folder. `unique_name(wanted)` makes a valid folder name that is not taken ("Ember", "Ember 2").

**What a save now remembers** (`world.json` format 3; migration: `player` "", `start_stage` "egg"):

- `player`: the name of the local player of the game that saved it (empty for a dedicated server). Loading from the menu plays as that player, so it gets its own dragon back.
- `start_stage`: what new players and new lives start as (`--start`, or the menu's "Start as"). Before this it was command line only and forgotten.

The dragon type of a loaded player comes from its record in `players.json` (it was already there): `NetConfig.given` lists the command-line keys that were typed, and `Session._open_save` takes the dragon type and the start stage from the save unless `dragon` / `start` were given. (Before, loading a water dragon's world without `--dragon=water` started a fresh fire egg.)

A new game's difficulty and mode are `NetConfig.world_settings` (a `WorldSettings` dictionary), written into a new save; a loaded save keeps its own.

## Start menu (task 1)

`StartMenu` (CanvasLayer, centred panel on a dark background, mouse free), three pages:

- **Main**: DragonLife, *New game*, *Load game* (greyed with no saves), *Quit*. *Host* and *Join* come in task 2.
- **New game**: World name (default "World", made unique), Seed (empty = random; a number is used as it is; any other text is turned into a number, so "dragons" is always the same world), Your name (default "Dragon"), Dragon (the species in the registry, by display name), Start as (Egg — the full life — or Adult), Mode (Survival or Creative), Difficulty (Easy, Normal, Hard: `WorldSettings.PRESETS`). *Start* and *Back*. `GameSetup.problem()` explains what is wrong (empty or bad name) under the button.
- **Load game**: one row per save — world name, dragon type and day, saved at — with *Play* and *Delete*; *Delete* asks "Delete <name>? This cannot be undone." (*Delete* / *Cancel*). A damaged save says why and has only *Delete*.

*As built:* `MenuKit` (shared look: panel, labels, buttons, form rows, drop-downs with values) is used by the start menu and will be by the pause and options menus. `StartMenu.fill(GameSetup)` / `setup()` / `listed_saves()` let scenarios drive the same controls a player uses. A start that fails (a save that cannot be read, a port in use) brings the menu back with the reason on its main page. Saves list their age as the dragon's ("Water dragon, adult, 9 days old"), not the world's day. Going back to the menu from a game is task 2, so `start_menu` checks loading and deleting with a second menu while its game runs.

## Host and join, leaving a game (task 2)

- New game gets a *Host* choice (port; others may join) beside *Start*; the start menu's *Join* page asks for the address (`ip[:port]`), your name and dragon type. A loaded save can be hosted too.
- A client whose server goes away, or that is refused or cannot connect, comes back to the start menu with the reason shown (it used to quit).
- Ways back to the menu are in the pause menu (task 3); `Main.leave_game(reason)` does it.

*As built:* New game and Load have a *Players* choice (Just me / Host: others may join) and a *Port* (empty = 24555); `GameSetup.host` / `port_text`, `GameSetup.host_problem` / `apply_host` (also used for a loaded save). The main page has *Join a game*: Address (`host`, `host:port`, `[ipv6]:port`; `NetConfig.parse_address`), Your name, Dragon; `JoinSetup` checks and builds the client `NetConfig` (no save). While a client connects, the menu stays on a *Connecting* page ("Joining 1.2.3.4:24555 as Ann…", *Cancel*) until the server's welcome. `Session.end(reason)` says once why a game cannot go on: "Could not reach …" (ENet gave up, or no welcome within `Session.connect_timeout`, 10 s), "The server refused to let you in: …", "The server closed the connection"; a failed start gives `Session.start_error` ("Could not open port 24555 (in use by another game?)"). `Main.leave_game(reason)` sets the static flag and message, unpauses and reloads the main scene, whose `_ready` shows the menu with the message. A client started from the command line (`--connect`) also comes back to the menu; a scenario started from the command line without `MENU` (the multiplayer test's bots) still decides for itself. Scenario `menu_join` runs a real dedicated server as a second process (standard input piped, so it can be told `quit`).

## Pause menu, autosave (task 3)

- Esc opens the pause menu (Esc used to only free the mouse): *Resume*, *Options*, *Save* (server only; says when it saved), *Main menu* (saves first), *Quit game* (saves first). In singleplayer the game is paused while it is open (through `TimeControl`, so the time menu shows it); in a shared game it runs on.
- Autosave every minute stays (`Session.AUTOSAVE_EVERY`); the interval becomes an option (off, 1, 5, 10 minutes) and a quiet "Saved" line shows for a moment.

## Options (task 4)

`GameOptions` (plain) holds the values and reads/writes `user://options.cfg` (a `ConfigFile`, with a `version` key); applied at start before the menu:

- **Audio**: volume per bus — Master, Music, Effects (buses made in code if missing; Phase 13 fills them) — 0–100 %, as dB on the bus.
- **Video**: window mode (windowed, fullscreen, borderless), resolution (windowed only), vsync, view distance (the terrain viewer's distance and the dragons' and fauna's show range, as a ratio), quality (low, medium, high: shadows, MSAA, voxel LOD distance).
- **Game**: player name (the default in New game and Join), autosave interval.

The Options screen is reached from the start menu and the pause menu; *Apply* keeps the values, *Back* drops unapplied ones.

## Key rebinding (task 5)

`KeyBindings` (plain) on top of `InputDefaults`: an override per action (a key or a mouse button) saved in `options.cfg`; `apply()` writes the defaults, then the overrides, to the `InputMap`. Rebinding: click an action's button, press the new key (Esc cancels); a key already used by another action is swapped with it (no action is left without a key, except when they share a key on purpose, like `flap` and `ascend`, which are rebound together). *Reset to defaults*. The upgrade screen, the HUD hints and the level line already read key names from the `InputMap` (`InputDefaults.key_name`).

Task 5 ends the phase: a scenario through the whole way (menu → new game → pause → options → main menu → load → delete), the full `tools/check.sh`.

## Tests

- Unit: `test_game_setup` (seed from text, names, config built, settings by mode and difficulty), `test_save_catalog` (list with summaries, newest first, damaged ones, delete, unique names), `test_save_migrations` (world 2 → 3), `test_net_config` (`wants_menu`, `given`), later `test_game_options`, `test_key_bindings`.
- Scenarios: `start_menu` (task 1: new game through the real controls, the world and dragon are as chosen, saved, listed, loaded with the right dragon, deleted), `menu_join` (task 2), `pause_menu` (task 3), `options` (task 4), `menu_flow` (task 5).

## Tasks

1. Start menu, new game and saves (singleplayer): `NetConfig.wants_menu` / `given` / `world_settings`, `GameSetup`, `SaveCatalog`, `world.json` format 3, the save's species and start stage, `StartMenu` (new game, load, delete), `Main.start_game`; scenario `start_menu`.
2. Host and join from the menu; back to the menu when a server goes away (`Main.leave_game`, scene reload); scenario `menu_join`.
3. Pause menu (resume, options placeholder, save, main menu, quit), pausing in singleplayer, autosave line; scenario `pause_menu`.
4. Options: `GameOptions` + `options.cfg`, audio buses, video, game; the Options screen; scenario `options`.
5. Key rebinding (`KeyBindings`, the controls page), the whole-way scenario `menu_flow`, the full check.
