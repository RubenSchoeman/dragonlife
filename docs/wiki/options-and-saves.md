# Options and saves

[← Wiki home](README.md)

## Pause menu

**Esc** in the game opens it:

- **Resume**
- **Options**
- **Wiki**: this wiki, inside the game (see below)
- **Save** (only for the one hosting the game; the line below says when it last saved)
- **Main menu** (saves first; on a client: *Leave game*)
- **Quit game** (saves first)

In single player the game pauses while the menu is open. In a shared game it runs on.

## The wiki in the game

**Wiki** in the pause menu opens this wiki. The pages are on the left, grouped as on the [home page](README.md); click one to read it. Links in a page open other pages. **Back** returns to the page before, **Home** to the home page, and **Close** or **Esc** returns to the pause menu.

Type in the search box to find every page that mentions some words (for example *fire breath*); the pages with the most mentions come first. Click one to open it at the first mention, or press **Enter** for the top one.

## Options

Reached from the start menu and the pause menu. **Apply** keeps your changes; **Back** drops changes you have not applied.

**General**

| Option | Values |
|---|---|
| Master, Music, Effects volume | 0–100 % (0 mutes) |
| Window | Windowed, Fullscreen, Borderless |
| Window size | 1280 × 720 up to 2560 × 1440 (windowed only) |
| Vsync | on / off |
| View distance | 50–150 % (how far terrain and small plants are drawn) |
| Tree distance | 320–3072 m, default 640 m (how far trees are drawn; never past the terrain, so 2048 m and more need a higher view distance) |
| Leafy trees | No leaves, 250–2048 m, All trees; default 500 m (how far off trees have leaves; past that they are simple shapes in the same colours) |
| Quality | Low (no shadows), Medium (shadows), High (shadows, smoother edges, more terrain detail) |
| Your name | the default name in New game and Join |
| Autosave | off, every 1, 5 or 10 minutes |
| Home marker | on / off (the green circle that shows the way to your nest) |
| Frame rate | on / off (frames per second and the frame time, top left of the screen) |

**Controls**

Every action with its key. Click one, then press the new key or mouse button (**Esc** cancels). A key already in use is swapped with the old one. **Reset to defaults** puts every key back. See [Controls](controls.md).

## Saves

Each world is a folder:

- **Linux:** `~/.local/share/godot/app_userdata/DragonLife/saves/<name>/`
- **Windows:** `%APPDATA%\Godot\app_userdata\DragonLife\saves\<name>\`

Options are kept in `options.cfg` in the folder above `saves`.

- The game saves every minute by default, when you leave through the menu, and when you close the window. Killing the game (Ctrl+C) can lose up to a minute.
- A save keeps the seed, the difficulty, the time, every player's dragon (species, age, vitals, XP, upgrades, generation), dug holes, nests with their mates, eggs and young, items and bodies lying about, and burnt land (charred ground and burnt or felled trees, still recovering).
- Not saved: animals, wild dragons, eaten plants and fires still burning. They are made fresh from the seed.
- **Load game** shows each save with its species, day and when it was saved. **Delete** asks first and cannot be undone.
- Saves from older versions of the game are upgraded when loaded, except when the world's shape changed: saves made before the big caves (terrain generator 1) cannot be loaded, as their dug holes would land on different ground. **Load game** shows them with the reason.

From the command line: `tools/run.sh -- --seed=<n>` plays the world `seed<n>`, `-- --save=<name>` a named one, and `-- --nosave` a throw-away world. `tools/run.sh -- --testlevel` opens the **test level**: flat open ground with no trees and a few blocks to try things on (a climbing wall to the north, a tall pillar to the east, a roof to the south, steps and two ramps to the west). Further out are a pool to swim in (south), a patch of desert where a fire dragon can nest (far east), a row of each kind of plant (north-east) and one oak to climb (north-west). Far out: a pine grove to set alight (1 km south), a wild earth dragon's lair (1.5 km west), a castle and a fort with their farms (2–3 km east and north-east) and a row of every kind of ancient tree (2.6 km north). It is not saved.

`tools/run.sh -- --cavelevel` opens a **cave level**: nothing but caves under a flat, bare surface. You start in a big hub cavern; tunnels of four widths lead to caverns, chambers, a pit and small dens: crawlways only hatchlings and juveniles fit through, narrow tunnels every stage can walk, wide ones the young can fly in, and grand halls an adult can fly through. A shaft in the hub's roof leads up to the surface. `--cavelevel=2`, `=3` and so on make other cave systems; the same number always makes the same caves. Add `--start=hatchling` (or another stage) to start at that stage, or use `grow <stage>` in the console. It is not saved.
