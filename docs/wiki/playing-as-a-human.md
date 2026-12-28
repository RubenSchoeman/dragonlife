# Playing as a human

[← Wiki home](README.md)

Instead of a dragon you can play a human: a soldier on foot. Choose **Play as: Human** on the New game or Join page of the start menu (from the command line: `tools/run.sh -- --body=human`).

Play a human to fight your friends' dragons in a multiplayer game (see [Humans against dragons](#humans-against-dragons)).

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

### Climbing an ancient tree

Walk into the trunk of an [ancient tree](world.md#ancient-trees) and you hold on. Forward climbs, back climbs down, left and right go round the trunk; with no key held you hang on. Climbing is slow: about 0.7 m a second, some three and a half minutes to the crown. You crawl over the roots and past the limbs on the way. Where the trunk swells out into the great fork under the crown you cannot crawl over the overhang: keep pressing forward and you haul yourself up through it and come out standing on the crown floor. The jump key lets go (and you fall). No climbing on a horse.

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
| **Bow** | on foot and on a horse | hold to draw (full in 1 s), let go to loose; under 30 % nothing flies | — | 8 at a full draw | flies 50 m/s at a full draw | — | 4 |
| **Crossbow** | on foot only | a press shoots | — | 22 | flies 70 m/s | reloads in 3 s | 3 |
| **Lance** | on a horse only | hold to couch it; at 9 m/s or faster the first thing the tip meets is struck once | — | 30 at a full gallop | 3.2 m | 1.5 s after a strike | 5 |
| **Spear** | on foot and on a horse | a thrust (20° each side) | 35 % less from in front (45°), 5 stamina a blocked hit | 18 | 2.6 m | 1.1 s | 10 |
| **Sword and shield** | on foot and on a horse | a swing (55° each side) | 70 % less from in front (65°), 4 stamina a blocked hit | 14 | 1.6 m | 0.8 s | 8 |
<!-- /table -->

A half-drawn bow shoots slower and weaker (a 50 % draw: 75 % speed and damage). Aim with the camera: shots fly where the screen centre looks, and arrows drop with distance. While you block or draw a bow you walk, you do not run. You cannot fight while swimming.

Your blows and shots hurt animals and dragons (another player's dragon only when the world allows player fights), never the castle's people, their catapults or their horses, nor other human players. Blocking works against animals' bites and dragons' blows and breath.

## Humans against dragons

A dragon's bite, claw strike, breath and shots hurt a human player: a wild or NPC dragon's always, another player's dragon only when the world allows player fights. A raised shield (or spear) facing the dragon takes its share of a bite, a claw or a breath; a fire breath sets you burning for a few seconds after. On a horse most of a blow falls on the horse (70 %); when the horse dies you are thrown.

How a lone human with a bow fares (a fire dragon, full draws; the console's `balance humans [species]` prints it for any species):

| Dragon | Health | Arrows to kill | Seconds of bow fire | Its bites and claws to kill you | Behind a shield | Its breath kills you in |
|---|---|---|---|---|---|---|
| Juvenile | 45 | 6 | 8 | 7 | 21 | 6 s |
| Adolescent | 70 | 9 | 13 | 4 | 13 | 4 s |
| Adult | 100 | 13 | 18 | 3 | 10 | 3 s |

So a juvenile is a fair fight you win if you keep your distance; an adult that reaches you kills you in three blows. Against an adult keep moving, ride, use the crossbow (22 a bolt) or the lance, and bring friends.

A dragon's **tail sweep** shoves you back, and its **wing gust** blows you back and **knocks you down** for up to two seconds: you lie on your back (a "Knocked down" icon shows how long), your keys and weapons do nothing, then you get up. On a horse the gust throws you off first (the fall hurts at a gallop) and the horse bolts. Keep out of the cone in front of a dragon when its wings rise.

Wild dragons do not (yet) come after a human on their own; a dragon played by a friend will.

## XP

A human earns XP and levels as a dragon does (the bar under your health bars), from:

- animals you kill (as a dragon gets for them),
- dragons you kill (80 × the dragon's size: an adult 80, a juvenile 40),
- each whole in-game day you stay alive (20).

Your XP is your record as a soldier: you keep it when you die (the day count starts again). Humans have no upgrades to spend it on yet. A dragon that kills a human player gets the XP of killing a castle footman.

## Staying alive

A human has health (60), food, water and stamina, but no ability bar. Food and water run down as a dragon's do. Hold the eat key by food lying on the ground to eat it, or in water to drink.

Falls hurt: landing faster than 9 m/s hurts, 18 m/s kills (a fall of about 8 m).

## Saves

The save remembers what you played last and loads it. Playing a human does not end your dragon's life: your dragon waits in the save where it was, and your human too.
