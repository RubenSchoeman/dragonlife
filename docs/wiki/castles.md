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
| Style | Built in (most first) | Size | Walls | Towers (high) | Keep | Garrison (coming) | Catapults (coming) |
|---|---|---|---|---|---|---|---|
| **Stone castle** | Coast, Plains, Forest | 56 m | 9 m | 4 corner, 1 on each side, 2 by the gate (14 m) | 20 m | 6 archer, 10 footman, 2 knight | 2 |
| **Fort** | Forest, Coast, Plains | 40 m | 7 m | 4 corner (10 m) | 13 m | 3 archer, 6 footman | — |
<!-- /table -->

## Coming later

Castles are held by **humans**. Come within about 600 m of a castle and its garrison is there: footmen walking about the courtyard, archers on the walls (they fight with their bows later; for now they keep watch). A footman who sees you shouts, and the castle comes for you; they come out by the gate and down its ramp. Kill them and they stay dead, also after saving and loading and for every player: a castle's garrison does not grow back yet. Still to come: archers that shoot, catapults in the courtyard and knights on horses. A castle near your nest will **raid** it every few days until every human there is dead, and walls can be broken into ruins.

## Console

| Command | What it does |
|---|---|
| `castles [radius]` | The castles near you (6 km unless you give a radius), nearest first, with distance and direction |
| `tpcastle [id\|nearest] [yard\|wall\|tower\|gate\|above]` | Go to a castle: its courtyard (the default), a wall top, a tower top, outside the gate, or 60 m above it |
| `castle info [id]` | A castle's style, pieces, spots and whether it is loaded |
