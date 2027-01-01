# Console commands

[← Wiki home](README.md)

The `` ` `` key (left of 1) opens the debug console. Type a command and press Enter. `help` lists every command with a short description. Most commands that change the world only work for the one hosting the game.

These are the most useful ones for playing and testing.

## You

| Command | What it does |
|---|---|
| `where` | Your position, height and biome |
| `tp <x> <z>` | Teleport (a dragon 30 m up; a human on the ground) |
| `cave [find]` | The nearest cavern, tunnel and passage, and which kind you are in |
| `cave go [cavern\|tunnel\|noodle]` | Go into the nearest cave of that kind |
| `cave decor [on\|off]` | Show or hide stalactites, stalagmites and crystals, and count them |
| `vitals` | Your bars as numbers |
| `climb` | What your dragon is climbing (surface, heading, speed, resting, asleep, stamina) |
| `sleep` | Sleep or wake on a wall or roof, as **Z** does while resting |
| `climb pit [depth]` | Dig a steep shaft round your dragon to practise climbing out (default 10 m) |
| `tail` | Sweep the tail now, as a press of **Z** |
| `gust` | Beat the wings in a gust now, as a press of **V** |
| `level [radius]` | Level the ground round your dragon to a flat floor at its feet (host; default as a tail sweep) |
| `setvital <bar> <value>` | Set a bar (`health`, `food`, `water`, `stamina`, `energy`) |
| `hurt <n>` / `kill` / `respawn` | Take damage, die, start the next life now |
| `age` | Your age, stage and when you grow next |
| `grow <stage or days>` | Set your age (`grow adult`) |
| `egg` | Become a fresh egg where you stand |
| `xp`, `xp add <n>` | Your level and XP; add XP |
| `upgrade [id]`, `upgrade reset` | Buy an upgrade; take all back |
| `home` | Where your home is and how far |
| `hunt [status]` | Start the hunt sense now, or show its state |
| `nightvision [on\|off\|show]`, `nightvision dark <0..1>` | Turn night vision (G) on or off, or show it; force how dark it is (`nightvision dark` alone: back to the clock) |
| `bloodline` | Your generation and who you would live on as |
| `dragontypes` | Every species with its main numbers |
| `dragon` | Your movement mode and speed (says `human` when you play one) |
| `scales [on\|off]` | Scales on every dragon drawn on your machine (on by default; for measuring), and how many triangles they add |
| `weapon`, `weapon next`, `weapon <sword\|spear\|bow\|crossbow\|lance>` | A human: what you hold and what it is doing; take up another weapon |
| `ride`, `ride on`, `ride off`, `ride horse`, `ride hurt <n>` | A human: what you ride; get on the nearest tame horse or off it; put a tame horse beside you; the horse takes `n` damage (server) |

## World and time

| Command | What it does |
|---|---|
| `time <hour>` | Set the time of day |
| `speed [pause\|play\|faster\|slower\|1\|2\|4\|8]` | The time menu (single player) |
| `timescale <x>` | The world's own time speed (shared, saved) |
| `findbiome <id>` | Go to the nearest biome of a kind |
| `weather [<kind> [hours] [now]\|auto\|list]` | Show the weather; set it (clear, fair, cloudy, overcast, rain) for some in-game hours or until `weather auto`, blending in, or at once with `now`; hand it back to the weather's own changes |
| `fog [<0..1>\|everywhere\|auto]` | Show the fog in the woods; set how thick it is; `everywhere`: on open land too; `auto`: back to nights after rain |
| `storm [start [kind]\|here [kind]\|stop\|strike [here]\|wind\|list]` | The storm: where it is, how far, how strong here, how long it lasts, strikes so far; start one about 10 km away heading near you, or on top of you (`here`); let it die away; strike lightning (in the storm, or `here` on you); the storm's wind where you are (server) |
| `clouds [on\|off\|stats\|cover <x>\|near [kind]\|spawn [n] [kind] [radius]\|clear\|bench [s]]` | The clouds: turn them (and their shadows) off or on; how many are drawn; more or fewer (`cover 0` is a clear sky, 1 normal); where the nearest one (of a kind) is; spawn extra clouds round you (default 20 cumulus within 5 km) and remove them; measure the frame with clouds on and off (stand still; the result shows in the console after twice the seconds) |
| `grass [on\|off\|range <m>]` | The grass round you: blades drawn, density where you stand; turn it off or on; how far it reaches (400 m) |
| `tree [id]` | The nearest ancient tree: its kind, where, its crown height, how far |
| `tptree [id] [crown\|foot\|above]` | Go to an ancient tree (default: the nearest one's crown) |
| `fire` | The fires burning, burnt plants and fire limits |
| `fire ground [m]`, `fire tree [m]` | Set the ground, or the nearest flammable plant, alight that far ahead (8 m) |
| `fire max <n>`, `fire grass <n>`, `fire limit <n>` | Plants one fire may burn in all (150), patches of grass it may burn (300), fires burning at once (300) |
| `fire spread <x>`, `fire burn <x>` | How readily fire spreads (0 = never) and how long new fires burn (1 = normal) |
| `fire douse [radius]`, `fire clear` | Put out fires round you (30 m); put out all, grow burnt plants back and clear the charred ground |
| `patch` | The ground patches (frost, ice, …) and the one you stand in |
| `patch list` | The kinds of patch |
| `patch <kind> [m]` | Lay a patch on the land or water that far ahead (6 m); ice only on water |
| `patch clear`, `patch limit <n>` | Take every patch away; patches at once (400) |
| `effect <burn\|wet\|frozen\|slowed\|down\|clear> [s]` | Put a status on yourself for that long (5 s), or clear them all (`down`: knock your human down) |
| `castles [radius]`, `castle info [id]` | The castles near you; one castle's details |
| `castle walls [id]`, `castle hit <piece> <amount>`, `castle break <piece\|all>` | Each piece's health; damage or break a piece of the nearest castle (see [Castles](castles.md)) |
| `castle clear` | You kill every human of the nearest castle (come within 600 m first): it is cleared, with the XP |
| `castle regrow [days]` | Lets that many in-game days (1 by default) of regrowth pass at the nearest castle (a held castle short of people; slower while hungry) |
| `castle levy [id]` | (Server) held, empty or cleared; its farms' farmers, recruits on their way, the next one (see [Castles](castles.md)) |
| `castle food [id]` | (Server) a castle's food: eaten a day, held, days it lasts, how well fed, refill pace (see [Castles](castles.md#food)) |
| `castle hunger <0..1> [id]` | (Server) set how well fed a castle is |
| `castle store [empty] [id]` | (Server) what a castle's store holds and its purse: its farms' carts fill it (see [Farms](farms.md#carts-to-the-castle)); `empty` takes every good out |
| `raid [info\|warn\|now\|off\|on [ratio]]` | Your nest's raider, its next raid, the party's size and a party that is out; `warn`: the war horn now (the raid an in-game hour later); `now`: the raid now (more than 600 m from the nest: settled at once, as while you are away); `off`: raids off for the world (`setting raids 0`; a party out turns for home); `on`: back at the size they had, or `ratio` (see [Raids on your nest](raids.md)) |
| `tpcastle [id\|nearest] [yard\|wall\|tower\|gate\|above\|stable]` | Go to a castle (see [Castles](castles.md)) |
| `farms [radius]`, `farm info [id]` | The farms near you; one farm's details (see [Farms](farms.md)) |
| `tpfarm [id\|nearest] [yard\|barn\|house\|field\|gate\|above]` | Go to a farm |
| `farm animals [id]`, `farm produce [id]`, `farm take <pen> [n] [id]`, `farm fence break <pen> [id]` | A farm's pens: heads left, how many are about; the milk, eggs and wool in stock; take some; break a pen's gate so its animals run off wild (server) |
| `farm walls [id]`, `farm hit <segment\|kind> <damage> [id]`, `farm break <segment\|kind> [id]` | A farm's damaged and broken buildings; (server) hurt or break one (see [Farms](farms.md#breaking-a-farm)) |
| `farm alarm [id]`, `farm sally [id]` | (Server) raise a farm's alarm: its castle sends soldiers down the road; the sally out to a farm (see [Farms](farms.md#defending-farms)) |
| `farm cart [id]` | (Server) send a load to the castle's store now; the castle pays for it (see [Farms](farms.md#carts-to-the-castle)) |
| `farm rent [id]` | (Server) the farm pays a day's rent to its castle now (see [Farms](farms.md#coin-and-prices)) |
| `farm regrow <days> [id]` | (Server) days of regrowth for a farm's castle and all its farms: soldiers, recruits, farmers, pen animals (see [Farms](farms.md#farms-regrow-the-castle)) |
| `fields [id]`, `field <plot> <stage> [crop] [id]`, `field grow <hours> [id]`, `farmers [id]` | A farm's plots (crop, stage, job); (host) set a plot or work the fields further; its farmers and their jobs (see [Farms](farms.md#crops-and-farmers)) |
| `store [id]` (or `barn`), `store add\|take <good> <units> [id]` | What a farm's store holds; (host) put goods in or take them out (see [Farms](farms.md#the-farm-store)) |
| `prices [id]`, `coin <n> [id]` | A farm's or castle's prices for each good and its purse (on a client from what the server sent); (host) set a purse (see [Farms](farms.md#coin-and-prices)) |
| `roads [radius]`, `road info [id]` | The roads near you; one road's details (see [Farms](farms.md)) |
| `tproad [id\|nearest] [a\|b\|middle\|<0..1>]` | Go onto a road |
| `road walk <role> [run] [id]` | (Host) send a human along a road |
| `difficulty <easy\|normal\|hard>` | Difficulty preset |
| `creative [on\|off]` | Creative mode |
| `settings`, `setting <name> <value>` | List or change one ratio: `hunger`, `thirst`, `stamina_cost`, `damage_taken`, `damage_dealt`, `dig_power`, `ability_cost`, `growth_speed`, `pvp`, `xp_gain`, `raids`, `storms`, `storm_wind` |
| `save`, `saveinfo` | Save now; where the save is |
| `freecam [on\|off]` | The free-flying camera (also **F3**) |

## Things and animals

| Command | What it does |
|---|---|
| `food [type] [count]` | Food in front of you |
| `spawn <animal> [count]` | Animals in front of you |
| `corpse <animal>` | A dead animal in front of you |
| `dragoncorpse <species>` | A dead dragon with all its parts |
| `part <id>`, `thing <id>` | A horn, claw or scale; dry grass or a stick, at your mouth |
| `creatures`, `fauna` | Animals near you |
| `garrison [fill\|empty] [id]`, `garrison on\|off` | A castle's garrison: who is left and who is about (the nearest castle by default); fill it again or clear it; switch garrisons on or off |
| `missile <arrow\|catapult_stone> [distance] [height]` | An arrow or a catapult stone shot at your dragon from that far in front (40 m) and that high (8 m, a wall top) |
| `circle [speed] [radius] [height]`, `circle off` | Fly round the nearest castle by yourself (12 m/s, 110 m out, 25 m up by default) to see how a castle shoots at a passing dragon |
| `siege`, `siege break\|nocrew` | The catapults near you with their crews; break the nearest, or kill its crew |
| `human <footman\|archer\|rider\|horse_archer\|knight> [count] [distance]`, `humans` | Humans in front of you, facing you (near a castle they belong to it: they patrol its courtyard, shout the alarm and fight you); the humans near you |
| `rider <footman\|archer\|rider\|horse_archer\|knight> [count] [distance]` | Humans on horses in front of you, facing you; kill the rider and the horse runs off wild, kill the horse and the rider fights on foot |
| `killall` | Remove the animals |

## Dragons, nests and family

| Command | What it does |
|---|---|
| `mother [feed\|on\|off]` | What the mothers do; send one for food |
| `wild` | Wild dragons near you; `wild <species> [stage]` makes one; `wild calm` / `wild fierce` |
| `scent` | The dragons you smell; `scent range <m>` sets how far (server), `scent arch <px>` how much the compass line is bent (0 = straight) |
| `npc <species> [stage]` | A still dragon to practise on |
| `nest check` | How well this spot suits your species |
| `nest spot` | Go to a spot that suits your species |
| `nest build`, `nest status`, `nest give <material> [n]` | Build here, report, fill with materials |
| `court` | Courtship state; `court accept` wins the nearest wild dragon |
| `mate [settle\|fetch]` | Your mate |
| `young [lay\|hungry\|cold]` | Your eggs and young |
| `parts` | What the nearest dead dragon still holds |

## Sound and performance

| Command | What it does |
|---|---|
| `music`, `music play\|stop`, `music mood <day\|night\|danger\|auto>` | The music |
| `ambience` | What you hear where you are |
| `perf`, `perf reset` | Where the frame time goes, fps and draw calls |
| `balance [stages\|foods\|mother\|levels\|fight\|humans] [species]` | The numbers of one life; `humans`: a human player against each flying stage |
