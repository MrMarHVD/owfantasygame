class_name SpendablePoolXpPolicy
extends ChakraXpPolicy
## Opening chakras spends the separate spendable experience pool; level
## progress is unaffected. Default policy.


func get_available_experience(progression: LevelProgression) -> int:
	return progression.spendable_experience


func spend(progression: LevelProgression, amount: int) -> void:
	progression.spend_spendable_experience(amount)


func get_policy_name() -> StringName:
	return &"spendable_pool"
