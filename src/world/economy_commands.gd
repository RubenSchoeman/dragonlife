class_name EconomyCommands
extends RefCounted
## Debug console commands for the human economy (Phase 29): a store's
## prices and purse. A store is a farm's barn or a castle's store, picked by
## id or the nearest of either. See docs/design/economy.md.

## How far the nearest store is looked for (m).
const LOOK := 6000.0
const COIN_USAGE := "coin <n> [farm or castle id]"


static func register(world: World, get_subject: Callable, session: Session = null) -> void:
	DebugConsole.register("prices", func(a: PackedStringArray) -> String:
		return prices(world, session, _here(get_subject), a[0] if a.size() >= 1 else ""),
		"prices [farm or castle id]: what a store asks and pays for each good, what it holds and wants, and its purse (default: the nearest farm or castle)")

	DebugConsole.register("coin", func(a: PackedStringArray) -> String:
		if a.is_empty() or not a[0].is_valid_int():
			return "usage: " + COIN_USAGE
		return set_coin(world, session, _here(get_subject), a[1] if a.size() >= 2 else "", a[0].to_int()),
		COIN_USAGE + ": set a store's purse (server; default: the nearest farm or castle)")


## The farm or castle site `which` names, or the nearest of either to
## `from` (null when none).
static func pick(world: World, from: Vector3, which: String) -> Object:
	if which != "" and which != "nearest":
		var f := world.farm_sites().by_id(StringName(which))
		if f != null:
			return f
		return world.castle_sites().by_id(StringName(which))
	var farm := world.farm_sites().nearest(from, LOOK)
	var castle := world.castle_sites().nearest(from, LOOK)
	if farm == null:
		return castle
	if castle == null:
		return farm
	return farm if from.distance_to(farm.centre) <= from.distance_to(castle.centre) else castle


## The store of a farm (any machine: the server's or the record's) or a
## castle (server only until its record carries it), or null.
static func store_of(session: Session, site: Object) -> FarmStore:
	if site is FarmSite:
		var w := FarmCommands._work(session, site)
		return w.store if w != null else null
	if site is CastleSite and session != null and session.fauna != null and session.fauna.garrisons != null:
		return session.fauna.garrisons.store_of((site as CastleSite).id)
	return null


## The price list of a farm or castle store.
static func price_list(store: FarmStore, site: Object, session: Session = null) -> Dictionary:
	if site is FarmSite:
		return StoreWants.price_list(store, StoreWants.of_farm((site as FarmSite).def))
	return StoreWants.price_list(store, StoreWants.of_castle(), food_want(session, site))


## The food value a castle wants (its full garrison's need for
## CastleFood.WANT_DAYS; StoreWants.FOOD_WANT without the server's word).
static func food_want(session: Session, site: Object) -> float:
	if site is CastleSite and session != null and session.fauna != null and session.fauna.garrisons != null:
		return session.fauna.garrisons.food_want((site as CastleSite).id)
	return StoreWants.FOOD_WANT


static func prices(world: World, session: Session, from: Vector3, which: String) -> String:
	var site := pick(world, from, which)
	if site == null:
		return "No such farm or castle within %.0f m" % LOOK
	var store := store_of(session, site)
	var id: StringName = site.get("id")
	if store == null:
		return "No word of %s's store here (server only for castles)" % id
	var kind := "farm" if site is FarmSite else "castle"
	var lines := PackedStringArray(["%s %s: %d coin, %s units of %d, food %.0f" % [kind, id, store.coin,
			FarmStore._n(store.total()), store.capacity, store.food_value()]])
	if site is CastleSite:
		lines.append("  (food is one need: every edible good shares a price from food %.0f against %.0f wanted)" % [store.food_value(), food_want(session, site)])
	lines.append_array(StoreWants.describe(price_list(store, site, session)))
	return "\n".join(lines)


static func set_coin(world: World, session: Session, from: Vector3, which: String, n: int) -> String:
	if session == null or session.fauna == null:
		return "server only"
	var site := pick(world, from, which)
	if site == null:
		return "No such farm or castle within %.0f m" % LOOK
	n = maxi(n, 0)
	if site is FarmSite:
		var fw := session.fauna.farm_work
		if fw == null:
			return "server only"
		var w := fw.work_of(site)
		w.coin_add(n - w.store.coin)
		return "%s's purse: %d coin" % [w.farm_id, w.store.coin]
	var st := store_of(session, site)
	if st == null:
		return "server only"
	st.coin = n
	return "%s's purse: %d coin" % [(site as CastleSite).id, st.coin]


static func _here(get_subject: Callable) -> Vector3:
	return (get_subject.call() as Node3D).global_position
