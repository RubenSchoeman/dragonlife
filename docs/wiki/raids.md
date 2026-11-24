# Raids on your nest

A [castle](castles.md) does not leave a dragon's nest in peace. Build a nest near one and every few days its soldiers come for your eggs, your young and your mate. Clear the castle and the raids stop for good.

## Who raids you

- A **built nest** within **1.5 km** of a **held castle** (anyone still alive in it) is that castle's target. An empty nest counts too: it is still your home.
- With several castles in range only the **nearest** raids the nest. Clear it and the next one in range takes over.
- A raid comes every **2–4 in-game days** (40–80 minutes at the normal day length). A new nest gets the same 2–4 days of peace first. A long time away (the server off, the clock sped up) brings one raid, not a pile of them.
- How many come depends on **your level** (for a pair's nest, the higher of the two) and the world's **raids** setting (see [Survival](survival.md)). A castle always keeps a quarter of its people at home, so a castle short of men sends fewer.

<!-- table:raids -->
| Your level | From a fort (easy / normal / hard) | From a stone castle (easy / normal / hard) | A full Fire mate alone at home (normal) |
|---|---|---|---|
| 1 | 2 / 3 / 5 | 2 / 3 / 5 | fort: drives them off, stone castle: drives them off |
| 2 | 2 / 4 / 5 | 2 / 4 / 5 | fort: drives them off, stone castle: drives them off |
| 5 | 2 / 4 / 6 | 2 / 4 / 6 | fort: drives them off, stone castle: drives them off |
| 6 | 2 / 5 / 7 | 2 / 5 / 7 | fort: loses, stone castle: loses |
| 10 | 3 / 6 / 8 | 3 / 6 / 8 | fort: loses, stone castle: loses |
| 15 | 3 / 7 / 9 | 3 / 7 / 10 | fort: loses, stone castle: loses |
| 20 | 4 / 8 / 9 | 4 / 8 / 12 | fort: loses, stone castle: loses |
| 30 | 5 / 9 / 9 | 5 / 11 / 16 | fort: loses, stone castle: loses |
| 50 | 8 / 9 / 9 | 8 / 16 / 17 | fort: loses, stone castle: loses |
| 100 | 9 / 9 / 9 | 14 / 17 / 17 | fort: loses, stone castle: loses |
<!-- /table -->

The party is made of the castle's footmen first, then archers, riders and knights. Catapults and spare horses never come.

## The war horn

An in-game hour before a raid (about 50 s) you hear a **war horn** from the castle's direction. A line on screen names the castle and the way ("A war horn sounds from the fort to the north-east. Raiders are coming to your nest."), and your **home marker** turns red with a crossed sign and "Raid!". It stays so until the raid is over. Only the nest's own players hear the horn.

## When you are near: the march

If you (or your partner) are within **600 m** of the nest when the raid comes, the raiders **march out of the castle's gate** and run straight at your nest (riders canter). At the nest they attack, in this order:

1. your **eggs and young**,
2. your **mate**,
3. **you** or your partner, if you are within 60 m of the nest.

Soldiers fight as they do at their castle: archers shoot, riders and knights charge. A raider ignores any other dragon unless it comes right up to it.

**Do not stand idle at the nest.** Three footmen kill an adult who does not fight back in well under a minute. Meet them on the way, burn them as they come, and bite the stragglers.

They **turn for home** when:

- half of them are dead,
- they have struck down as many eggs and young as there are raiders,
- nothing is left at the nest to attack, or
- they have been there 6 in-game hours.

Survivors walk back into their castle and are part of its garrison again. Every raider you kill is one fewer in the castle, and gives the usual kill XP. If everyone leaves the area (900 m), the raiders are simply home.

### A nest up an ancient tree

Archers and catapults cannot reach a nest in an [ancient tree's crown](world.md#ancient-trees). Footmen and knights come anyway: they run to the trunk and climb it, slowly (about three and a half minutes to the top), and come out on the crown floor to fight. Archers wait below. You can fight them on the crown floor, or meet them on the way up.

## When you are away

If nobody is within 600 m of the nest at raid time, no soldiers are seen; the fight is worked out at once. The party is weighed against your **mate** at the nest: their health and damage against the mate's, with the mate counting four times because it fights at home. With no mate, nobody stands in their way.

- **The mate wins:** about half the raiders fall and are gone from the castle for good. The mate is hurt, the more the closer the fight. A full mate loses about a quarter of its health to three footmen.
- **The raiders win:** they take **one egg or young** (the youngest; the egg laid last goes first). The mate loses half its health but is never killed: it keeps at least a tenth. Some raiders may fall.

A mate at home **heals** between raids, so it is whole again by the next one. As the table shows, a full mate holds off the raids of a young dragon (up to level 5) but not the bigger parties that come after. By then it is time to clear the castle.

You are told at once if you are in the game ("Raiders from the fort came to your nest while you were away: an egg was lost."), otherwise the next time you join.

When you are away, a mate guarding a nest up an ancient tree holds out against twice the party it would on the ground.

## Making the raids stop

- **Clear the castle**: kill every human in it (see [Castles](castles.md), "Clearing a castle"). A cleared castle never raids again. If another held castle is within 1.5 km, it takes over.
- Build your nest **more than 1.5 km from any castle**.
- On a world of your own, the **raids** setting changes their size; `0` turns raids off (see [Survival](survival.md) and [Console commands](console.md)).

## Console

| Command | What it does |
|---|---|
| `raid info` | Your nest's raider, the next raid, the party's size, and a party that is out |
| `raid warn` | The war horn now; the raid an in-game hour later |
| `raid now` | The raid now (more than 600 m from the nest: worked out at once, as while you are away) |
| `raid off` | Raids off for the world (the `raids` setting to 0); a party that is out turns for home |
| `raid on [ratio]` | Raids back on, at the size they had (or `ratio`) |
