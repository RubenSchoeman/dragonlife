# Multiplayer

[← Wiki home](README.md)

Several players can share a world. Everyone must have the same version of the game. The game uses **UDP port 24555**: to play over the internet, open or forward it on the host's router (and in the Windows firewall).

## Hosting

In **New game** (or **Load game**), set **Players** to *Host: others may join*. Your world starts as usual and others can join it. Only the host saves the game. If the host leaves, the game ends for everyone and they go back to the start menu.

From the command line: `tools/run.sh -- --host`.

## Joining

**Join a game** in the start menu asks for the host's address (`ip` or `ip:port`), your name and your species. Each player has their own dragon and life. If you join again with the same name, you get your dragon back where you left it.

From the command line: `tools/run.sh -- --connect=<ip>[:port]`.

## Dedicated server

A server with no window and no dragon of its own, for a world that stays up:

- **Linux:** `./server.sh [--port=24555] [--seed=1] [--save=<name>]`
- **Windows:** `server.bat [--port=24555] [--seed=1] [--save=<name>]`
- **From the source:** `tools/server.sh` with the same options

It saves to `saves/<name>` (default `seed<n>`) every minute, and when you type `quit` and Enter in its window. `help` lists its other commands (`players`, `save`, `net`, …). `--start=<egg|hatchling|juvenile|adolescent|adult>` sets what new players start as.

## What is shared

- One world: terrain, holes dug, nests, bodies, items and animals are the same for everyone.
- Players of one species share the species' nest when they hatch: they are siblings, fed by one mother.
- Players can fight each other, depending on the world's PvP setting (see [Wild dragons and fighting](wild-dragons.md#players-against-players)).
- Two adult players of one species can pair and share a nest (see [Nests and family](nests-and-family.md#pairing-with-another-player)).
- **No time controls** in a shared game: one player would change time for everyone. The pause menu does not pause the game either.
