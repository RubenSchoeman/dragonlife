# Playing as a human

[← Wiki home](README.md)

Instead of a dragon you can play a human: a soldier on foot. Choose **Play as: Human** on the New game or Join page of the start menu (from the command line: `tools/run.sh -- --body=human`).

This is new and still growing: fighting other players' dragons comes next.

## Where you start

You start outside the gate of the nearest castle its people still hold, and when you die you come back after a few seconds at the gate of the held castle nearest where you fell. With no castle within 3 km you start at the world's spawn point. A castle whose people were all killed is a ruin and is no home.

The castle's people are on your side: they do not raise the alarm or shoot at you. Animals do see you: wolves may hunt you, deer run.

## Moving

| | Human | Adult dragon (for comparison) |
|---|---|---|
| Walk | 1.6 m/s | 5 m/s |
| Run (hold sprint) | 5.5 m/s, 8 stamina a second | 11 m/s |
| Jump (the flap key) | about 0.6 m, 6 stamina | takes off |
| Swim | 1.4 m/s (2 stamina a second), 2.4 m/s sprinting (10 a second) | 4 m/s |

The same keys as a dragon's: move, look with the mouse, sprint to run, the flap key jumps (in water it swims up), the dive key swims down. Out of stamina you are exhausted: no running, no jumps, until it comes back to a quarter. The camera sits closer than a dragon's; zoom it with the mouse wheel.

## Riding a horse

The horses in a castle's stable are tame. Walk up to one (within 3 m) and press the use key (`E`, the dragon's dig key) to get on; press it again to get off. Wild horses out on the plains will not let you ride them.

| | On foot | On a horse |
|---|---|---|
| Move keys | walk 1.6 m/s | trot 6.75 m/s |
| Sprint | run 5.5 m/s (8 stamina a second) | gallop 15 m/s, no stamina: the horse does the running |
| Jump | about 0.6 m | no jumping |
| Turning | at once | the horse turns at its own pace and goes the way it faces |
| Water | swims | wades no deeper than about 0.9 m; it stops at deep water |

- A horse you take from a stable is yours: the castle has one fewer (it breeds another in time). Get off and the horse stands where you left it, grazing; you can get on it again. Your blows never hurt it.
- Hits on you while you ride mostly fall on the horse (70 %), the rest on you. The HUD shows the horse's health after your weapon. When the horse dies you are thrown off: a gallop's fall costs about a quarter of your health, standing still none.
- From the saddle the sword and spear reach 1.2 m farther, down to an animal at the horse's feet. The bow works on a horse; the crossbow does not (no reloading in the saddle).
- The **lance** is for riding only: hold the left mouse button to couch it, and gallop at your foe. At 9 m/s or faster the first animal or dragon the tip meets is struck once (30 at a full 15 m/s gallop, less slower), then the lance comes up; let go and couch it again after 1.5 s. At a trot it does nothing.
- Quit while riding and you are back in the saddle when you load.

## Weapons

You carry a sword with a shield, a spear, a bow, a crossbow and a lance. The next-weapon key (`X`) takes up the next one; it takes half a second before you can strike with it. The key skips a weapon you cannot use now (the lance on foot, the crossbow on a horse). The HUD shows what you hold and what it is doing.

<!-- table:weapons -->
| Weapon | Used | Left mouse | Right mouse (hold) | Damage | Reach | Time between | Stamina |
|---|---|---|---|---|---|---|---|
| **Bow** | on foot and on a horse | hold to draw (full in 1 s), let go to loose; under 30 % nothing flies | — | 10 at a full draw | flies 50 m/s at a full draw | — | 4 |
| **Crossbow** | on foot only | a press shoots | — | 22 | flies 70 m/s | reloads in 3 s | 3 |
| **Lance** | on a horse only | hold to couch it; at 9 m/s or faster the first thing the tip meets is struck once | — | 30 at a full gallop | 3.2 m | 1.5 s after a strike | 5 |
| **Spear** | on foot and on a horse | a thrust (20° each side) | 35 % less from in front (45°), 5 stamina a blocked hit | 18 | 2.6 m | 1.1 s | 10 |
| **Sword and shield** | on foot and on a horse | a swing (55° each side) | 70 % less from in front (65°), 4 stamina a blocked hit | 14 | 1.6 m | 0.8 s | 8 |
<!-- /table -->

A half-drawn bow shoots slower and weaker (a 50 % draw: 75 % speed and damage). Aim with the camera: shots fly where the screen centre looks, and arrows drop with distance. While you block or draw a bow you walk, you do not run. You cannot fight while swimming.

Your blows and shots hurt animals and dragons (another player's dragon only when the world allows player fights), never the castle's people, their catapults or their horses. Blocking works against animals' bites; dragons fighting human players comes later.

## Staying alive

A human has health (60), food, water and stamina, but no ability bar. Food and water run down as a dragon's do. Hold the eat key by food lying on the ground to eat it, or in water to drink.

Falls hurt: landing faster than 9 m/s hurts, 18 m/s kills (a fall of about 8 m).

## Saves

The save remembers what you played last and loads it. Playing a human does not end your dragon's life: your dragon waits in the save where it was, and your human too.
