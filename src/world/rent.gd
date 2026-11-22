class_name Rent
extends RefCounted
## A farm's rent to its castle (Phase 29): each in-game day at RENT_HOUR a
## farm with farmers pays its castle its style's `FarmDef.rent` coin, or
## all it has when less. Coin is conserved: what the farm pays the castle
## receives. Plain static rules. See docs/design/economy.md, "Phase 29".

## Hour of the day (o'clock) rent is paid.
const RENT_HOUR := 18.0
## Off-screen, rent is worked out at most this many hours back (as loads).
const MAX_BACK := CarryRules.MAX_BACK


## The rent hours (in-game hours since the world began) after `after` up to
## and including `upto`, oldest first; none further back than MAX_BACK.
static func hours_between(after: float, upto: float) -> Array[float]:
	var out: Array[float] = []
	var from := maxf(after, upto - MAX_BACK)
	if upto <= from:
		return out
	var t := floorf(from / 24.0) * 24.0 + RENT_HOUR
	while t <= upto:
		if t > from:
			out.append(t)
		t += 24.0
	return out


## What a farm holding `coin` pays of a rent of `rent` with `farmers` left:
## the rent, all it has when less, nothing with no farmer left.
static func due(rent: int, coin: int, farmers: int) -> int:
	if farmers <= 0:
		return 0
	return clampi(rent, 0, maxi(coin, 0))


## What a castle with purse `coin` pays for `units` of a good at `price` a
## unit: [coin paid, units paid for] (whole units, while the purse lasts).
static func pay_for(units: int, price: int, coin: int) -> Array:
	if units <= 0 or price <= 0:
		return [0, 0]
	var n := mini(units, maxi(coin, 0) / price)
	return [n * price, n]
