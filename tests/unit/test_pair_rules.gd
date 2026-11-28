extends GutTest
## PairRules: two players pairing by displaying to each other near a nest
## one of them owns. See docs/design/nesting.md, "Courtship between players".

var fire: DragonDef
var earth: DragonDef
var adult: GrowthStageDef
var juvenile: GrowthStageDef


func before_each() -> void:
	fire = DragonDef.load_by_id(&"fire")
	earth = DragonDef.load_by_id(&"earth")
	adult = GrowthRules.adult(GrowthRules.stages())
	juvenile = GrowthRules.by_id(&"juvenile")


func _side(p_name: String, nest_distance: float = INF) -> PairSide:
	var s := PairSide.new()
	s.name = p_name
	s.species = fire
	s.stage = adult
	if nest_distance < INF:
		s.nest = BuiltNest.new()
		s.nest.id = 1 if p_name == "Ann" else 2
		s.nest.owner = p_name
		s.nest.species = &"fire"
		s.nest_distance = nest_distance
	return s


func test_two_adults_at_a_nest_pair() -> void:
	var a := _side("Ann", 5.0)
	var b := _side("Bob")
	assert_eq(PairRules.refusal(a, b, 4.0), "")
	assert_eq(PairRules.home_of(a, b), a.nest)
	assert_eq(PairRules.refusal(b, a, 4.0), "", "whoever displays first")


func test_who_may_not_pair() -> void:
	var a := _side("Ann", 5.0)
	var b := _side("Bob")
	assert_string_contains(PairRules.refusal(a, b, PairRules.PAIR_RANGE + 1.0), "Come within")
	b.stage = juvenile
	assert_string_contains(PairRules.refusal(a, b, 4.0), "grown")
	b.stage = adult
	b.species = earth
	assert_eq(PairRules.refusal(a, b, 4.0), "", "two species pair (Phase 31)")
	b.species = fire
	b.dead = true
	assert_string_contains(PairRules.refusal(a, b, 4.0), "living")
	b.dead = false
	b.has_mate = true
	assert_eq(PairRules.refusal(a, b, 4.0), "Bob has a mate already")
	b.has_mate = false
	a.nest.mate = {"species": "fire"}
	assert_eq(PairRules.refusal(a, b, 4.0), "Ann has a mate already", "a nest with a mate")
	a.nest.mate = {}
	a.nest.partner = "Cid"
	assert_eq(PairRules.refusal(a, b, 4.0), "Ann shares a nest already")


func test_they_need_a_nest_near() -> void:
	var a := _side("Ann", PairRules.NEST_RANGE + 1.0)
	var b := _side("Bob")
	assert_null(PairRules.home_of(a, b))
	assert_string_contains(PairRules.refusal(a, b, 4.0), "nest one of you built")
	assert_string_contains(PairRules.refusal(_side("Ann"), b, 4.0), "nest one of you built", "neither has one")


func test_the_nearer_nest_is_kept_and_the_other_must_be_empty() -> void:
	var a := _side("Ann", 20.0)
	var b := _side("Bob", 3.0)
	assert_eq(PairRules.home_of(a, b), b.nest)
	assert_eq(PairRules.refusal(a, b, 4.0), "", "Ann's empty nest is given up")
	a.nest.young = [{"id": 1, "species": "fire", "age": 0.0}]
	assert_string_contains(PairRules.refusal(a, b, 4.0), "Ann's nest holds 1 egg")
	b.nest.young = [{"id": 1, "species": "fire", "age": 0.0}]
	a.nest_distance = 1.0
	assert_string_contains(PairRules.refusal(a, b, 4.0), "Bob's nest holds", "now Bob's would be given up")


func test_a_display_answers_a_recent_one() -> void:
	assert_true(PairRules.answers(10.0, 5.0))
	assert_true(PairRules.answers(10.0, 10.0 - PairRules.ANSWER_SECONDS))
	assert_false(PairRules.answers(10.0, 10.0 - PairRules.ANSWER_SECONDS - 0.1))
	assert_false(PairRules.answers(10.0, -1.0), "never displayed")


func test_paired_lines() -> void:
	var lines := "\n".join(PairRules.paired_lines("Bob", true))
	assert_string_contains(lines, "You and Bob are a pair")
	assert_string_contains(lines, "old nest is given up")
	assert_false("\n".join(PairRules.paired_lines("Bob", false)).contains("old nest"))
