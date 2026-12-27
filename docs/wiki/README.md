# DragonLife wiki

DragonLife is an open-world dragon survival game. You start as an egg in your species' nest, hatch, are fed by your mother, and grow up. Then you hunt, dig, fight, find a mate, build a nest and raise young. When you die you live on as your oldest young. You can play alone or with friends.

This wiki is for players. The numbers in its tables come straight from the game's content files (see [About this wiki](#about-this-wiki)), so they match the version in this repository.

## Pages

**Start here**

- [Getting started](getting-started.md): installing, the start menu, your first life, the HUD
- [Controls](controls.md): every key, and how flying works

**Being a dragon**

- [Survival](survival.md): health, food, water, stamina, the ability bar, death, difficulty
- [Movement and flight](movement.md): walking, flying, gliding, diving, swimming, clinging
- [Life cycle](life-cycle.md): egg, hatchling, juvenile, adolescent, adult; your mother
- [Dragon species](dragon-species.md): Fire, Water, Ice and Earth dragons and their abilities

**The world**

- [The world](world.md): biomes, plants, water, caves, clouds, weather, storms, day and night
- [Food and hunting](food-and-hunting.md): what to eat, animals, biting, carrying, the hunt sense
- [Digging](digging.md): tunnels, caves and burrows
- [Wild dragons and fighting](wild-dragons.md): territories, who attacks whom, dragon parts
- [Castles](castles.md): where humans build, what a castle looks like, castle styles
- [Farms](farms.md): the farms round each castle, their yards, pens and fields
- [Humans](humans.md): castle garrisons, how footmen and archers fight, killing them
- [Raids on your nest](raids.md): the war horn, raid parties, raids while you are away, making them stop

**Playing a human**

- [Playing as a human](playing-as-a-human.md): a soldier on foot: moving, stamina, castles as home

**Family and growth**

- [Nests and family](nests-and-family.md): building a nest, courtship, eggs, young, your bloodline
- [Levels and upgrades](levelling.md): XP, levels and the upgrade screen

**Playing**

- [Multiplayer](multiplayer.md): hosting, joining, dedicated servers
- [Options and saves](options-and-saves.md): the menus, options and where saves live
- [Console commands](console.md): the debug console for testing and cheating

## About this wiki

In the game, **Esc → Wiki** opens these same pages (see [Options and saves](options-and-saves.md#the-wiki-in-the-game)).

The pages are Markdown files in `docs/wiki/`. Tables between `<!-- table:… -->` markers are generated from `content/`: do not edit them by hand. After changing content, run

```bash
tools/wiki.sh
```

to refresh them. The unit test `test_wiki` fails while a table is out of date.

Days in this wiki are in-game days. A day lasts 20 real minutes at normal speed.
