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

*As built:* `PauseMenu` (CanvasLayer 8, process mode always, `MenuKit` look on a dimmed screen). `Main` opens it on Esc when nothing else has Esc (the console and the upgrade screen keep theirs: they are later in the input order or checked first); Esc or *Resume* closes it and takes the mouse back. While it is open it swallows the game's keys (upgrades, time keys, F3, …) and the player controller is off, so in a shared game the dragon stands still. Buttons:

- *Resume*.
- *Options* — greyed ("Options come in a later update") until task 4.
- *Save* — greyed with the reason on a client ("Only the host saves a shared game") or in a game without a save (`--nosave`). The line under the buttons says when the game was last saved ("Saved just now", "Last saved 3 min ago", "Not saved since the game started"); a failed save says so.
- *Main menu* (on a client *Leave game*) — a server saves, then `Main.leave_game("")`. A host with others in the game is told under the buttons that leaving ends the game for them.
- *Quit game* — a server saves, then quits (`PauseMenu.quit_action`, which scenarios replace).

In singleplayer opening it pauses the game through `TimeControl` (`Session.apply_time_control`, so the time menu shows *Paused*); closing it restores the paused state it found (a game paused by the time menu stays paused). In a shared game the world runs on.

`Session.saved(message, auto)` is sent after every save; `Session.last_saved_msec` (`Time.get_ticks_msec`, also while paused) is when the last one succeeded. `Session.autosave_every` (physics ticks; 0 = off, set by the options in task 4) replaces the constant as the interval, default `AUTOSAVE_EVERY` (1 minute). The HUD shows a quiet "Saved" at the bottom right for 2.5 s after a save (fading out). The explicit save before leaving is not repeated by `Session._exit_tree` when no tick passed since it.

## Options (task 4)

`GameOptions` (plain) holds the values and reads/writes `user://options.cfg` (a `ConfigFile`, with a `version` key); applied at start before the menu:

- **Audio**: volume per bus — Master, Music, Effects (buses made in code if missing; Phase 13 fills them) — 0–100 %, as dB on the bus.
- **Video**: window mode (windowed, fullscreen, borderless), resolution (windowed only), vsync, view distance (the terrain viewer's distance and the dragons' and fauna's show range, as a ratio), quality (low, medium, high: shadows, MSAA, voxel LOD distance).
- **Game**: player name (the default in New game and Join), autosave interval.

The Options screen is reached from the start menu and the pause menu; *Apply* keeps the values, *Back* drops unapplied ones.

*As built:* `GameOptions` (`src/core/game_options.gd`) holds the values, `read()` / `write()` the file (`version` 1; a missing or bad value keeps its default; `migrate()` is ready for version 2), `problem()` (the name), and the derived numbers (`autosave_ticks`, `terrain_distance`, `shadows`, `msaa`, `lod_distance`, `db_for`). `GameOptions.active()` is the set in use; `Main` reads the file and applies it once per run before the menu (`apply_engine`: buses, volumes, window mode and size, vsync, MSAA); runs with `--scenario` keep the defaults. The defaults are the look before options (100 %, windowed 1280 × 720, vsync, view distance 100 %, quality medium, autosave every minute).

- Values: volume 0–100 % per bus in steps of 5 (0 % mutes); window *Windowed* / *Fullscreen* / *Borderless*; window size 1280 × 720, 1600 × 900, 1920 × 1080, 2560 × 1440 (those that fit the screen; greyed unless windowed); vsync on/off; view distance 50–150 % (terrain view distance of the world and of every terrain viewer, plants' keep and draw distances — not what the server sends, see DECISIONS); tree distance 320, 480, 640, 960, 1280, 1600, 2048, 2560, 3072 m (default 640; the far flora tier's keep radius and draw distances, capped at the terrain distance by `tree_range()`; options `version` 2, a version 1 file gets 640 m × its view distance ratio); leafy trees none, 250, 500, 1000, 1500, 2048 m or all trees (default 500 m; `leaf_distance`, a missing value reads as the default); quality low (no shadows, terrain detail 48 m), medium (shadows, 64 m), high (shadows, MSAA 2×, 96 m); your name; autosave off / every 1, 5, 10 minutes.
- `OptionsScreen` (CanvasLayer, `MenuKit` look): Sound, Picture, Game; *Back* and *Apply*; Esc is Back. `fill(options)` / `edited()` let scenarios drive the controls. *Apply* refuses a bad name, writes the file, makes the values `active()`, applies them to the engine and sends `applied`; it stays open and says "Applied".
- The start menu has *Options* (over its main page, which comes back on Back); New game and Join take the name from the options (at start and after Apply). The pause menu's *Options* replaces its buttons with the screen (the game stays paused); `Main.use_options` applies the world's picture (`World.use_options`) and the autosave to the running game.

## Key rebinding (task 5)

`KeyBindings` (plain) on top of `InputDefaults`: an override per action (a key or a mouse button) saved in `options.cfg`; `apply()` writes the defaults, then the overrides, to the `InputMap`. Rebinding: click an action's button, press the new key (Esc cancels); a key already used by another action is swapped with it (no action is left without a key, except when they share a key on purpose, like `flap` and `ascend`, which are rebound together). *Reset to defaults*. The upgrade screen, the HUD hints and the level line already read key names from the `InputMap` (`InputDefaults.key_name`).

Task 5 ends the phase: a scenario through the whole way (menu → new game → pause → options → main menu → load → delete), the full `tools/check.sh`.

*As built:* `KeyBindings` (`src/core/key_bindings.gd`) keeps `overrides` (action → binding, only where it differs from `InputDefaults`). A binding is an int: a physical key code, or a mouse button as its negative index. `rebind(action, binding)` gives the action (and its group: `GROUPS`, so far only `flap` + `ascend`) the binding and gives any other action that had it the old one; it returns the swapped actions. Esc cannot be bound (it opens the pause menu and cancels a rebinding), nor anything that is not a key or a mouse button 1–9. `GameOptions.keys` is written to `options.cfg` section `keys` as names (`dig = "F"`, `flap = "Middle mouse"`; `OS.get_keycode_string` / `find_keycode_from_string`); unknown actions and keys are skipped, and if what is left puts two actions on one key all overrides are dropped (with a warning). `KeyBindings.apply()` (from `GameOptions.apply_engine`) clears every action's events in the `InputMap` and adds its one binding. `InputDefaults.key_name` reads the `InputMap` through `KeyBindings.shown` ("]" rather than "BracketRight"), so the upgrade screen, the level-up line and the Controls page say the same.

The Options screen has two tabs, *General* (the old content) and *Controls*: a two-column list of the 22 actions (`KeyBindings.LABELS`; `ascend` follows *Take off / flap / swim up* and is not listed), each with a button showing its key. Clicking one shows "Press a key…"; the next key or mouse-button press (caught in `_input`, before the buttons and the game) is the new binding, Esc cancels; the status line says what moved ("Dig now has F"). *Reset to defaults* resets the screen's keys. Like the rest, nothing is in use before *Apply* and *Back* drops it. While a key is awaited the console leaves its key alone (`OptionsScreen.capturing`). Scenarios use `show_tab`, `start_rebind`, `rebind_to`, `reset_keys`, or press real keys with `Input.parse_input_event`.

`menu_flow` goes the whole way through the real controls: Options → Controls (a free key, a swap, Esc, flap with ascend, a mouse button) → Apply (file and `InputMap`) → New game (a water adult; the dragon digs on the new key) → Esc → Options (keys shown; Reset then Back keeps them) → Main menu → Load (the same dragon where it was, the keys still bound) → Main menu → Delete.

## Wiki (owner request 2026-11-27)

*Wiki* in the pause menu (between *Options* and *Save*) opens the player wiki in the game: the Markdown pages of `docs/wiki/`, read at run time, so the game shows exactly the wiki in the repository (generated tables included) with no second copy to keep up to date.

*As built:* `WikiMarkdown` (plain) turns a page into `RichTextLabel` BBCode: headings (sizes by level, accent colour), paragraphs, bold, italics, inline code and code blocks (mono font), links (`[url=<target>]`), nested bullet and numbered lists, tables (header row bold, striped rows, cell padding), HTML comments dropped, square brackets escaped; `slug` makes GitHub's heading anchors. `WikiPages` (plain) reads the pages (`res://docs/wiki/`), builds the contents from the home page's bold group lines and its list links (pages it does not list come under *More*), resolves link targets (`#a`, `x.md`, `x.md#a`; anything else goes nowhere) and searches the plain text (case-blind, two letters at least, a title match counts most, a snippet round the first hit). `WikiScreen` (CanvasLayer over the pause menu, process mode always): a top row (*Wiki*, the page's title, *Back*, *Home*, *Close*), the search box and contents (or results) on the left, the page on the right; a link to a heading scrolls to it (found in the page's shown text), a search result opens at its first hit; *Back* keeps the scroll place. Esc or *Close* returns to the pause menu's buttons; while open it swallows the game's keys. It reopens at the page last read.

The release build packs the pages: `export_presets.cfg` includes `docs/wiki/*.md` and excludes the other docs by name (the `release` smoke scenario checks the pages are there).

## Tests

- Unit: `test_game_setup` (seed from text, names, config built, settings by mode and difficulty), `test_save_catalog` (list with summaries, newest first, damaged ones, delete, unique names), `test_save_migrations` (world 2 → 3), `test_net_config` (`wants_menu`, `given`), `test_game_options` (task 4), `test_key_bindings` (task 5).
- Scenarios: `start_menu` (task 1: new game through the real controls, the world and dragon are as chosen, saved, listed, loaded with the right dragon, deleted), `menu_join` (task 2), `pause_menu` (task 3), `options` (task 4), `menu_flow` (task 5), `wiki` (the in-game wiki).
- Unit: `test_wiki_markdown` (BBCode, slugs, links, contents, search; every link in the wiki lands on a page and heading).

## Tasks

1. Start menu, new game and saves (singleplayer): `NetConfig.wants_menu` / `given` / `world_settings`, `GameSetup`, `SaveCatalog`, `world.json` format 3, the save's species and start stage, `StartMenu` (new game, load, delete), `Main.start_game`; scenario `start_menu`.
2. Host and join from the menu; back to the menu when a server goes away (`Main.leave_game`, scene reload); scenario `menu_join`.
3. Pause menu (resume, options placeholder, save, main menu, quit), pausing in singleplayer, autosave line; scenario `pause_menu`.
4. Options: `GameOptions` + `options.cfg`, audio buses, video, game; the Options screen; scenario `options`.
5. Key rebinding (`KeyBindings`, the controls page), the whole-way scenario `menu_flow`, the full check.
