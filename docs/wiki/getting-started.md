# Getting started

[← Wiki home](README.md)

## Running the game

From a release folder:

- **Linux:** `./DragonLife.x86_64`
- **Windows:** `DragonLife.exe` (Windows may warn about an unknown publisher: choose "More info", then "Run anyway")

From the source code, run `tools/setup.sh` once, then `tools/run.sh`.

## The start menu

- **New game** starts a new world:
  - **World name**: the save's name.
  - **Seed**: the number the world is made from. Leave it empty for a random world. Any text works too: "dragons" is always the same world.
  - **Your name**.
  - **Play as**: *Dragon*, or *Human*, a soldier on foot who starts at a castle gate (see [Playing as a human](playing-as-a-human.md)).
  - **Dragon**: your species, when you play a dragon (see [Dragon species](dragon-species.md)).
  - **Start as**: *Egg* (the whole life, recommended) or *Adult*.
  - **Mode**: *Survival*, or *Creative* (no hunger, thirst, stamina cost or damage: you cannot die).
  - **Difficulty**: *Easy*, *Normal* or *Hard* (see [Survival](survival.md#difficulty)).
  - **Players**: alone, or *Host: others may join* (see [Multiplayer](multiplayer.md)).
- **Load game** lists your saves with species and age. You can play or delete each.
- **Join a game** connects to someone else's game (you choose *Play as* there too).
- **Options**: sound, picture, game settings and key bindings (see [Options and saves](options-and-saves.md)).

## Your first life

1. **The egg.** You start as an egg in your species' nest. Your mother stands guard nearby. You cannot move, but the movement keys rock the egg, and each rock takes a second off the hatching time. The HUD counts down to hatching (about 2 minutes, much less if you keep rocking).
2. **The hatchling.** You hatch small, weak and hungry. Your mother flies out and brings food back to the nest. Walk to it and hold **F** to eat. The nest is always within about 120 m of water: walk there and hold **F** with your head at the water to drink. Hatchlings can fly, but their wings tire very fast.
3. **The juvenile** (after about 40 minutes). You are bigger, can fly a little longer, and your ability starts to work. Your mother still feeds you, so this is the time to explore close to home. Stay away from wild adult dragons: they will attack you.
4. **The adolescent** (after about 1 h 40 min). Your mother stops feeding you and leaves. Hunt for yourself (see [Food and hunting](food-and-hunting.md)).
5. **The adult** (after about 3 hours). Full size and strength. Now you can build a nest, court a mate and raise young (see [Nests and family](nests-and-family.md)).

In single player you can speed up the in-game time with **]** (up to ×8) so you grow faster. See [Survival](survival.md#time).

## The HUD

- **Bottom centre**, from the top:
  - **Status icons** while something is on you, each with a ring and the seconds left: burning (flame), frozen (snowflake), wet (drop), slowed (snail), carrying (with how much of your strength the load takes), exhausted (the ring fills as your stamina comes back), knocked down (a human player, after a dragon's wing gust) and the hunt sense (dim while it charges back).
  - **Health** (red, with the numbers) and **stamina** (yellow; blinks "Exhausted" when it runs out).
  - The **action bar**: bite, claw, your **ability** in the big circle in the middle, dig and display, each with its key under it. A dark sweep shows when a bite, claw strike, shot or display can be used again. The ability circle shows your element and its ring is your ability bar: it drains as you use it. The icon dims when the bar is too low to use it.
  - **Food** (brown, left) and **water** (blue, right) as upright gauges at the two ends of the action bar. They blink when nearly empty.
  - The **XP bar** with your level in a badge at its right end.
- **Top centre:** the **scent compass**: what you smell of other dragons, and where north is. See [The scent compass](wild-dragons.md#the-scent-compass).
- **Top right:** the day and the hour. In single player there are also the time buttons.
- **Top left:** messages: nest reports, courtship, level-ups and warnings.
- **On screen:** a small green see-through circle marks your nest, always, even when you are next to it. When the nest is off screen, the circle sits at the edge of the screen in its direction. You can turn it off in Options.
- **Bottom right:** a quiet "Saved" after each autosave.

## Tips for a first life

- **Drink often.** Water runs out faster than food (20 minutes standing still, faster when you are busy).
- **Glide, don't flap.** Flapping eats stamina. Gliding is free and lets stamina recover. Climb, then glide.
- **Land gently.** Hitting the ground fast hurts, and a dive straight into the ground can kill. Hold **S** to brake before landing.
- **Eat your species' food.** It refills your ability bar too (see [Dragon species](dragon-species.md)).
- **Mind your size.** Wild dragons attack anything much smaller than themselves inside their territory. A juvenile should flee from adults and keep flying.
- **Use the hunt sense.** Press **H** to see animals nearby through hills and trees. Killing one it marked gives double XP.
- **Have young before you die.** If you have no living young, your line ends and you start again as a new egg.
