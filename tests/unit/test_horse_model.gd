extends TestCase

const MODEL := preload("res://scenes/characters/horse_model.tscn")


func test_seeded_coats_are_stable_across_instances() -> void:
	var a := track(MODEL.instantiate())
	var b := track(MODEL.instantiate())
	var coats := {}
	for seed_value in 100:
		a.set_coat(seed_value)
		b.set_coat(seed_value)
		assert_eq(a.coat_index, b.coat_index)
		coats[a.coat_index] = true
	assert_eq(coats.size(), 6)
