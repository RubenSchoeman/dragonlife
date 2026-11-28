class_name LineageRules
extends RefCounted
## What a young dragon takes from its two parents (Phase 31): one element
## from each (picked by the egg's seed; a pure parent always gives its one),
## and the body species of one of them, half and half. Two of the same
## element make a pure young, two different ones a hybrid (HybridDef). It
## eats what the young of either parent's species eat ("kin": the species
## it did not take its body from). Plain rules (no scene tree).
## See docs/design/kin.md, "Lineage".


## {"species": StringName (body), "kin": StringName (the other parent's
## species), "elements": Array[StringName] (one, or two sorted)} of a young
## of parents a (`species_a`, `elements_a`) and b, from `seed`.
static func child(seed: int, species_a: StringName, elements_a: Array, species_b: StringName, elements_b: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var from_a := pick(elements_a, species_a, rng)
	var from_b := pick(elements_b, species_b, rng)
	var body_a := rng.randf() < 0.5
	return {"species": species_a if body_a else species_b, "kin": species_b if body_a else species_a,
			"elements": combine(from_a, from_b)}


## One of `elements` (or `fallback` when there are none).
static func pick(elements: Array, fallback: StringName, rng: RandomNumberGenerator) -> StringName:
	if elements.is_empty():
		return fallback
	if elements.size() == 1:
		return StringName(str(elements[0]))
	return StringName(str(elements[rng.randi_range(0, elements.size() - 1)]))


## The elements of a dragon given two: one when they match, else both,
## sorted (so a pair has one spelling).
static func combine(a: StringName, b: StringName) -> Array[StringName]:
	if a == b:
		return [a]
	var out: Array[StringName] = [a, b]
	out.sort_custom(func(x: StringName, y: StringName) -> bool: return String(x) < String(y))
	return out


## `elements` read from a save or record (any Array of strings), or
## [`fallback`] when missing or empty.
static func read(value: Variant, fallback: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if value is Array:
		for e: Variant in value:
			if str(e) != "":
				out.append(StringName(str(e)))
	if out.is_empty():
		out.append(fallback)
	return out


## `elements` as saved (an Array of Strings).
static func write(elements: Array[StringName]) -> Array:
	var out := []
	for e in elements:
		out.append(String(e))
	return out
