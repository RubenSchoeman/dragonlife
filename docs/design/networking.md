# Networking core (Phase 3)

Goal: one code path for singleplayer, hosting, joining and a headless dedicated server. Players see each other fly around; the server owns the game state; a player's own dragon responds at once (no input lag).

## Modes

Chosen on the command line (a menu comes in Phase 12). `NetConfig` parses it.

| Mode | Command line | Multiplayer peer | Local player | Window |
|---|---|---|---|---|
| Singleplayer | (none) | `OfflineMultiplayerPeer` (Godot's default; this process is the server, peer 1) | yes | yes |
| Host | `--host[=port]` | ENet server | yes (peer 1) | yes |
| Client | `--connect=ip[:port]` | ENet client | yes | yes (or headless for bots) |
| Dedicated | `--server[=port]`, run with `--headless` (`tools/server.sh`) | ENet server | no | no |

Other options: `--seed=<n>` (server side), `--name=<text>`, `--dragon=<type id>`. Default port **24555**.

Singleplayer *is* a server with no remote peers: every rule that runs on a server runs in singleplayer too. Code asks `Session.is_server()`, never "is singleplayer".

## Pieces

| Class | Kind | Job |
|---|---|---|
| `NetConfig` | plain | Parses the command line into mode, address, port, name, seed, dragon type |
| `Session` | Node (`/root/Main/Session`) | Starts the peer; join handshake; owns the player list; all game RPCs; spawns and removes dragons |
| `NetPlayer` | plain data (server) | One connected player: peer id, name, dragon, what it can see, move checking state |
| `DragonState` | plain | Position, velocity, heading, mode, flapping, look direction of one dragon; packs into ~32 bytes; interpolates |
| `StateBuffer` | plain | Timed `DragonState`s of a remote dragon; gives the interpolated state for a moment slightly in the past |
| `RemoteClock` | plain | Maps another machine's tick numbers to local ticks (smoothed offset) |
| `MoveCheck` | plain rules | Server sanity check of a client's reported move |
| `Interest` | plain rules | Which dragons each client gets told about (range with hysteresis) |

`Main` asks the `Session` for the world seed and the local player's dragon and attaches the camera and the keyboard controller to that dragon.

## Who decides what

- The **server** owns everything: which dragons exist, the world seed and clock, and (later) vitals, combat, terrain edits, growth and saves.
- **Movement is the one exception** (CLAUDE.md rule 1): each player's machine runs `DragonMotion` for its *own* dragon and reports the result every physics tick. The server checks the report (`MoveCheck`) and either accepts it or sends a **correction** that puts the dragon back. There is no input replay; this is simpler than full server-side simulation, has zero input lag, and terrain is identical on both sides so honest clients are never corrected.
- The server can move a player's dragon at any time (teleport command, later knockback or death) by the same correction message.
- In singleplayer and for the host's own dragon, the server simulates the dragon directly (nothing to check).

### Move check

For each report the server compares with the last accepted state:

- distance moved ≤ (fastest speed of that dragon type × 1.5) × time between reports + 3 m slack;
- body centre not buried in loaded terrain (voxel value at the body centre below −1.5; skipped where the server has not loaded the voxels).

Time between reports comes from the client's own tick numbers in the report (so late or bunched packets are not punished), but never counts less than the server's own time since the last accepted report minus one second (a client cannot claim more time passed than really did).

A failed check sends a correction. Corrections carry a **sequence number**; the client applies it (teleport) and puts that number in every later report. The server ignores reports that carry an older number (they were sent before the client saw the correction). Rejections are counted per player (`net` command shows them).

Not checked yet (later phases): flapping without stamina (Phase 5), going through other creatures.

## Messages

All RPCs live on `Session`. Channel 0 is reliable and ordered, so a spawn always arrives before its despawn.

| Message | Direction | Delivery | Content |
|---|---|---|---|
| `hello` | client → server | reliable | protocol version, name, dragon type |
| `welcome` | server → client | reliable | seed, server tick, world time, your dragon's id, spawn position and heading |
| `refused` | server → client | reliable | reason (version mismatch, unknown dragon type); then disconnect |
| `spawn_dragon` | server → client | reliable | id, owner peer, name, dragon type, state |
| `despawn_dragon` | server → client | reliable | id |
| `dragon_kind` | server → all | reliable | id, body species, elements (Phase 31: a hybrid, sent with `spawn_dragon` too; a player taking over its young) |
| `snapshot` | server → client | unreliable ordered (channel 1), 20 per second | server tick + packed states of the dragons that client can see |
| `report_move` | client → server | unreliable ordered (channel 2), every physics tick (60/s) | client tick, correction number, packed state of own dragon |
| `correct` | server → client | reliable | correction number, state |
| `sync_time` | server → client | reliable, every 10 s | world time |
| `request_teleport` | client → server | reliable | position (debug `tp` on a client) |

`DragonState` packs as: id u32, position 3×f32, velocity 3×f16, heading f16, look yaw and pitch 2×f16, mode u8, flags u8 = 30 bytes. A snapshot with 10 dragons is ~300 bytes; 20 per second is ~6 KB/s per client. A report is ~40 bytes, ~2.4 KB/s up (plus UDP/ENet headers).

## Seeing other dragons (interpolation)

Remote dragons (other players on a client; remote players on the server) are **puppets**: `Dragon.simulated = false`, no movement rules, no collision moves. Their states go into a `StateBuffer` stamped with *local* tick numbers (converted by `RemoteClock` from the sender's ticks), and each physics tick the puppet is set to the interpolated state at `now − delay`:

- client puppets: delay 6 ticks (100 ms; two snapshot gaps);
- server puppets of remote players: delay 3 ticks (reports come every tick).

If the buffer runs dry, the puppet carries on along its last velocity for at most 0.25 s, then stops. Physics interpolation smooths between ticks as for the local dragon. Mode, flapping and look direction are taken from the nearest older state; the animator then animates puppets exactly like the local dragon.

Snapshots are built from the server's node positions, so a remote player's dragon is seen by other clients about 150 ms + network delay behind. Fine for flying around; combat (Phase 7) may need hit checks against the shooter's view.

## Range (interest)

Each client is told only about dragons within **1500 m** of its own dragon (spawn), and forgets them past **1700 m** (despawn) so a dragon at the border does not flicker. Checked when snapshots are built. The host and singleplayer see everything locally. ~~The server keeps a `VoxelViewer` on every remote player's dragon.~~ Removed in Phase 5: `VoxelLodTerrain` loads full detail round one viewer only, so the server answers terrain questions with `World.terrain_sdf` (formula + edit log) instead; see `docs/design/vitals.md`, "Server terrain".

## Join, leave, late join

1. Client connects and sends `hello`.
2. Server checks the protocol version and dragon type, picks a spawn point (on land near the world centre, spread round a 20 m circle per player), creates the dragon (a puppet on the server), replies `welcome`.
3. Client builds the world from the seed, creates its own dragon (simulated) at the spawn point, and starts reporting. Its dragon waits for terrain as in Phase 2.
4. At the next snapshot the interest check sends `spawn_dragon` for everything near it — this is all a late joiner needs for now (terrain edits join this list in Phase 4).
5. Leave: the server removes the dragon and sends `despawn_dragon` to everyone who could see it. A client whose server goes away logs it and quits (no menu yet); in a scenario the scenario decides.

## Ticks and time

`Session.tick` counts physics ticks (60/s) from the start of the session on every machine. Snapshots carry the server tick; reports carry the client tick; `RemoteClock` keeps a smoothed offset (snaps when off by more than half a second). The world clock is set from `welcome` and re-sent every 10 s.

## Dedicated server

`tools/server.sh [--port=…] [--seed=…]` runs headless with no window, camera or local player. Frame rate is capped at 60 so it does not spin a CPU core. Terrain loads only around players.

## Debug commands

`net` (mode, peers, tick, bytes, rejected moves), `players` (list with positions), `tp` on a client asks the server (no permission check yet — the console is not reachable by players; cheat permissions come with options in Phase 12).

## Tests

- Unit: `NetConfig`, `DragonState` (pack/unpack, interpolate), `StateBuffer`, `RemoteClock`, `MoveCheck`, `Interest`.
- All existing scenarios keep running in singleplayer (through the local server).
- `tools/run_mp_test.sh`: one headless dedicated server and two headless bot clients run `tests/multiplayer/mp.gd`. The server script directs the bots by RPC: join, late join, fly, see each other at the right place, server teleport (correction), a cheating teleport that gets refused, out of range and back, leave. Part of `tools/check.sh`.

## Later

- Steam / relays, NAT punch-through (DECISIONS: ENet by IP for now).
- Lag-compensated hit checks for combat.
- Delta compression of snapshots if bandwidth becomes a problem (many NPCs in Phase 6/9 will use the same snapshot and interest code).
