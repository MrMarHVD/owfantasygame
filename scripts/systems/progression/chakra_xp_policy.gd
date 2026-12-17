class_name ChakraXpPolicy
extends Resource
## Decides where the experience for opening a chakra comes from.
##
## The design leaves open whether opening a chakra spends level progress or a
## separate pool, so the rule is swappable data on `CharacterSheet.xp_policy`:
## - `SpendablePoolXpPolicy` (default): spends `spendable_experience`; level
##   progress is untouched.
## - `LevelProgressXpPolicy`: spends experience earned within the current level;
##   delays the next level but never removes one.
## Subclass this for other rules (e.g. a mix, or a dedicated currency).


## Experience currently available for spending under this policy.
func get_available_experience(_progression: LevelProgression) -> int:
	push_error("ChakraXpPolicy.get_available_experience() must be overridden")
	return 0


## Deducts `amount`. Callers check availability first.
func spend(_progression: LevelProgression, _amount: int) -> void:
	push_error("ChakraXpPolicy.spend() must be overridden")


func get_policy_name() -> StringName:
	return &"abstract"
