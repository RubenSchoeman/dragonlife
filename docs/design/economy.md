# The human economy (Phases 29 and 31–33, umbrella note)

> Renumbered 2026-11-28: the owner put Phase 31 (dragon kin) first, so this note's Phases 31, 32, 33 (trade, building, barracks) are now Phases 32, 33, 34 in the ROADMAP.

Goal (owner end goal, 2026-11-19, outlined in `docs/design/farms.md`, "Economy outline"): an economy for the human side, where a human player builds castles, farms, barracks and more to raise soldiers against the dragons. Phases 23–28 built the seed: goods (`GoodDef`), a store per farm and per castle (`FarmStore`), farmers who fill them and carts that carry loads to the castle by road.

This note holds the shape of the economy and the decisions that span its phases. Each phase adds its plan and an "As built" section here.

## Phases

| Phase | What |
|---|---|
| 29 | Coin, prices and castle food: purses, prices from supply and need, soldiers eat from the castle store, a hungry castle regrows slower, castles pay their farms for loads |
| 31 | Trade: a human player's goods and purse; a trade screen at a farm's store or a castle's market; NPC carters between castles by road (outline item 2) |
| 32 | Building: a human player places a farm, wall or castle from a blueprint, paid in goods and coin; builders put it up over time; player-built sites are saved (outline item 4) |
| 33 | Barracks and recruiting: a barracks trains soldiers from coin, food and time; a human player leads or sends them against dragons and their nests (outline item 5) |

Order: prices (29) before trade (31), since a trade screen needs a price; castle food (29) first because it makes the farms matter for war at once, with no new screen. Phases 31–33 are planned when they start; this table is their outline. (Phase 30 is ancient trees, `docs/design/ancient_trees.md`, put in by the owner on 2026-11-23; the economy phases moved up by one.)

## Decisions (all phases)

1. **Coin is a purse, not a good.** Every `FarmStore` (farm and castle) has `coin` (whole coins) beside its goods. Coin takes no room in the store and a dragon cannot eat it. (The outline said "a coin good"; a good would fill barns and be counted by weight in loads.) A purse starts at its style's `start_coin` and is saved only once it differs.
2. **Coin is conserved.** No store makes coin out of nothing: castles pay farms for loads, farms pay their castle rent. Coin enters only from start purses and, from Phase 31, a human player's purse (bounties for dragons are a Phase 31 choice). This keeps prices meaningful over many in-game days.
3. **Prices are worked out, never stored.** `PriceRules` gives a good's price at a store from its base price, what the store holds and what it wants. Every machine can work a price out from the store record; nothing about prices is saved.
4. **Food is one need.** A castle wants food (in food value, `GoodDef.value()`), not particular goods: when it runs short, every edible good gets dearer there together.
5. **Rules are plain classes** (`PriceRules`, `CastleFood`, `Rent`), tested headless; services only call them (architecture rule 4). Numbers are content fields or ratios (rule 5).

## Phase 29 — coin, prices and castle food (plan, 2026-11-22)

Outline items 1 (coin and prices) and 3 (castle needs). Four tasks, as in the ROADMAP. Trade with a player (a screen, a player purse) is Phase 31: in this phase prices are seen through the console and move coin only between castles and their farms.

### Task 1: coin, purses and prices

- **`GoodDef.base_price`** (coin a unit, > 0, checked in `problems()`): milk 2, eggs 3, wool 4, wheat 3, barley 3, cabbage 2, carrot 2, turnip 2, beef 10, pork 8, mutton 8, chicken meat 3 (about a coin for every 4–5 food, wool dear as it is not food).
- **Purses:** `FarmStore.coin` (int, ≥ 0), `pay(n) -> bool` (only when it holds n), `receive(n)`. Starting purses: `FarmDef.start_coin` (farm 60, dairy 60, grain 80), `CastleDef.start_coin` (fort 400, castle 800). Saved as an optional `"coin"` key in the farm record (farms.json) and the castle record (castles.json), only when it differs from the start (no format bump: missing = the start purse). A farm whose coin changed is touched (saved).
- **`PriceRules`** (`src/world/price_rules.gd`, plain static):
  - `factor(held, want)`: `sqrt((want + 1) / (held + 1))` clamped to `MIN_FACTOR` 0.5 .. `MAX_FACTOR` 2.0 (holding what it wants: 1; none of a thing it wants a lot of: up to 2; a glut: down to 0.5).
  - `price(base, held, want)`: base × factor (a float, the middle price).
  - `buy_price` (what a store asks a buyer: the middle × (1 + `SPREAD` / 2), rounded up, at least 1) and `sell_price` (what it pays a seller: × (1 − `SPREAD` / 2), rounded down, at least 1 while it wants the good, 0 when it wants none); `SPREAD` 0.2.
- **What a store wants** (`StoreWants`, `src/world/store_wants.gd`, plain static; good id → units):
  - A farm: each good it makes (its pens' `produce`, its crops' `yield_good`) `MADE_WANT` (0: it sells those, holding more makes them cheaper; its factor uses want 0 → a glut price once it has a few); other edible goods `FARM_WANT` 4 units (its farmers eat); wool and other goods 0.
  - A castle: food by value (decision 4): every edible good shares one factor, `factor(food_value held, food wanted)`; food wanted = `CastleFood.need_per_day × WANT_DAYS` (task 2; until then a fixed `FOOD_WANT` 300 food); wool `CASTLE_WANT` 10 units (cloth for soldiers); other goods 0.
  - `StoreWants.price_list(store, wants, food_want) -> {good: [buy, sell, middle]}` for every good known to content (so a store prices goods it does not hold).
- **Console:** `prices [farm id | castle id]` (the nearest farm or castle when none: each good's buy / sell, what it holds and wants, the purse); `farm info` and `castle store` show the purse; `coin <farm|castle id> <n>` sets a purse (tests).
- **Wiki:** the goods table in `farms.md` gets a base-price column (`tools/wiki.sh`); a short "Coin and prices" section.
- Test: `test_prices` (factor at want, empty and glut, clamps; buy ≥ sell, rounding and minimum; farm wants from its pens and crops; castle food shares one factor; every good has a price; purses pay, refuse and save/load only when changed; content base prices checked).

### Task 2: castle food

- **`HumanDef.eats`** (food value a day; footmen, archers, riders 10, knights and horse archers 12, farmers 0: they eat at home, from the farm's own goods). Horses graze (they eat nothing from the store).
- **`CastleFood`** (`src/world/castle_food.gd`, plain): per castle, beside its garrison.
  - `need_per_day(garrison)`: Σ humans left × `eats`.
  - `eat(store, days, need) -> float`: takes `need × days` food value from the castle store, the goods with most units first (a sack of turnips before the last eggs), a unit at a time down to fractions (as `FarmStore.bite`); returns the share eaten (0..1).
  - `fed` (0..1, saved as `"fed"` when < 1): eased toward the share eaten (`fed = lerp(fed, share, min(days / EASE_DAYS, 1))`, `EASE_DAYS` 1): one bad day does not starve a castle, two days of nothing do.
  - `regrow_ratio()`: `lerp(HUNGRY_RATIO, 1, fed)` with `HUNGRY_RATIO` 0.25: a starving castle regrows and gets recruits at a quarter speed. `CastleGarrison.grow` and `levy_due` take it as a ratio on `days` (rule 5: a multiplier, no special case).
- **Start stock:** a castle's store, first made, holds `CastleDef.start_food_days` (3) days of its full garrison's need in its farms' goods (by the styles' crop weights; wheat and barley for a castle without farms), so a castle is not hungry on first look. The castle store is then saved whenever it differs from that start (a `touched` flag), so an eaten-empty store stays empty after a restart.
- **When it eats:** `GarrisonService` eats once an in-game hour (`FOOD_EVERY` 1 h) for every castle looked at, from `ate_at` (clock hour; saved as `"ate_at"`), at most `MAX_BACK` 10 days back. Before a castle eats, its farms are brought to the clock (`GarrisonService.farms_advance`, a Callable set by `FaunaService` from `FarmWorkService`), so off-screen carts deliver before the soldiers eat and a castle far from every player is not starved by farms that are never looked at. A cleared castle eats nothing; an empty one eats nothing (nobody is left) and its `fed` stays.
- **Prices:** the castle's food want becomes `need_per_day × WANT_DAYS` (3): a castle short of food pays more for every edible good.
- **Console:** `castle food [id]` (need a day, food held and days it lasts, fed, regrowth ratio, last meal hour), `castle hunger <0..1> [id]` (sets `fed`, tests).
- **Wiki:** `castles.md` "Food": soldiers eat from the store; a hungry castle refills slowly; burning its farms starves it.
- Test: `test_castle_food` (need from the roles; eat most-held first; share and fed easing; start stock from the farms' crops; regrowth and levy slowed by the ratio; once an hour from `ate_at`, farms advanced first, 10 days back at most; save keys and an eaten-empty store kept after reload; cleared and empty castles do not eat).

### Task 3: castles pay their farms

- **Paid loads:** a load delivered at the castle (live `FarmerBrain.deliver` or off-screen `FarmWork.ship`) is bought by the castle at its `sell_price` per unit, priced before the load goes in, while its purse lasts; units it cannot pay for still go in (a levy in kind: the castle is the lord) and are counted (`unpaid`, console). The coin goes into the farm's purse (`FarmWork.paid`, a Callable `FarmWorkService` sets).
- **`Rent`** (`src/world/rent.gd`, plain static): each in-game day at `RENT_HOUR` (18:00) a farm pays its castle `FarmDef.rent` (farm 25, dairy 25, grain 30) coin, or all it has when less. Off-screen it is worked out with the carts (`FarmWork.advance`: each rent hour since `rent_at`, saved `"rent_at"`; first look sets it to now, as `carried`). A farm with no farmers pays nothing; an empty or cleared castle takes rent all the same (its lord's coffers outlive its soldiers).
- **Balance aim:** a farm earns about its rent from two loads a day at middle prices, so purses drift slowly with how hungry the castle is (a hungry castle pays more, its farms get richer).
- **Console:** `farm info` shows coin earned and rent paid today; `farm rent [id]` pays a day's rent at once.
- Test: `test_rent` (loads paid at the castle's sell price, a poor castle pays part and takes the rest, rent hour and off-screen days, a farm without farmers pays nothing, coin conserved over 10 days with two farms, saved `rent_at`).

### Task 4: sync, scenario, mp, balance, wiki

- **Sync:** the castle record (`EntitySync`) gets the castle's store (goods and coin) and `fed`, versioned, sent on change (at most once an in-game hour from eating); the farm record gets its coin. Clients can then work out prices (decision 3) for Phase 31's trade screen; the console's `prices` works on clients from the records.
- **Scenario `castle_food`** (seed 1, fort `-1_0`): the fort's store at its start stock; `castle food` shows days left; empty the store (console) and pass a day: fed falls, food prices rise (`prices`); kill two soldiers and pass days: regrowth at the hungry rate; a farm cart arrives (`farm cart`): the farm's purse grows by the load's price, the castle's falls; fed rises again over the next day.
- **mp test:** BotA sees the fort's store and fed in the castle record and works out the same prices as the server.
- **Balance test** (`test_economy_balance`): with its farms working off-screen, a fort stays fed (fed ≥ 0.9 over 10 days with one farm); a castle with one farm of three goes hungry (fed < 0.7); with no farms a fort is starving in ~3 days; coin conserved; no purse goes negative or runs away (each within 0..5 × its start over 20 days).
- **Wiki:** `castles.md` (food, the castle's purse), `farms.md` (coin, prices, rent), `console.md`.

## As built — Phase 29

### Task 1: coin, purses and prices (2026-11-22)

- As planned: `GoodDef.base_price` (checked > 0; content as planned), `FarmDef.start_coin` (farm 60, dairy 60, grain 80), `CastleDef.start_coin` (fort 400, castle 800).
- Purses: `FarmStore.coin`, `start_coin` (`FarmStore.new(capacity, start_coin)`), `pay`, `receive`, `coin_differs`, `coin_from_save`; `describe()` ends with the purse. `FarmWork.coin_add(n)` (touches the farm; never below 0). Saved as `"coin"` in the farm record and the castle record only when it differs from the start; a castle record may hold only a purse.
- `PriceRules` (`src/world/price_rules.gd`): `factor`, `price`, `buy_price`, `sell_price(middle, wants)`; `MIN_FACTOR` 0.5, `MAX_FACTOR` 2, `SPREAD` 0.2.
- `StoreWants` (`src/world/store_wants.gd`): `made_by(def)`, `of_farm(def)` (made goods 0: no `MADE_WANT` constant was needed), `of_castle()` (wool `CASTLE_WANT` 10), `price_list(store, wants, food_want)` (food under one factor when `food_want` ≥ 0), `describe(list)`; `FOOD_WANT` 300 until task 2.
- Console (`EconomyCommands`, `src/world/economy_commands.gd`): `prices [id]` (farm or castle, the nearer by default; a farm's works on clients from its record, a castle's on the server only until task 4), `coin <n> [id]`. `store`, `farm info` and `castle store` show the purse.
- Seed 1, fort `-1_0` with an empty store: every food at 2 × base (wheat buy 7 / sell 5); its farm with eggs and milk in the barn sells them at 2 a unit and buys barley at 5.
- Tests: `tests/unit/test_prices.gd`; scenario `farm_store` runs `prices` (farm and castle) and `coin`.
- Wiki: `farms.md` "Coin and prices" and a base-price column in the goods table; `console.md`.

### Task 2: castle food (2026-11-22)

- As planned: `HumanDef.eats` (default 10; knight and horse archer 12, farmer 0; checked ≥ 0), `CastleDef.start_food_days` 3.
- `CastleFood` (`src/world/castle_food.gd`): static `need_of(counts)`, `need_per_day(garrison)` (0 when cleared), `full_need(garrison)`, `eat(store, days, need)` (the good with most units first, ties by id; `most_held`), `start_stock(need, days, weights)`, `stock_weights(farm defs)` (crops' `yield_good` by crop weight; `PLAIN_STOCK` wheat and barley without farms); per castle `fed`, `ate_at`, `ease(share, days)`, `regrow_ratio()`, `to_save` / `from_save` ("fed" under 1, "ate_at" once set). `EASE_DAYS` 1, `HUNGRY_RATIO` 0.25, `WANT_DAYS` 3.
- `GarrisonService`: `foods` (id → CastleFood), `food_of`, `eat_all(now)` / `eat(id, now)` (whole `FOOD_EVERY` hours since `ate_at`, the fraction carried; at most `MAX_BACK` 10 days of meals; the first look only sets `ate_at`; nobody left: no meal, `fed` kept, the clock moves on; else `farms_advance` first), `food_want(id)`. Regrowth and levy days × `regrow_ratio()` in `_regrow_one` (so `castle regrow` is slowed too); `CastleGarrison` is unchanged.
- **Change from the plan:** the castle's food want for prices is its **full** garrison's need × `WANT_DAYS`, not the survivors' (an emptied castle still stocks up; decisions).
- Start stock: `store_of` fills it from `farm_styles` (FarmWorkService.`styles_of`), then clears `FarmStore.touched` (new: set by `add`, `take` and `from_save`). The castle record's `"store"` is saved once touched (an empty one as `{}`), so an eaten-empty store stays empty after a reload.
- `FarmWorkService.farms_of_castle`, `styles_of`, `advance_farms_of` (FaunaService wires them; `eat_all` runs every `SPAWN_EVERY` before `regrow`).
- Console: `castle food [id]` (need, food held, days it lasts, want, store, fed, ratio, last meal), `castle hunger <0..1> [id]`; `prices` for a castle uses `food_want`.
- Numbers: a fort eats 122 food a day and starts with 366 (in a farm style's crops: wheat 2 : cabbage, carrot, turnip 1 each); a stone castle 228 a day, 684 at the start (~57 units of its 500).
- Tests: `tests/unit/test_castle_food.gd`; `test_carry` clears the start stock before checking a saved store; scenario `farm_store` runs `castle food` and `castle hunger`.
- Wiki: `castles.md` "Food" and console rows; `farms.md` (a castle's food want); `console.md`.

### Task 3: castles pay their farms (2026-11-22)

- `Rent` (`src/world/rent.gd`): `RENT_HOUR` 18, `hours_between(after, upto)` (at most `MAX_BACK` = CarryRules' 240 h), `due(rent, coin, farmers)`, `pay_for(units, price, coin) -> [coin, units]`.
- **Change from the plan:** `FarmDef.rent` farm 10, dairy 9, grain 12 (planned 25 / 25 / 30; decisions). Measured off-screen (crops only; pen goods reach the barn only through live farmers): ~10 / 12 / 9 a day for loads at a fed fort, ~27–30 at a hungry one.
- `GarrisonService.buy_load(id, load) -> [paid, unpaid]` (the castle's `StoreWants.price_list` before the load goes in; units a full store turns away are not paid), `rent_in(id, n)`. FaunaService wires them as `FarmWorkService.castle_store` and `castle_coin`; `FarmWork.ship` returns the castle's answer and `FarmWork.pay_rent` pays it.
- `FarmWork`: `deliver_load(load, hour)` (shipped off-screen or by a live cart, `FarmerBrain.deliver`), `pay_day_rent(hour)`, `rent`, `rent_at` (saved `"rent_at"`; the first look sets it), `earned_today`, `rent_today`, `unpaid` (console, not saved), `describe_coin()`. `advance` works out load hours (off-screen) and rent hours in one ordered list, so rent is paid from the day's loads; rent is paid whether the farmers are live or not.
- **Fix:** `FarmWorkService` dropped a farm's `"coin"` from farms.json (its record keys were a fixed list without it); now `SAVE_KEYS` holds `coin` and `rent_at`.
- Console: `farm rent [id]`; `farm info` ends with the purse, earned and rent today, units taken unpaid.
- Tests: `tests/unit/test_rent.gd` (rent hours and due, paid loads, a poor castle, off-screen rent, no farmers, a cleared castle takes rent, loads before rent, coin conserved over 10 days with two farms, saved keys, balance at a fed and a hungry fort); scenario `farm_store` runs `farm rent` and `farm info`.
- Wiki: `farms.md` "Coin and prices" (selling loads, rent); `console.md`.

### Task 4: sync, scenario, mp, balance, wiki (2026-11-22)

- Sync: `castle_record` gets two more fields, the economy record (`GarrisonService.econ_record`: `"store"`, `"coin"`, `"fed"`, `"want"`) and its version (`econ_version`: `FarmStore.version` + `CastleFood.version`, both only grow; bumped by `add`, `take`, `pay`, `receive`, `set_coin`, `from_save` and `CastleFood.set_fed`). A record without it keeps the client's last. The farm record always carries `"coin"` (a purse back at its start reaches the client too).
- Clients: `EconomyCommands.told`, `store_from` (a castle store from the record), `food_want` and `fed_of` from the record; `prices` works on clients for castles too and shows `fed`.
- **Change from the plan:** `HumanDef.eats` 6 (knights, horse archers 7), was 10 / 12 (decisions). Measured in `test_economy_balance`: a fort with any one farm stays at fed 1.00 over 10 days; a stone castle with one farm falls to 0.6, with three it stays fed; a fort without farms is under 0.25 on day 4.4; coin conserved; purses within 0..5 × start (a glutted castle's farms end near 0).
- Console: `castle store empty [id]`; **fix:** `castle regrow` now runs at the hunger ratio (task 2's note said so, the command called `CastleGarrison.grow` directly).
- Scenario `castle_food` (seed 1, fort `-1_0`): start stock ~3 days, `castle food`, `castle store empty` → every food at 2 × base, two footmen dead and 13 hours without a cart → fed 0.60, regrowth × 0.70, `castle regrow` at the hungry pace, a load paid at the dear price (farm +15, fort −15), fed rising after.
- mp test: BotA is told the fort's purse and fed and works out the server's buy and sell prices for every good; BotA is told a farm's purse.
- Tests: `test_economy_balance`; `test_castle_food` (the record and versions); `test_castle_walls` (record size 7).
- Wiki: `castles.md` (food numbers, the castle's purse, console), `farms.md` (glut), `console.md`.

## Performance budget

- Prices are worked out on demand (console, Phase 31's screen); nothing ticks for them.
- Eating is once an in-game hour per castle looked at (~50 real seconds): a few dictionary walks. Bringing a castle's farms to the clock before eating is the same `FarmWork.advance` a look does (~0.1 ms a farm).
- No new live creatures.

## Testing

- Unit tests for every rule class: `PriceRules`, `StoreWants`, `CastleFood`, `Rent`, purses in `FarmStore`, save keys.
- Scenario `castle_food`; mp test checks the castle record.
- `Scenario.wants_farms()` as before; scenarios without farms see castles live on their start stock.
- Quick checks per task (`tools/check.sh <scenarios>`, plus `mp` when networking changes); the full check at the phase's end.
