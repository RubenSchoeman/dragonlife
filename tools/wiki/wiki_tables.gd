extends RefCounted
## Builds the data tables of the player wiki (docs/wiki/) from the content
## files, so the wiki's numbers are the game's numbers. A page marks a table
## with `<!-- table:<name> -->` … `<!-- /table -->`; `apply()` replaces what
## is between the markers. Run `tools/wiki.sh` after changing content;
## `tests/unit/test_wiki.gd` fails while a page is out of date.

const WIKI_DIR := "res://docs/wiki"
## Real minutes in an in-game day at time scale 1 (docs/DECISIONS.md).
const DAY_MINUTES := 20.0
const BLOCK := "(?s)<!-- table:([a-z_]+) -->\\n.*?<!-- /table -->"

var reg: Object


## The tables, made by the first `apply`.
var _all := {}


func _init(registry: Object) -> void:
	reg = registry


## Every table, by name.
func tables() -> Dictionary:
	return {
		"controls": controls(),
		"species_body": species_body(),
		"species_life": species_life(),
		"abilities": abilities(),
		"hybrids": hybrids(),
		"stages": stages(),
		"foods": foods(),
		"fauna": fauna(),
		"biomes": biomes(),
		"flora": flora(),
		"ancient_trees": ancient_trees(),
		"materials": materials(),
		"nests": nests(),
		"xp": xp(),
		"levels": levels(),
		"upgrades": upgrades(),
		"castles": castles(),
		"farms": farms(),
		"crops": crops(),
		"goods": goods(),
		"humans": humans(),
		"raids": raids(),
		"weapons": weapons(),
	}


## `text` with every marked table filled in. Unknown names are left alone.
func apply(text: String) -> String:
	if _all.is_empty():
		_all = tables()  # once per instance, not once a page
	var all := _all
	var re := RegEx.create_from_string(BLOCK)
	var out := ""
	var at := 0
	for m in re.search_all(text):
		out += text.substr(at, m.get_start() - at)
		var name := m.get_string(1)
		if all.has(name):
			out += "<!-- table:%s -->\n%s\n<!-- /table -->" % [name, all[name]]
		else:
			push_error("wiki: unknown table '%s'" % name)
			out += m.get_string()
		at = m.get_end()
	return out + text.substr(at)


## Wiki page paths (res://) in the wiki folder.
static func pages() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(WIKI_DIR):
		if f.ends_with(".md"):
			out.append(WIKI_DIR.path_join(f))
	out.sort()
	return out


# --- Tables -----------------------------------------------------------------

func controls() -> String:
	var rows: Array = []
	for action: String in KeyBindings.LABELS:
		var key := KeyBindings.shown(KeyBindings.default_of(action))
		rows.append([KeyBindings.LABELS[action], ("`` %s ``" if key.contains("`") else "`%s`") % key])
	return _table(["Action", "Default key"], rows)


func species_body() -> String:
	var rows: Array = []
	for d: Resource in reg.all("dragons"):
		rows.append([
			"**%s**" % d.display_name,
			_n(d.max_health),
			_n(d.max_stamina),
			"%s min / %s min" % [_n(d.max_food / d.food_drain / 60.0, 0), _n(d.max_water / d.water_drain / 60.0, 0)],
			"%s / %s" % [_n(d.walk_speed), _n(d.run_speed)],
			"%s (glide %s)" % [_n(d.flap_cruise_speed), _n(d.glide_speed)],
			_n(d.flap_climb),
			"%s / %s" % [_n(d.swim_speed), _n(d.swim_sprint_speed)],
			"%s / %s" % [_n(d.bite_damage), _n(d.claw_damage)],
			"%s kg" % _n(d.carry_capacity),
			"%s/s, %s m" % [_n(d.dig_rate), _n(d.dig_radius)],
		])
	return _table(["Species", "Health", "Stamina", "Food / water last (resting)", "Walk / run (m/s)",
			"Flight (m/s)", "Climb (m/s)", "Swim / sprint (m/s)", "Bite / claw", "Carries", "Digging"], rows)


func species_life() -> String:
	var rows: Array = []
	for d: Resource in reg.all("dragons"):
		var ability: Resource = reg.get_def("abilities", d.ability) if d.ability != &"" else null
		var recharge := PackedStringArray()
		for food_id: StringName in d.energy_foods:
			recharge.append("%s (+%s)" % [_name("foods", food_id), _n(d.energy_foods[food_id])])
		rows.append([
			"**%s**" % d.display_name,
			_names("biomes", d.home_biomes),
			ability.display_name if ability else "—",
			", ".join(recharge) if not recharge.is_empty() else "—",
			_name("foods", d.mother_food),
			_names("foods", d.young_foods),
			"%s h%s" % [_n(d.egg_keep_hours), ", warmed by its breath" if d.egg_breath_warms else ""],
		])
	return _table(["Species", "Home biomes", "Ability", "Refills the ability bar (per portion)",
			"Mother brings", "Young eat", "Egg keeps warm alone"], rows)


## Phase 31: what two elements make (content/hybrids/).
func hybrids() -> String:
	var rows: Array = []
	for h: Resource in reg.all("hybrids"):
		var a: Resource = reg.get_def("abilities", h.ability)
		rows.append(["**%s**" % h.display_name, " + ".join(h.elements), a.display_name if a != null else String(h.ability)])
	return _table(["Hybrid", "Parents' elements", "Ability"], rows)


func abilities() -> String:
	var rows: Array = []
	for a: Resource in reg.all("abilities"):
		# Humans' and siege engines' missiles are not dragons' abilities.
		if a.shooter != &"dragon":
			continue
		var users := PackedStringArray()
		for d: Resource in reg.all("dragons"):
			if d.ability == a.id:
				users.append(d.display_name)
		for h: Resource in reg.all("hybrids"):
			if h.ability == a.id:
				users.append("%s (%s)" % [h.display_name, " + ".join(h.elements)])
		var cost: String
		var reach: String
		var hit: String
		if a.kind == &"projectile":
			cost = "%s a shot (%s shots), %s s apart" % [_n(a.energy_per_use), _n(floor(100.0 / a.energy_per_use), 0), _n(a.cooldown)]
			reach = ("a straight shot, %s m/s, %s m" % [_n(a.speed), _n(a.speed * a.max_flight, 0)]) if a.gravity <= 0.0 else "a lobbed shot, %s m/s" % _n(a.speed)
			hit = "%s a hit" % _n(a.damage)
			if a.splash_radius > 0.0:
				hit += ", %s m splash" % _n(a.splash_radius)
		else:
			cost = "%s/s (a full bar lasts %s s)" % [_n(a.energy_per_second), _n(100.0 / a.energy_per_second, 0)]
			reach = "%s m cone, ±%s°" % [_n(a.reach), _n(rad_to_deg(a.cone_angle), 0)]
			hit = "%s/s" % _n(a.damage_per_second)
		var extra := PackedStringArray()
		match a.effect:
			&"burn": extra.append("burns: %s/s for %s s" % [_n(a.effect_strength), _n(a.effect_seconds)])
			&"slow": extra.append("slows to %s %% for %s s" % [_n(a.effect_strength * 100.0, 0), _n(a.effect_seconds)])
			&"push": extra.append("pushes away at %s m/s" % _n(a.effect_strength))
		if a.kind == &"projectile":
			match a.plant_effect:
				&"water": extra.append("puts out fires where it lands")
				&"knock": extra.append("knocks down the plants it lands on (back in %s in-game days)" % _n(FireRules.KNOCKED_DAYS))
		else:
			match a.plant_effect:
				&"burn": extra.append("burns edible plants bare")
				&"water": extra.append("bare plants regrow at once; waters farm plots")
		var lays := PackedStringArray()
		for pair: Array in [[a.patch, "on land"], [a.water_patch, "on water"]]:
			var patch: Resource = reg.get_def("patches", pair[0]) if pair[0] != &"" else null
			if patch != null:
				lays.append("%s (%s s) %s" % [String(patch.display_name).to_lower(), _n(patch.seconds), pair[1]])
		if not lays.is_empty():
			extra.append("leaves " + ", ".join(lays))
		if a.kind == &"projectile" and a.strikes > 0.0:
			extra.append("sets the ground and the nearest tree within %s m alight where it strikes" % _n(a.strikes))
		match a.corpse_effect:
			&"cook": extra.append("cooks bodies (+50 % food)")
			&"freeze": extra.append("freezes bodies (no rotting for %s min)" % _n(a.corpse_seconds / 60.0, 0))
		if a.crater_radius > 0.0:
			extra.append("knocks a small crater where it lands")
		if a.dig_boost != 1.0:
			extra.append("hold while digging: digs %s× faster and wider" % _n(a.dig_boost))
		rows.append(["**%s**" % a.display_name, ", ".join(users), cost, reach, hit, "; ".join(extra)])
	return _table(["Ability", "Species", "Cost (bar of 100)", "Reach", "Damage", "Effects"], rows)


func stages() -> String:
	var list: Array = reg.all("growth")
	list.sort_custom(func(x: Resource, y: Resource) -> bool: return x.from_day < y.from_day)
	var rows: Array = []
	for s: Resource in list:
		var start := "start" if s.from_day == 0.0 else "day %s (%s)" % [_n(s.from_day), _duration(s.from_day * DAY_MINUTES)]
		var flight := "—"
		if not s.is_egg:
			flight = "yes" if s.can_fly else "glides down only"
			if s.flight_cost != 1.0:
				flight += ", flapping tires ×%s" % _n(s.flight_cost)
		var notes := PackedStringArray()
		if s.is_egg:
			notes.append("rock it (move keys) to hatch sooner")
		if s.starts_in_nest:
			notes.append("lives in the nest")
		if s.mother_feeds and not s.is_egg:
			notes.append("fed by its mother")
		if s.follows_parent:
			notes.append("follows its parent")
		if s.leaves_nest:
			notes.append("leaves the nest")
		if s.can_nest:
			notes.append("can build a nest and court")
		var egg: bool = s.is_egg
		rows.append([
			"**%s**" % s.display_name, start, _pct(s.size), _pct(s.health), "—" if egg else _pct(s.capacity),
			"none" if egg else "×%s" % _n(s.hunger), "—" if egg else _pct(s.stamina), "—" if egg else _pct(s.speed),
			"—" if egg else _pct(s.strength), "—" if egg else _pct(s.dig),
			_pct(s.ability) if s.ability > 0.0 else "none", flight, ", ".join(notes),
		])
	return _table(["Stage", "From (at ×1 speed)", "Size", "Health", "Food & water bars", "Hunger",
			"Stamina", "Speed", "Strength", "Digging", "Ability", "Flight", "Notes"], rows)


func foods() -> String:
	var rows: Array = []
	for f: Resource in reg.all("foods"):
		var sources := PackedStringArray()
		for p: Resource in reg.all("flora"):
			if p.food == f.id:
				sources.append(p.display_name)
		for a: Resource in reg.all("fauna"):
			if a.meat_food == f.id:
				sources.append(a.display_name)
		for c: Resource in reg.all("crops"):
			if c.food == f.id:
				sources.append("%s field" % c.display_name)
		for g: Resource in reg.all("goods"):
			if g.food == f.id:
				sources.append("a farm's store")
				break
		if f.id == &"dragon_meat":
			sources.append("a dead dragon")
		var recharge := PackedStringArray()
		for d: Resource in reg.all("dragons"):
			if d.energy_foods.has(f.id):
				recharge.append("%s +%s" % [d.display_name, _n(d.energy_foods[f.id])])
		if f.id == &"dragon_meat":
			recharge.append("its own species +%s" % _n(reg.all("dragons")[0].same_type_energy))
		rows.append(["**%s**" % f.display_name, _n(f.food), _n(f.water), ", ".join(sources) if not sources.is_empty() else "—",
				", ".join(recharge) if not recharge.is_empty() else "—"])
	return _table(["Food", "Food a portion", "Water a portion", "Comes from", "Ability bar a portion"], rows)


func fauna() -> String:
	var lv: Resource = reg.get_def("levelling", &"default")
	var rows: Array = []
	for a: Resource in reg.all("fauna"):
		var places := PackedStringArray()
		for b: StringName in _by_value(a.habitats):
			places.append(_name("biomes", b))
		var farms := PackedStringArray()
		for f: Resource in reg.all("farms"):
			if f.pens.has(a.id):
				farms.append(f.display_name)
		if not farms.is_empty():
			places.append("farm pens (%s)" % ", ".join(farms))
		var group := _n(a.group_min) if a.group_min == a.group_max else "%s–%s" % [_n(a.group_min), _n(a.group_max)]
		var notes := PackedStringArray()
		if not a.prey.is_empty():
			notes.append("hunts %s" % _names("fauna", a.prey).to_lower())
		if a.attack_dragon_below > 0.0:
			notes.append("attacks eggs and dragons under %s m long" % _n(a.attack_dragon_below))
		if a.dragon_ally:
			notes.append("friend of dragons: attacks whatever hurts a dragon within %s m" % _n(a.defend_range))
		var kill := LevelRules.kill_xp(a.mass, lv)
		rows.append([
			"**%s**" % a.display_name, String(a.behaviour), ", ".join(places), group, _n(a.max_health),
			"%s kg" % _n(a.mass), "%s (%s)" % [_n(a.meat), _name("foods", a.meat_food).to_lower()],
			_n(a.run_speed), "%s (hunted %s)" % [_n(kill), _n(kill * lv.hunt_xp_factor)], "; ".join(notes),
		])
	return _table(["Animal", "Kind", "Lives in (most first)", "Group", "Health", "Weight", "Food in its body",
			"Top speed (m/s)", "XP for a kill", "Notes"], rows)


func biomes() -> String:
	var list: Array = reg.all("biomes")
	list.sort_custom(func(x: Resource, y: Resource) -> bool: return x.priority > y.priority)
	var rows: Array = []
	for b: Resource in list:
		var plants := PackedStringArray()
		for f: StringName in _by_value(b.flora):
			plants.append(_name("flora", f))
		var animals := PackedStringArray()
		var dens := {}
		for a: Resource in reg.all("fauna"):
			if a.habitats.has(b.id):
				dens[a.id] = a.habitats[b.id]
		for a: StringName in _by_value(dens):
			animals.append(_name("fauna", a))
		var home := PackedStringArray()
		for d: Resource in reg.all("dragons"):
			if b.id in d.home_biomes:
				home.append(d.display_name)
		var grass := "—"
		if b.grass_density > 0.0:
			grass = "%d %%, %.1f m tall" % [roundi(b.grass_density * 100.0), b.grass_height]
			if b.grass_patch_size > 0.0:
				grass = "%.1f m tall in patches (%d %% of the ground), %.1f m between" % [b.grass_height,
						roundi(b.grass_patch_cover * 100.0), b.grass_height * b.grass_between_height]
		rows.append(["**%s**" % b.display_name, ", ".join(plants), ", ".join(animals) if not animals.is_empty() else "—",
				", ".join(home) if not home.is_empty() else "—", grass])
	return _table(["Biome", "Plants (most first)", "Animals (most first)", "Home of", "Grass"], rows)


func flora() -> String:
	var rows: Array = []
	for p: Resource in reg.all("flora"):
		var grows := PackedStringArray()
		var dens := {}
		for b: Resource in reg.all("biomes"):
			if b.flora.has(p.id):
				dens[b.id] = b.flora[p.id]
		for b: StringName in _by_value(dens):
			grows.append(_name("biomes", b))
		var food := "—"
		if p.food != &"":
			food = "%s × %s, regrows in %s min" % [_n(p.servings), _name("foods", p.food).to_lower(), _n(p.regrow_seconds / 60.0, 1)]
		var gives := "—"
		if p.gives != &"":
			gives = "%s × %s" % [_n(p.gives_count), _name("things", p.gives).to_lower()]
		rows.append(["**%s**" % p.display_name, ", ".join(grows), food, gives, "yes" if p.climbable else ""])
	return _table(["Plant", "Grows in (most first)", "Eat (hold F)", "Claw it for (right mouse)", "Cling to it"], rows)


func ancient_trees() -> String:
	var rows: Array = []
	for t: Resource in reg.all("ancient_trees"):
		var where := PackedStringArray()
		for b: Resource in reg.all("biomes"):
			if b.ancient_tree == t.id and b.ancient_tree_chance > 0.0:
				where.append("%s (%s %% of 1 km squares)" % [b.display_name, _n(b.ancient_tree_chance * 100.0, 0)])
		var shape := AncientTreeShape.new(t)
		rows.append(["**%s**" % t.display_name, ", ".join(where) if not where.is_empty() else "—",
				"%s m" % _n(shape.crown_floor(), 0), "%s m" % _n(shape.bounds.end.y, 0), "%s m" % _n(shape.reach, 0),
				"%s m/s (%s min to the crown)" % [_n(t.climb_speed, 1), _n(shape.crown_floor() / t.climb_speed / 60.0, 0)]])
	return _table(["Tree", "Grows in", "Crown floor", "Top", "Reach from the trunk", "Climb (a human)"], rows)


func materials() -> String:
	var rows: Array = []
	for kind: String in ["things", "parts"]:
		for t: Resource in reg.all(kind):
			var wanted := PackedStringArray()
			for n: Resource in reg.all("nests"):
				if n.materials.has(t.id):
					wanted.append("%s %s" % [_name("dragons", n.id), _n(n.materials[t.id])])
			var from := "a dead dragon (bite it to tear one off)"
			if kind == "things":
				var plants := PackedStringArray()
				for p: Resource in reg.all("flora"):
					if p.gives == t.id:
						plants.append(p.display_name.to_lower())
				from = "claw a " + ", ".join(plants)
			var gift := "worth %s %% interest" % _n(t.gift_value * 100.0, 0) if kind == "parts" else "nothing"
			rows.append(["**%s**" % t.display_name, "%s kg" % _n(t.mass), from, ", ".join(wanted), gift])
	return _table(["Item", "Weight", "Where from", "Nests that want it", "As a courtship gift"], rows)


func nests() -> String:
	var rows: Array = []
	for n: Resource in reg.all("nests"):
		var d: Resource = reg.get_def("dragons", n.id)
		var land: Array = n.biomes if not n.biomes.is_empty() else d.home_biomes
		var mats := PackedStringArray()
		for m: StringName in n.materials:
			var def: Resource = reg.get_def("things", m)
			if def == null:
				def = reg.get_def("parts", m)
			mats.append("%s %s" % [_n(n.materials[m]), def.display_name.to_lower()])
		rows.append([
			"**%s**" % d.display_name, _names("biomes", land),
			_range(n.temperature_min, n.temperature_max, -100.0, 100.0, ""),
			_range(n.enclosure_min * 100.0, n.enclosure_max * 100.0, 0.0, 100.0, " %"),
			_range(n.depth_min, n.depth_max, 0.0, 100000.0, " m"),
			"%s m" % _n(n.water_max), ", ".join(mats),
		])
	return _table(["Species", "Land", "Warmth (−1 cold … 1 hot)", "Shelter (enclosed)", "Depth below the surface",
			"Water within", "Materials"], rows)


func xp() -> String:
	var lv: Resource = reg.get_def("levelling", &"default")
	var rows := [
		["Eating", "%s per point of food that goes into the food bar" % _n(lv.xp_per_food)],
		["Killing an animal", "%s per kg of its weight (at least %s, at most %s)" % [_n(lv.xp_per_kg), _n(lv.xp_min_kill), _n(lv.xp_max_kill)]],
		["…marked by the hunt sense", "×%s the kill XP" % _n(lv.hunt_xp_factor)],
		["Killing a human", "×%s an animal's of the same weight (a knight ×%s more)" % [_n(lv.xp_human_factor), _n(HumanDef.by_id(&"knight").xp_factor)]],
		["Killing a dragon", "%s × its size (an adult %s, a juvenile %s)" % [_n(lv.xp_dragon_kill), _n(lv.xp_dragon_kill), _n(lv.xp_dragon_kill * 0.5)]],
		["Each in-game day alive", _n(lv.xp_per_day)],
		["Growing into a new stage (hatching too)", _n(lv.xp_stage)],
		["An egg of your nest hatches", _n(lv.xp_hatch)],
		["A young of your nest grows up and leaves", _n(lv.xp_raised)],
	]
	return _table(["Source", "XP"], rows)


func levels() -> String:
	var lv: Resource = reg.get_def("levelling", &"default")
	var head := ["Level"]
	var row := ["Total XP"]
	for l: int in [2, 3, 5, 10, 20, 30, 50, 75, lv.max_level]:
		head.append(str(l))
		row.append(_n(round(lv.level_base * pow(l - 1, lv.level_power)), 0))
	return _table(head, [row])


func upgrades() -> String:
	var lv := reg.get_def("levelling", &"default") as LevellingDef
	var said := {
		"health": "+%s %% health and healing", "stamina": "+%s %% stamina and its recovery",
		"dig": "+%s %% digging speed", "strength": "+%s %% bite and claw damage",
		"ability": "+%s %% ability damage and effect", "hunger": "%s %% food and water drain",
		"climb": "+%s %% climb speed when flapping", "senses": "+%s %% hunt sense time and reach",
		"zoom": "%s %% drag in a zoom climb", "size": "+%s %% body size",
	}
	var rows: Array = []
	for u: Resource in reg.all("upgrades"):
		var per := PackedStringArray()
		for g: StringName in UpgradeDef.GROUPS:
			var v: float = u.get(g)
			if v != 0.0:
				per.append(said.get(String(g), String(g) + " %s %%") % _n(v * 100.0))
		rows.append(["**%s**" % u.display_name, u.description, ", ".join(per), "%s a tier, up to %s" % [_n(u.max_rank), _n(UpgradeRules.rank_cap(u, lv))],
				"%s point%s" % [_n(u.cost), "" if u.cost == 1 else "s"], _n(u.min_level)])
	return _table(["Upgrade", "What it does", "Each rank", "Ranks", "Cost a rank", "From level"], rows)


# --- Helpers ----------------------------------------------------------------

func castles() -> String:
	var list: Array = reg.all("castles")
	list.sort_custom(func(x: Resource, y: Resource) -> bool: return x.footprint > y.footprint)
	var rows: Array = []
	for c: Resource in list:
		var biomes := PackedStringArray()
		for b: StringName in _by_value(c.biome_weights):
			biomes.append(_name("biomes", b))
		var towers := "4 corner"
		if c.side_towers > 0:
			towers += ", %d on each side" % c.side_towers
		if c.gate_towers:
			towers += ", 2 by the gate"
		var garrison := PackedStringArray()
		for role: Variant in c.garrison:
			garrison.append("%d %s" % [int(c.garrison[role]), String(role).replace("_", " ")])
		rows.append(["**%s**" % c.display_name, ", ".join(biomes), "%s m" % _n(c.footprint),
				"%s m" % _n(c.wall_height), "%s (%s m)" % [towers, _n(c.tower_height)], "%s m" % _n(c.keep_height),
				", ".join(garrison) if not garrison.is_empty() else "—", str(c.catapults) if c.catapults > 0 else "—",
				str(c.stable) if c.stable > 0 else "—",
				("%d–%d" % [c.farms_min, c.farms_max]) if c.farms_max > c.farms_min else str(c.farms_max)])
	return _table(["Style", "Built in (most first)", "Size", "Walls", "Towers (high)", "Keep", "Garrison", "Catapults", "Horses", "Farms"], rows)


## The farm styles: where, yard and buildings, animals, fields and people.
func farms() -> String:
	var list: Array = reg.all("farms")
	list.sort_custom(func(x: Resource, y: Resource) -> bool: return String(x.id) < String(y.id))
	var rows: Array = []
	for f: Resource in list:
		var biomes := PackedStringArray()
		for b: StringName in _by_value(f.biome_weights):
			biomes.append(_name("biomes", b))
		var animals := PackedStringArray()
		for kind: StringName in _by_value(f.pens):
			var n := int(f.pens[kind])
			var word := String(kind).replace("_", " ")
			animals.append("%d %s" % [n, word if n == 1 or word.ends_with("sheep") else word + "s"])
		var crops := PackedStringArray()
		for crop: StringName in _by_value(f.crop_weights):
			crops.append(String(crop).replace("_", " "))
		rows.append(["**%s**" % f.display_name, ", ".join(biomes), "%s m" % _n(f.yard),
				", ".join(animals) if not animals.is_empty() else "—",
				"%d plots of %s m" % [f.plots, _n(f.plot_size)] if f.plots > 0 else "—",
				", ".join(crops) if not crops.is_empty() else "—", str(f.farmers)])
	return _table(["Style", "Built in (most first)", "Yard", "Animals", "Fields", "Crops (most first)", "Farmers"], rows)


## Field crops: growing times, watering, harvest and what a dragon gets.
func crops() -> String:
	var list: Array = reg.all("crops")
	list.sort_custom(func(x: Resource, y: Resource) -> bool: return String(x.id) < String(y.id))
	var rows: Array = []
	var names := ["sown", "sprouting", "growing"]
	for c: Resource in list:
		var water := PackedStringArray()
		for st: int in c.water_stages:
			water.append(names[st - 2])
		var food: Resource = reg.get_def("foods", c.food)
		var hours: PackedFloat32Array = c.stage_hours
		rows.append(["**%s**" % c.display_name, "%s h (%s days)" % [_n(c.total_hours()), _n(snappedf(c.total_hours() / 24.0, 0.1))],
				"%s / %s / %s h" % [_n(hours[0]), _n(hours[1]), _n(hours[2])], ", ".join(water),
				"%d %s" % [c.yield_amount, String(c.yield_good).replace("_", " ")],
				"%s portions of %s (food %s, water %s each)" % [_n(c.portions), food.display_name if food != null else c.food,
						_n(food.food) if food != null else "?", _n(food.water) if food != null else "?"],
				"%s h" % _n(c.spoil_hours)])
	return _table(["Crop", "Sown to ripe", "Sown / sprouting / growing", "Needs water when", "Harvest", "A ripe field for a dragon", "Spoils after"], rows)


## Farm goods: weight, what a dragon gets from a unit, where they come from.
func goods() -> String:
	var rows: Array = []
	for g: Resource in reg.all("goods"):
		var sources := PackedStringArray()
		for c: Resource in reg.all("crops"):
			if c.yield_good == g.id:
				sources.append("%s field (%d a harvest)" % [c.display_name, c.yield_amount])
		for a: Resource in reg.all("fauna"):
			if a.produce == g.id:
				sources.append("%s (%s)" % [a.display_name, "laid" if a.produce_by == &"self" else "a farmer"])
		var food: Resource = reg.get_def("foods", g.food) if g.food != &"" else null
		var eat := "— (not food)"
		if food != null:
			eat = "%s portions of %s (food %s)" % [_n(g.portions), food.display_name.to_lower(), _n(food.food * g.portions, 1)]
		rows.append(["**%s**" % g.display_name, "%s kg" % _n(g.weight), eat, ", ".join(sources) if not sources.is_empty() else "—",
				"%s coin" % _n(g.base_price)])
	return _table(["Good", "A unit weighs", "A unit for a dragon", "Comes from", "Base price"], rows)


## Raid sizes by level for each castle style and difficulty, and whether a
## full fire mate alone at home drives the party off (an off-screen raid).
func raids() -> String:
	var list: Array = reg.all("castles")
	list.sort_custom(func(x: Resource, y: Resource) -> bool: return x.footprint < y.footprint)
	var fire: Resource = reg.get_def("dragons", &"fire")
	var full: float = fire.max_health * GrowthRules.adult(GrowthRules.stages()).health
	var mate := RaidRules.mate_power(fire, full)
	var head: Array = ["Your level"]
	for c: Resource in list:
		head.append("From a %s (easy / normal / hard)" % String(c.display_name).to_lower())
	head.append("A full Fire mate alone at home (normal)")
	var rows: Array = []
	for level in [1, 2, 5, 6, 10, 15, 20, 30, 50, 100]:
		var row: Array = [str(level)]
		var holds := PackedStringArray()
		for c: Resource in list:
			var site := CastleSite.new()
			site.def = c
			var g := CastleGarrison.of(site)
			var sizes := PackedStringArray()
			for ratio: float in [WorldSettings.PRESETS["easy"]["raids"], WorldSettings.PRESETS["normal"]["raids"], WorldSettings.PRESETS["hard"]["raids"]]:
				sizes.append(str(RaidRules.group_size(level, ratio, g, c)))
			row.append(" / ".join(sizes))
			var size := RaidRules.group_size(level, 1.0, g, c)
			var roles := RaidRules.party_roles(g.roles(), g.left, size)
			var r := RaidRules.settle(roles.size(), RaidRules.party_power(roles), mate, full, 1)
			holds.append("%s: %s" % [String(c.display_name).to_lower(), "loses" if r["raiders_win"] else "drives them off"])
		row.append(", ".join(holds))
		rows.append(row)
	return _table(head, rows)


func humans() -> String:
	var lv: Resource = reg.get_def("levelling", &"default")
	var rows: Array = []
	for h: Resource in reg.all("humans"):
		var arms := String(h.weapon)
		if h.shield:
			arms += " and shield"
		if h.mail:
			arms += ", mail"
		if h.plate:
			arms += ", plate"
		if h.mounted:
			arms += ", on a horse"
		var kill: float = LevelRules.creature_kill_xp(h, false, lv)
		rows.append(["**%s**" % h.display_name, "on a farm" if h.role == &"farmer" else ("on the walls" if h.post == &"wall" else "in the courtyard"), arms,
				_n(h.max_health), _pct(h.armour), _pct(h.breath_resist), "%s every %s s (reach %s m)" % [_n(h.bite_damage), _n(h.attack_interval), _n(h.attack_range)],
				"%s m" % _n(h.sight), _n(h.run_speed), _pct(1.0 - h.morale),
				"%s (%s)" % [_n(h.meat), _name("foods", h.meat_food).to_lower()], _n(kill, 0)])
	return _table(["Human", "Stands", "Arms", "Health", "Armour (damage taken off)", "Breath taken off (after armour)", "Strikes", "Sees an adult dragon at",
			"Top speed (m/s)", "Runs below (health)", "Food in its body", "XP for a kill"], rows)


## A human player's weapons (Phase 22 part C).
func weapons() -> String:
	var rows: Array = []
	for w: Resource in reg.all("weapons"):
		var name := String(w.display_name) + (" and shield" if w.shield else "")
		var attack := ""
		var reach := ""
		var between := ""
		if w.couch:
			attack = "hold to couch it; at %s m/s or faster the first thing the tip meets is struck once" % _n(w.charge_min_speed, 0)
			reach = "%s m" % _n(w.reach)
			between = "%s s after a strike" % _n(w.swing_time)
		elif w.missile == &"":
			attack = "a swing (%s° each side)" % _n(w.arc, 0) if w.held != &"spear" else "a thrust (%s° each side)" % _n(w.arc, 0)
			reach = "%s m" % _n(w.reach)
			between = "%s s" % _n(w.swing_time)
		elif w.reload:
			attack = "a press shoots"
			reach = "flies %s m/s" % _n(w.missile_speed, 0)
			between = "reloads in %s s" % _n(w.draw_time)
		else:
			attack = "hold to draw (full in %s s), let go to loose; under %s %% nothing flies" % [_n(w.draw_time), _n(w.min_draw * 100.0, 0)]
			reach = "flies %s m/s at a full draw" % _n(w.missile_speed, 0)
			between = "—"
		var block := "—"
		if w.missile == &"" and w.block_share > 0.0:
			block = "%s less from in front (%s°), %s stamina a blocked hit" % [_pct(w.block_share), _n(w.block_arc, 0), _n(w.block_stamina)]
		var dmg: String = _n(w.damage) + (" at a full draw" if w.missile != &"" and not w.reload else "") + (" at a full gallop" if w.couch else "")
		var used: String = {"both": "on foot and on a horse", "foot": "on foot only", "horse": "on a horse only"}.get(String(w.use_on), "")
		rows.append(["**%s**" % name, used, attack, block, dmg, reach, between, _n(w.stamina)])
	return _table(["Weapon", "Used", "Left mouse", "Right mouse (hold)", "Damage", "Reach", "Time between", "Stamina"], rows)


static func _table(head: Array, rows: Array) -> String:
	var lines := PackedStringArray()
	lines.append("| " + " | ".join(PackedStringArray(head)) + " |")
	var rule := PackedStringArray()
	for _h in head:
		rule.append("---")
	lines.append("|" + "|".join(rule) + "|")
	for r: Array in rows:
		var cells := PackedStringArray()
		for c: Variant in r:
			cells.append(str(c).replace("|", "\\|"))
		lines.append("| " + " | ".join(cells) + " |")
	return "\n".join(lines)


## A number with at most `decimals` decimals and no trailing zeros.
static func _n(x: float, decimals: int = 2) -> String:
	var s := String.num(x, decimals)
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return s.replace("-", "−")


static func _pct(x: float) -> String:
	return "%s %%" % _n(x * 100.0, 0)


static func _duration(minutes: float) -> String:
	if minutes < 60.0:
		return "%s min" % _n(minutes, 0)
	return "%s h" % _n(minutes / 60.0, 1)


static func _range(lo: float, hi: float, any_lo: float, any_hi: float, unit: String) -> String:
	var has_lo := lo > any_lo
	var has_hi := hi < any_hi
	if has_lo and has_hi:
		return "%s–%s%s" % [_n(lo), _n(hi), unit]
	if has_lo:
		return "≥ %s%s" % [_n(lo), unit]
	if has_hi:
		return "≤ %s%s" % [_n(hi), unit]
	return "any"


## Keys of `d` by value, highest first (ties by key).
static func _by_value(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort_custom(func(x: Variant, y: Variant) -> bool:
		return d[x] > d[y] or (d[x] == d[y] and String(x) < String(y)))
	return keys


func _name(kind: String, id: StringName) -> String:
	var def: Resource = reg.get_def(kind, id)
	if def == null:
		return String(id)
	var shown: Variant = def.get("display_name")
	return String(shown) if shown != null and shown != "" else String(id).capitalize()


func _names(kind: String, ids: Array) -> String:
	var out := PackedStringArray()
	for id: StringName in ids:
		out.append(_name(kind, id))
	return ", ".join(out)
