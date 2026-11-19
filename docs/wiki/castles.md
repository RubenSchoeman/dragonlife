# Castles

[← Wiki home](README.md)

Humans build stone castles on dry, gentle ground in the plains, forests and along the coast. Like everything else in the world they come from the **seed**: the same seed always has the same castles in the same places, and every player sees them. They stand at least 400 m from every dragon species' nest and from every wild dragon's lair, and at least 500 m from each other; in a typical world there is one every few kilometres.

## What a castle looks like

- A **stone base** (plinth) as wide as the castle, raised over the highest ground under it. On sloping ground its low side is a wall of its own.
- **Curtain walls** with battlements, thick enough to land and walk on.
- **Towers** at the corners (and, for big castles, along the sides and by the gate), with flat battlemented tops.
- A **gatehouse** in the middle of one side: an opening under a half-raised portcullis, with a stone ramp down to the ground.
- The **keep**, the tallest building, at the back of the courtyard, with a pointed roof.
- The **courtyard**: the open ground inside the walls.

No trees or bushes grow on a castle. Animals cannot climb the stone base or pass the walls; people walk in and out by the gate. You can land on the walls, towers and the keep's roof, and walk in through the gate. Castles can be seen from far away while flying (how far follows the view distance option).

## Styles

<!-- table:castles -->
| Style | Built in (most first) | Size | Walls | Towers (high) | Keep | Garrison | Catapults | Horses |
|---|---|---|---|---|---|---|---|---|
| **Stone castle** | Coast, Plains, Forest | 56 m | 9 m | 4 corner, 1 on each side, 2 by the gate (14 m) | 20 m | 6 archer, 10 footman, 2 horse archer, 2 knight, 2 rider | 2 | 8 |
| **Fort** | Forest, Coast, Plains | 40 m | 7 m | 4 corner (10 m) | 13 m | 3 archer, 6 footman, 1 knight, 2 rider | — | 5 |
<!-- /table -->

## Garrisons

Castles are held by **humans**. Come within about 600 m of a castle and its garrison is there: footmen walking about the courtyard, archers on the walls, riders and knights on their horses, the other horses at the stable. They spot you, shout, come out by the gate and fight; killed ones stay dead. See [Humans](humans.md).

## Breaking walls

Every wall piece, tower, the gatehouse and the keep can be broken on its own. A broken piece falls into a low heap of **rubble** you can walk and land on, and the way through is open.

| What | Against stone |
|---|---|
| Claws | half their damage (an adult breaks a fort's wall piece in ~25 strikes) |
| Fire breath | all of it (20 a second) |
| Frost breath | 60 % |
| Water jet | 30 % |
| Rock spit | double, to every piece in the splash (a fort's wall piece in 4 shots) |
| Bites, arrows | nothing |

Broken walls stay broken: they are saved with the world, and in multiplayer every player sees the same rubble.

Health: a stone castle's wall piece 400, tower 700, gatehouse 300, keep 1200; a fort's 300, 500, 220, 800. Shots no longer fly through walls (but a castle's own archers and catapults still shoot out over theirs).

**Anyone standing on a piece that breaks falls** onto the rubble: a fall of more than 2.5 m costs 10 % of their health per metre past that (an archer falling off a fort wall onto the rubble loses about a third). A human killed by the fall counts as your kill.

## Clearing a castle

Kill **every human** of a castle (footmen, archers, riders, knights; catapults and horses do not count) and it is **cleared**: a ruin for good. Every dragon within about 600 m gets a message and XP on top of the kills: **200** for a fort, **400** for a stone castle. The stable's horses run off wild; catapults stand without crew. Nobody ever comes back to a cleared castle, also after saving and loading.

## Survivors fill it up again

A castle you leave with **anyone alive** fills up again, slowly: every in-game day it gains **one human for every 4 still there** (a part group counts: 1–4 left, one a day; 5–8, two a day). Footmen and archers come back first, then the riders (each bringing a horse while the stable is short), **knights last**; then the stable's spare horses. Broken catapults and broken walls do not come back. It goes on while you are away, and the clock is saved. `garrison` shows "regrowing N a day".

## Raids on your nest

A built nest within **1.5 km** of a held castle (anyone still alive in it) is that castle's target; with several castles in range, only the nearest raids it. Every **2–4 in-game days** it sends a raid; a new nest gets the same 2–4 days of peace first. How big a raid is depends on your level and the world's raids setting (see [Survival](survival.md)).

An in-game hour before a raid (about 50 s) you hear a **war horn** from the castle's direction, a line on screen tells you which castle and which way ("A war horn sounds from the fort to the north-east"), and your **home marker** turns red with a crossed sign and "Raid!" until the raid is over. The raid timer is saved with the world.

When the raid comes and you (or your partner) are within 600 m of the nest, the raiders **march out of the castle's gate** and go straight for your nest. There they attack, in this order: your **eggs and young**, then your **mate**, then **you** (or your partner) if you are within 60 m of the nest. Soldiers fight as they do at the castle: archers shoot, riders and knights charge. A raider ignores other dragons unless one comes right up to it.

They **turn for home** when half of them are dead, when they have struck down as many eggs and young as there are raiders, when nothing is left at the nest to attack, or after 6 in-game hours there. Survivors walk back into their castle and are part of its garrison again; every raider you kill is one fewer in the castle (with the usual kill XP). If everyone leaves the area (900 m), the raiders are simply home. While a raid party is out, the home marker keeps its raid sign.

### While you are away

When nobody is within 600 m of the nest at raid time, no soldiers are seen: the fight is worked out at once. The raid party (the soldiers the castle has free) is weighed against your **mate** at the nest: their health and damage against the mate's, the mate counting double because it fights at home. With no mate (or a partner who is away too) nobody stands in their way.

- **The mate wins:** about half the raiders fall and are gone from the castle for good; the mate is hurt, the more the closer the fight.
- **The raiders win:** they take **one egg or young** (the youngest; an egg laid last goes first), the mate loses half its health (it is driven off, never killed: it keeps at least a tenth), and some raiders may fall.

At full health a mate beats a level-1 raid (three footmen) but comes out badly hurt, and a hurt mate loses the next one: come home between raids. You are told at once if you are in the game ("Raiders from the fort came to your nest while you were away: an egg was lost."), otherwise when you next join.

Clear the castle and its raids stop for good (the next held castle in range, if any, takes over).

## Console

| Command | What it does |
|---|---|
| `castles [radius]` | The castles near you (6 km unless you give a radius), nearest first, with distance and direction |
| `tpcastle [id\|nearest] [yard\|wall\|tower\|gate\|above\|stable]` | Go to a castle: its courtyard (the default), a wall top, a tower top, outside the gate, 60 m above it, or across the courtyard from the stable |
| `castle walls [id]` | Each piece of a castle (number, kind, side) and its health; rubble marked |
| `castle hit <piece> <amount>`, `castle break <piece\|all>` | Damage or break a piece of the nearest castle (server) |
| `castle clear` | You kill every human of the nearest castle (within 600 m): cleared, with the XP (server) |
| `raid [info\|warn\|now]` | Your nest's raider, its next raid, the party's size and a party that is out; `warn`: the war horn now (the raid an hour later); `now`: the raid now (server) |
| `castle regrow [days]` | Lets that many in-game days (1 by default) of regrowth pass at the nearest castle (server) |
| `castle info [id]` | A castle's style, pieces, spots and whether it is loaded |
