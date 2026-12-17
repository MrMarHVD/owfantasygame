class_name LevelProgression
extends Node
## Experience and level of one character.
##
## Two experience counters are tracked:
## - `experience`: drives the level via the `LevelCurveDef` milestones.
## - `spendable_experience`: a separate pool that grows with every gain and can
##   be spent (e.g. on opening chakras) without affecting level progress.
## Which counter is spent is decided by a `ChakraXpPolicy`, not here.
## The level never decreases, even if `experience` is spent.
##
## Every `levels_per_chakra_slot` levels the character earns one chakra slot.

signal experience_changed(experience: int, spendable_experience: int)
signal leveled_up(new_level: int, old_level: int)
signal chakra_slot_earned(total_slots: int)

@export var level_curve: LevelCurveDef
@export var levels_per_chakra_slot: int = 10

var level: int = 1
var experience: int = 0
var spendable_experience: int = 0
## Total ever earned; unaffected by spending. Useful for stats/UI.
var lifetime_experience: int = 0


func setup(curve: LevelCurveDef, chakra_slot_interval: int = 10) -> void:
	level_curve = curve
	levels_per_chakra_slot = chakra_slot_interval


func add_experience(amount: int) -> void:
	if amount <= 0:
		return
	experience += amount
	spendable_experience += amount
	lifetime_experience += amount
	experience_changed.emit(experience, spendable_experience)
	_update_level()


## Removes experience from level progress (never lowers the level).
func spend_experience(amount: int) -> void:
	experience = maxi(experience - amount, 0)
	experience_changed.emit(experience, spendable_experience)


func spend_spendable_experience(amount: int) -> void:
	spendable_experience = maxi(spendable_experience - amount, 0)
	experience_changed.emit(experience, spendable_experience)


## Experience earned since reaching the current level.
func get_experience_into_level() -> int:
	return maxi(experience - level_curve.get_xp_for_level(level), 0)


## Experience still needed for the next level (0 at max level).
func get_experience_to_next_level() -> int:
	if level >= level_curve.get_max_level():
		return 0
	return maxi(level_curve.get_xp_for_level(level + 1) - experience, 0)


func get_chakra_slots_earned() -> int:
	if levels_per_chakra_slot <= 0:
		return 0
	@warning_ignore("integer_division")
	return level / levels_per_chakra_slot


## Sets level directly (debug tools, NPC spawning). Raises experience to the
## level's threshold if needed (crediting the spendable pool the same amount)
## so the counters stay consistent. Never lowers the level.
func set_level(new_level: int) -> void:
	var target: int = clampi(new_level, 1, level_curve.get_max_level())
	var threshold: int = level_curve.get_xp_for_level(target)
	if experience < threshold:
		var gained: int = threshold - experience
		experience = threshold
		spendable_experience += gained
		lifetime_experience += gained
		experience_changed.emit(experience, spendable_experience)
	_advance_to(target)


func _update_level() -> void:
	var reached: int = level_curve.get_level_for_xp(experience)
	if reached > level:
		_advance_to(reached)


## Emits one `leveled_up` per level gained so listeners see every milestone.
func _advance_to(target: int) -> void:
	while level < target:
		var old_level: int = level
		level += 1
		leveled_up.emit(level, old_level)
		if levels_per_chakra_slot > 0 and level % levels_per_chakra_slot == 0:
			chakra_slot_earned.emit(get_chakra_slots_earned())


func to_dict() -> Dictionary:
	return {
		"level": level,
		"experience": experience,
		"spendable_experience": spendable_experience,
		"lifetime_experience": lifetime_experience,
	}


## Restores state silently (no level-up signals).
func from_dict(data: Dictionary) -> void:
	level = int(data.get("level", 1))
	experience = int(data.get("experience", 0))
	spendable_experience = int(data.get("spendable_experience", 0))
	lifetime_experience = int(data.get("lifetime_experience", experience))
	experience_changed.emit(experience, spendable_experience)
