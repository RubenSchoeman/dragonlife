# Digging and terrain persistence (Phase 4)

Goal: a dragon holds a key to dig into the terrain where the player aims. The server decides every edit; all players see the same holes, also players who join later; holes are still there after quitting and loading the world again.

## Model: terrain = seed + edit log

The terrain of a world is fully described by its seed plus an ordered list of **edit ops** (the *edit log*). The server owns the log. Everything else follows from it:

- The server applies each op to its own terrain and sends it to every client.
- A late joiner gets the whole log after `welcome`.
- The save stores the log (not voxel blocks).
- Loading a save (server) or joining (client) puts the log in the same pending queue; ops are applied as their area loads.

Ops are only ever applied in loaded areas (`is_area_editable`, see Phase 0 findings). Each `World` has a `TerrainEdits` node holding the log and the queue of **pending** ops, indexed by 64 m cell. Each physics tick it looks at the cells round the *focus points* (on a client its camera focus; on the server every player's dragon) and applies the pending ops there whose area is loaded, within a time budget (1.5 ms per tick; one op costs ~0.2 ms). New ops from the server are tried at once.

(Since Phase 10 the terrain runs in the add-on's full load mode instead of having a memory stream: same effect, and it does not lose full detail round a dug block after a trip of a few hundred metres. See `docs/DECISIONS.md`, Phase 10, and scenario `dig_return`.) Originally: the terrain gets a `VoxelStreamMemory`: without a stream an edited block that unloads (the player flew away) comes back from the generator **without** the edit (tested in `spikes/dig_persist.gd`). With the memory stream an op is applied exactly once per process; the stream keeps the result while the area is unloaded. Memory grows only with edited blocks.

Why not `VoxelStreamSQLite` / `VoxelStreamRegionFiles` for saves (Phase 0 finding)? A block stream would save the server's voxels, but late joiners would still need the edits in some other form (the server would have to send voxel blocks, ~KB each, with LOD mips). One op log serves the network, the save and the reload with one code path, is tiny (14 bytes per op) and keeps saves independent of the add-on's block format. Cost: loading replays ops (spread over ticks, only near players). Revisit if logs grow past ~100 000 ops (compaction into "baked" regions).

### Op order

Today there is one kind of op, **remove sphere** (`VoxelTool.do_sphere`, remove mode, full strength). Removing is `max(sdf, -sphere)`: order does not matter and applying an op twice changes nothing. So ops whose areas load at different times may be applied out of log order safely. When ops that add material arrive (nest building), overlapping ops must keep log order: the queue will then hold back an op until earlier overlapping ops are applied. Written down here so it is not forgotten.

## Dig op

`DigOp`: centre (3×f32), kind (u8, 0 = remove sphere), radius (u8, decimetres). 14 bytes packed. The log numbers ops from 0.

Since `feature/tail-sweep` there is a second kind, `LEVEL` (a tail sweep on the ground): the same 14 bytes, a disc of `radius` round `center` set to a flat floor at `center.y` by cut and fill (`DigOp.apply_sdf`, docs/design/tail_sweep.md "Levelling"). With levels in the log, overlapping ops are applied in index order (`EditLog.earlier_pending`); `is_dug` became `DigOp.covers`. `edits.bin` format 2.

## Digging (rules)

`DigRules` (plain class) holds the rules; `DragonDef` holds the numbers per dragon type:

| Field | Adult fire dragon | Meaning |
|---|---|---|
| `dig_radius` | 1.8 m | radius of one bite (tunnels ~3.6 m wide; the body capsule is ~1.7 m wide, 2.5 m tall) |
| `dig_rate` | 2 bites/s | bites per second while the key is held |
| `dig_reach` | 5 m | how far from the chest a bite can be |

**Digging power** is a ratio (CLAUDE.md rule 5): bites per second = `dig_rate × dig_power`. `dig_power` comes from the world settings (save file, default 1; the Phase 5 difficulty settings and growth in Phase 8 will multiply into it). Growth (Phase 8) will also scale `dig_radius` and `dig_reach` with body size.

A bite's centre is the aimed surface point pushed `0.2 × radius` further along the aim, so each bite eats ~2.2 m into a wall: about 4 m/s through rock, a little slower than walking.

### Aim

Held key `dig` (default `E`, rebindable; still to be confirmed by the owner). `PlayerController` casts a ray from the camera through the screen centre; the aim direction is from the dragon's chest to that point; a second ray from the chest along it, `dig_reach` long, gives the surface point to dig (`DragonInput.dig_target`, `INF` when nothing is in reach). Looking down digs a pit under the dragon; looking ahead and walking digs a tunnel.

### Server check

The owner of a dragon asks for a bite (`request_dig(target)`, at most `dig_rate × dig_power` per second, client side). The server (`Session._try_dig`) accepts it only if:

1. the target is within `dig_reach + 2 m` of the dragon's chest (the server's copy lags a few ticks behind);
2. the dragon is not digging faster than allowed (`DigRules.next_ready_tick`: one bite per interval, with a 0.1 s allowance so jittery packets are not refused);
3. the area is loaded on the server and there is solid ground within one radius of the target (no ops into thin air: they would only grow the log);
4. the centre is above the world floor (`y > -300`).

The server computes the op (centre and radius) itself; the client only sends the target point. A refused bite is dropped silently (counted, shown by `net`).

In singleplayer and for the host the same `_try_dig` runs directly; no messages.

## Messages (added to Session)

| Message | Direction | Delivery | Content |
|---|---|---|---|
| `request_dig` | client → server | reliable | target point |
| `terrain_edit` | server → all clients | reliable (channel 0) | op index, packed op |
| `edit_log` | server → joining client | reliable (channel 0), right after `welcome` | first index, packed ops (chunks of 1000 ops ≈ 14 KB) |

Channel 0 is ordered, so a joiner gets `welcome`, then the whole log, then live ops. Clients ignore ops with an index they already have; a gap is logged as an error. Ops reach every client regardless of range (they are small and rare; a far client keeps them pending until it gets there).

Bandwidth: one digging player sends 2 ops/s ≈ 30 B/s to each client. A log of 10 000 ops is 140 KB before compression.

## Waiting for edits

Things that stand on or check terrain must not act on unedited terrain:

- `World.is_collision_ready(pos)` is also false while ops are pending near `pos` (a dragon spawning in a tunnel must not end up inside the rock that is about to be dug away).
- The server's burial move check is skipped where ops are pending.

## Dig feedback

- On every machine that draws (not a dedicated server), each *live* op (not a replayed one) bursts debris: a one-shot `CPUParticles3D` of small flat-shaded cubes in the ground colour of the biome, thrown out of the hole toward the digger. A small pool of emitters is reused.
- The dragon's front legs scratch and the head dips while it digs (`DragonAnimator.digging`); the flag is in `DragonState` so other players see it too.
- Plants and rocks over a dug spot disappear (`FloraLayer` skips flora whose base is inside a dug sphere and rebuilds the touched cells).

No sound yet (no audio system).

## Saves

One folder per world: `user://saves/<name>/` (on Linux `~/.local/share/godot/app_userdata/DragonLife/saves/<name>/`). Only the server (singleplayer, host, dedicated) saves.

| File | Content |
|---|---|
| `world.json` | `format`, `generator` (TerrainShape.GENERATOR_VERSION), seed, settings (`dig_power`, later difficulty ratios), world time and time scale, saved-at date |
| `players.json` | per player name: dragon type, position, heading |
| `entities.json` | list of entities (empty until fauna and eggs exist) |
| `edits.bin` | magic `DLED`, format u16, op count u32, then the packed ops zstd-compressed |

- **Versioned**: every file carries a format number. `SaveMigrations` holds one function per version step (`1 → 2`, …) and runs them in order on load; a save newer than the game, or with a different generator version, is refused with a message (a different generator would put the edits on different terrain).
- **Atomic**: each file is written to `<file>.tmp` and then renamed, so a crash mid-save leaves the old file.
- **When**: on quit (window closed, `quit` command; on a dedicated server type `quit` into its terminal), every minute (autosave), and by the `save` debug command. Ctrl+C or killing the process gives Godot no chance to save: up to one minute is lost.
- **Which save**: `--save=<name>`; default `seed<seed>` for normal runs (so `--seed=5` does not load seed 1's world), none for scenarios (they must start fresh) unless they pass `--save=`. `--save=` (empty) runs without saving. A save's seed wins over `--seed`.
- **Players**: a player joining with a name that is in the save appears where it left (if its dragon type matches; otherwise it gets a fresh spawn). Others spawn as before.

## Debug commands

`dig <x> <y> <z> [radius]` (server: dig at a point, for tests), `edits` (log size, pending, applied), `save` (save now), `saveinfo` (save folder and what is in it).

## Tests

- Unit: `DigOp` pack/unpack; `EditLog` (cells, pending, `is_dug`); `DigRules` (reach, rate, centre); `WorldSave` round trip, atomic write, refusing newer formats and other generators; `SaveMigrations` running steps in order.
- Scenarios: `dig` (hold to dig a tunnel and a chamber, dragon walks in; refused far bites), `dig_persist` (dig, fly away until unloaded, come back, still dug; save, reload into a new world from the save, hole and player position back).
- Multiplayer test: BotA digs, BotB sees the same voxels; BotB-style late joiner gets the log; a too-far bite is refused.

## Known limits

- Water does not flow into holes; a hole dug below sea level near the coast stays dry, and the flat water plane can show inside tunnels under y = 0.
- Far terrain (coarser detail levels) is generated without edits until an area has been loaded at full detail once in this process; small holes are not visible from far away anyway.
- No materials or hardness yet: rock and soil dig the same.
