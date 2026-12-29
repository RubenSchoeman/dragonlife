# Levels and upgrades

[← Wiki home](README.md)

What your dragon does earns **XP**. XP gives **levels**, and each level gives an **upgrade point** to spend. Growing up is the big change in a life; levels are the smaller ones you choose. (A human player earns XP and levels too, but has no upgrades: see [Playing as a human](playing-as-a-human.md#xp).)

## Earning XP

<!-- table:xp -->
| Source | XP |
|---|---|
| Eating | 0.25 per point of food that goes into the food bar |
| Killing an animal | 0.5 per kg of its weight (at least 1, at most 50) |
| …marked by the hunt sense | ×2 the kill XP |
| Killing a human | ×1.25 an animal's of the same weight (a knight ×1.6 more) |
| Killing a dragon | 80 × its size (an adult 80, a juvenile 40) |
| Each in-game day alive | 20 |
| Growing into a new stage (hatching too) | 30 |
| An egg of your nest hatches | 25 |
| A young of your nest grows up and leaves | 150 |
<!-- /table -->

An egg earns XP only from days. Only players' dragons earn XP. The world setting `xp_gain` multiplies every gain, and 0 turns levelling off.

A typical dragon reaches level 2 about 20 minutes after hatching, and is about level 5 when it becomes an adult on day 9.

## Levels

<!-- table:levels -->
| Level | 2 | 3 | 5 | 10 | 20 | 30 | 50 | 75 | 100 |
|---|---|---|---|---|---|---|---|---|---|
| Total XP | 60 | 170 | 480 | 1620 | 4969 | 9370 | 20580 | 38194 | 59102 |
<!-- /table -->

After the last level XP still counts, but gives no more points. The XP bar under the vitals shows your level and the way to the next. A level-up says so on the HUD: "Level 3! You have 1 new upgrade point: press U to spend it."

## Upgrades

Press **U** to open the upgrade screen. It shows your level, XP and points, and one row per upgrade with its ranks, cost, and the number it changes "now → next". The game does not pause while it is open.

<!-- table:upgrades -->
| Upgrade | What it does | Each rank | Ranks | Cost a rank | From level |
|---|---|---|---|---|---|
| **Digger** | Broad claws for earth and rock: digs faster. | +15 % digging speed | 5 a tier, up to 100 | 1 point | 1 |
| **Endurance** | Stronger heart and wings: more stamina, and it comes back faster. | +10 % stamina and its recovery | 5 a tier, up to 100 | 1 point | 1 |
| **Heavy tail** | A heavier tail: the sweep (Z) hits harder and knocks further. | tail 12 % | 5 a tier, up to 100 | 1 point | 1 |
| **Inner fire** | A stronger ability: its damage and effect grow. | +10 % ability damage and effect | 5 a tier, up to 100 | 1 point | 1 |
| **Keen senses** | Sharper senses: the hunt sense (H) lasts longer and reaches further, and R targets from further away. | +20 % hunt sense time and reach | 5 a tier, up to 100 | 1 point | 1 |
| **Lean body** | Needs less: food and water drain more slowly. | −6 % food and water drain | 5 a tier, up to 100 | 1 point | 1 |
| **Long sweep** | A longer reach for the tail sweep (Z), and a wider patch of ground levelled. | sweep 8 % | 5 a tier, up to 100 | 1 point | 1 |
| **Night eyes** | Longer night vision (G): a charge lasts longer. | night 20 % | 5 a tier, up to 100 | 1 point | 1 |
| **Sleek Wings** | Smoother wings: keeps more speed when climbing out of a dive (a zoom climb). | −12 % drag in a zoom climb | 5 a tier, up to 100 | 1 point | 1 |
| **Storm wings** | Stronger wingbeats: the gust (V) blows harder and keeps what it knocks down on the ground longer. | gust 12 % | 5 a tier, up to 100 | 1 point | 1 |
| **Strong claws** | Harder bite and claws: more damage to animals and dragons. | +10 % bite and claw damage | 5 a tier, up to 100 | 1 point | 1 |
| **Strong Wings** | Broader wing muscles: climbs faster when flapping. | +15 % climb speed when flapping | 5 a tier, up to 100 | 1 point | 1 |
| **Tempest** | A longer gust (V): it reaches further. | tempest 8 % | 5 a tier, up to 100 | 1 point | 1 |
| **Tough hide** | Thicker scales: more health, it heals faster, and the dragon grows bigger. | +10 % health and healing, +3 % body size | 5 a tier, up to 100 | 1 point | 1 |
<!-- /table -->

Ranks of one upgrade add up: five ranks of Tough hide give +50 % health.

**Tough hide makes you bigger.** Each rank also grows your dragon by 3 % (body, wings, reach): five ranks make it 15 % bigger, and other players see it too. A bigger dragon reaches further but is also an easier target.

**Tiers.** Five ranks fill an upgrade's five pips green. You can keep going: the next rank turns the first pip orange, and when all five are orange the next tier starts in another colour (red, purple, blue and so on, 20 tiers in all). You can put every point you have into one upgrade. Every point you put in keeps making the upgrade stronger, with no top: later tiers grow it more slowly (a rank of the second tier gives 80 % of a first-tier rank, the third 67 %, the last still 17 %). All 99 points in Tough hide give about 4.8 × health; Lean body keeps lowering your hunger without ever reaching zero (about a quarter of the drain with every point). Hover over the pips to see the rank and tier. *Inner fire* cannot be bought by a dragon with no ability yet.

## A new life

- A **new line** (a fresh egg) starts at 0 XP with no upgrades.
- Living on as your **young** gives it 25 % of your XP, so it starts a few levels up, but with no upgrades: its points are to spend again.
