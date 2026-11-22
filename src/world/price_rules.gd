class_name PriceRules
extends RefCounted
## What a good costs at a store: its base price moved by what the store
## holds against what it wants. Worked out, never stored: every machine
## gets the same price from the store record. Plain static. See
## docs/design/economy.md, "Phase 29".

## Cheapest a glut makes a good (× base) ...
const MIN_FACTOR := 0.5
## ... and dearest a want makes it.
const MAX_FACTOR := 2.0
## Gap between what a store asks and what it pays (a share of the middle
## price, half each side).
const SPREAD := 0.2


## How much a store wants more: sqrt((want + 1) / (held + 1)), within
## MIN_FACTOR..MAX_FACTOR (1 when it holds what it wants).
static func factor(held: float, want: float) -> float:
	var f := sqrt((maxf(want, 0.0) + 1.0) / (maxf(held, 0.0) + 1.0))
	return clampf(f, MIN_FACTOR, MAX_FACTOR)


## The middle price of a unit (coin, a float).
static func price(base: float, held: float, want: float) -> float:
	return maxf(base, 0.0) * factor(held, want)


## What a store asks a buyer for a unit at middle price `middle`: rounded up,
## at least 1.
static func buy_price(middle: float) -> int:
	return maxi(ceili(middle * (1.0 + SPREAD * 0.5) - 0.0001), 1)


## What a store pays a seller for a unit: rounded down, at least 1 while it
## wants the good (`wants`), 0 when it does not buy it at all.
static func sell_price(middle: float, wants: bool = true) -> int:
	if not wants:
		return 0
	return maxi(floori(middle * (1.0 - SPREAD * 0.5) + 0.0001), 1)
