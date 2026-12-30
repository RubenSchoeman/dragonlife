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
| Style | Built in (most first) | Size | Walls | Towers (high) | Keep | Garrison | Catapults | Horses | Farms |
|---|---|---|---|---|---|---|---|---|---|
| **Stone castle** | Coast, Plains, Forest, Redwood forest | 56 m | 9 m | 4 corner, 1 on each side, 2 by the gate (14 m) | 20 m | 6 archer, 10 footman, 2 horse archer, 2 knight, 2 rider | 2 | 8 | 2–3 |
| **Fort** | Forest, Redwood forest, Coast, Plains | 40 m | 7 m | 4 corner (10 m) | 13 m | 3 archer, 6 footman, 1 knight, 2 rider | — | 5 | 1–2 |
<!-- /table -->

Each castle has a few **farms** round it (the Farms column); see [Farms](farms.md).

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

Farms break too, and timber burns faster than stone: see [Breaking a farm](farms.md#breaking-a-farm).

Broken walls stay broken: they are saved with the world, and in multiplayer every player sees the same rubble.

Health: a stone castle's wall piece 400, tower 700, gatehouse 300, keep 1200; a fort's 300, 500, 220, 800. Shots no longer fly through walls (but a castle's own archers and catapults still shoot out over theirs).

**Anyone standing on a piece that breaks falls** onto the rubble: a fall of more than 2.5 m costs 10 % of their health per metre past that (an archer falling off a fort wall onto the rubble loses about a third). A human killed by the fall counts as your kill.

## Clearing a castle

Kill **every human** of a castle (footmen, archers, riders, knights; catapults and horses do not count) and it is **empty**, not yet a ruin: dragons near get the message "Every soldier of the fort is dead. Its farms will send new ones." An empty castle sends no raids and no sallies, and its stable keeps its horses.

Kill (or scare off for good) **every farmer of its farms** too, and it is **cleared**: a ruin for good. Every dragon within about 600 m gets a message and XP on top of the kills: **200** for a fort, **400** for a stone castle. The stable's horses run off wild; catapults stand without crew. Nobody ever comes back to a cleared castle, also after saving and loading. Worlds saved before this rule keep their ruins: their farms stand empty.

## Survivors fill it up again

A castle you leave with **anyone alive** fills up again, slowly: every in-game day it gains **one human for every 4 still there** (a part group counts: 1–4 left, one a day; 5–8, two a day). Footmen and archers come back first, then the riders (each bringing a horse while the stable is short), **knights last**; then the stable's spare horses. Broken catapults and broken walls do not come back. It goes on while you are away, and the clock is saved. `garrison` shows "regrowing N a day".

## Farms send recruits

A castle short of soldiers, or empty, also gets **recruits from its farms**: each farm with **at least 2 farmers** sends one a day. Recruits fill footmen first, then archers; riders and knights only once the castle has 4 people again. Near a player a recruit **walks up the road** from the farm into the courtyard (kill it on the way and nothing is gained); away from everyone it is counted at once. An empty fort with two farms is full again in about **3½ days** (the farms' recruits, then its own regrowth once people are back); with one farm about 5 days.

## Food

A castle's soldiers **eat from its store** every in-game hour: footmen, archers and riders 6 food a day each, knights and horse archers 7 (horses graze; farmers eat at home). A fort's 12 eat 73 food a day, a stone castle's 22 about 136. They eat the good the store holds most of first. One working farm feeds a fort; a stone castle needs two of its farms.

A castle starts with **3 days of food** in its farms' crops, and its farms' carts bring more twice a day (see [Farms](farms.md#carts-to-the-castle)). While nobody is near, the farms are worked out before the castle eats, so their carts still count.

When the store runs dry the castle goes **hungry**: how well fed it is falls over about a day (one bad day does not starve it, two days of nothing do). A starving castle **refills four times slower**: survivors regrow and farms send recruits at a quarter of the pace. **Burn its farms and you starve it.** A hungry castle also pays more for food (`prices`). A fort with no farms left eats its stock bare in about 3 days and starves on the fourth.

## The castle's purse

Every castle keeps a **purse** (a fort starts with 400 coin, a stone castle 800). It pays its farms for each load they bring, at its own prices, and takes their rent each evening (see [Farms](farms.md#coin-and-prices)). In multiplayer every player near a castle sees its store, purse and how well fed it is, and `prices` works the same for them.

## Raids on your nest

A held castle within **1.5 km** of your built nest sends a raid every **2–4 in-game days**: a war horn an hour before, then soldiers who march on the nest and go for your eggs, young and mate. While you are away the fight is worked out against your mate. Clear the castle and its raids stop for good. The whole story, with raid sizes by level, is on [Raids on your nest](raids.md).

## Console

| Command | What it does |
|---|---|
| `castles [radius]` | The castles near you (6 km unless you give a radius), nearest first, with distance and direction |
| `tpcastle [id\|nearest] [yard\|wall\|tower\|gate\|above\|stable]` | Go to a castle: its courtyard (the default), a wall top, a tower top, outside the gate, 60 m above it, or across the courtyard from the stable |
| `castle walls [id]` | Each piece of a castle (number, kind, side) and its health; rubble marked |
| `castle hit <piece> <amount>`, `castle break <piece\|all>` | Damage or break a piece of the nearest castle (server) |
| `castle food [id]` | (Server) what a castle's soldiers eat a day, the food in its store and how long it lasts, how well fed it is and its refill pace |
| `castle hunger <0..1> [id]` | (Server) set how well fed a castle is (0 starving, 1 well fed) |
| `castle store [empty] [id]` | (Server) what a castle's store holds and its purse; `empty` takes every good out |
| `castle clear` | You kill every human of the nearest castle (within 600 m) and its farms' farmers: cleared, with the XP (server) |
| `raid [info\|warn\|now\|off\|on]` | Your nest's raider and next raid; the horn now; the raid now; raids off or on for the world (see [Raids](raids.md)) |
| `castle regrow [days]` | Lets that many in-game days (1 by default) of regrowth pass at the nearest castle, slower while it is hungry (server) |
| `castle levy [id]` | Held, empty or cleared; its farms' farmers, the recruits on their way and when the next one comes (server) |
| `castle info [id]` | A castle's style, pieces, spots and whether it is loaded |
