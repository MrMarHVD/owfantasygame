class_name LevelProgressXpPolicy
extends ChakraXpPolicy
## Opening chakras spends experience earned since the current level was
## reached. This delays the next level-up but never removes a level.


func get_available_experience(progression: LevelProgression) -> int:
	return progression.get_experience_into_level()


func spend(progression: LevelProgression, amount: int) -> void:
	progression.spend_experience(amount)


func get_policy_name() -> StringName:
	return &"level_progress"
