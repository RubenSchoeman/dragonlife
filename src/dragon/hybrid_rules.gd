class_name HybridRules
extends RefCounted
## What a dragon's elements make of it (Phase 31): its ability and its
## colours. One element: its species' own. Two: the hybrid's (HybridDef)
## ability, its colours leaning towards the hybrid's tint and its wings
## those of the other element's species. Plain rules (no scene tree).
## See docs/design/kin.md.


## The hybrid of `elements` (two), or null (one element, or no such pair).
static func find(elements: Array[StringName], list: Array = ContentRegistry.all("hybrids")) -> HybridDef:
	if elements.size() != 2:
		return null
	for h: HybridDef in list:
		if h.is_of(elements[0], elements[1]):
			return h
	return null


## The ability id of a dragon of `species` with `elements`.
static func ability_id(species: DragonDef, elements: Array[StringName], list: Array = ContentRegistry.all("hybrids")) -> StringName:
	var h := find(elements, list)
	return h.ability if h != null and h.ability != &"" else species.ability


## The species whose element is `element` (null = none).
static func species_of(element: StringName) -> DragonDef:
	for d: DragonDef in ContentRegistry.all("dragons"):
		if d.element_id() == element:
			return d
	return null


## The element of `elements` that is not `species`'s own (&"" = none).
static func other_element(species: DragonDef, elements: Array[StringName]) -> StringName:
	for e in elements:
		if e != species.element_id():
			return e
	return &""


## Colours `def` (a grown copy, changed in place) for `elements`: a hybrid
## leans towards its tint; its wings are the other element's species'.
static func tint(def: DragonDef, elements: Array[StringName], list: Array = ContentRegistry.all("hybrids")) -> void:
	var h := find(elements, list)
	if h == null:
		return
	var other := species_of(other_element(def, elements))
	if other != null:
		def.color_wing = other.color_wing
		def.color_belly = def.color_belly.lerp(other.color_belly, 0.5)
		def.glow_color = def.glow_color.lerp(other.glow_color, 0.5)
	def.color_body = def.color_body.lerp(h.tint, h.tint_share)
	def.color_belly = def.color_belly.lerp(h.tint, h.tint_share * 0.5)
	def.color_wing = def.color_wing.lerp(h.tint, h.tint_share)


## What to call a dragon of `species` with `elements` ("Steam dragon
## (fire)" for a hybrid, else the species' name).
static func name_of(species: DragonDef, elements: Array[StringName]) -> String:
	var h := find(elements)
	if h == null:
		return species.display_name
	return "%s (%s body)" % [h.display_name, String(species.id)]
