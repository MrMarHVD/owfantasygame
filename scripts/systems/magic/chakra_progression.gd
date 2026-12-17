class_name ChakraProgression
extends Node
## Which chakras a character has open, and the rules for opening more.
##
## Chakras become open in two ways:
## - *Chosen*: the player (or NPC logic) picks a chakra when the character has a
##   free slot (one per `LevelProgression.levels_per_chakra_slot` levels), meets
##   the chakra's level and prerequisite requirements, and can pay its
##   experience cost under the active `ChakraXpPolicy`.
## - *Granted*: given for free by a source (e.g. a class's starting chakras, an
##   artifact). Granted chakras use no slot and are revoked with their source.

signal chakra_opened(chakra_id: StringName, was_chosen: bool)
signal chakra_closed(chakra_id: StringName)

const REASON_UNKNOWN_CHAKRA: StringName = &"unknown_chakra"
const REASON_ALREADY_OPEN: StringName = &"already_open"
const REASON_NO_FREE_SLOT: StringName = &"no_free_slot"
const REASON_LEVEL_TOO_LOW: StringName = &"level_too_low"
const REASON_MISSING_PREREQUISITE: StringName = &"missing_prerequisite"
const REASON_NOT_ENOUGH_EXPERIENCE: StringName = &"not_enough_experience"

var database: GameDatabase
var progression: LevelProgression
var xp_policy: ChakraXpPolicy
## Extra slots beyond those earned by level (artifacts, quests). Hook only.
var bonus_slots: int = 0
## Optional `func(chakra_id: StringName) -> float` multiplying open costs
## (CharacterSheet wires this to the class's chakra favours).
var open_cost_multiplier_provider: Callable = Callable()

var _chosen_chakras: Array[StringName] = []
## source -> Array[StringName] of chakras granted by it.
var _granted_by_source: Dictionary = {}
## One entry per chosen opening: { chakra, level, experience_spent, policy }.
var opening_history: Array[Dictionary] = []


func setup(definitions: GameDatabase, level_progression: LevelProgression,
		policy: ChakraXpPolicy) -> void:
	database = definitions
	progression = level_progression
	xp_policy = policy


# --- Queries --------------------------------------------------------------------

func is_open(chakra_id: StringName) -> bool:
	if _chosen_chakras.has(chakra_id):
		return true
	for source in _granted_by_source:
		if _granted_by_source[source].has(chakra_id):
			return true
	return false


func get_open_chakras() -> Array[StringName]:
	var result: Array[StringName] = _chosen_chakras.duplicate()
	for source in _granted_by_source:
		for chakra_id in _granted_by_source[source]:
			if not result.has(chakra_id):
				result.append(chakra_id)
	return result


func get_chosen_chakras() -> Array[StringName]:
	return _chosen_chakras.duplicate()


func get_total_slots() -> int:
	return progression.get_chakra_slots_earned() + bonus_slots


func get_free_slots() -> int:
	return maxi(get_total_slots() - _chosen_chakras.size(), 0)


## Experience cost to open `chakra_id` for this character, after multipliers.
func get_open_cost(chakra_id: StringName) -> int:
	var chakra: ChakraDef = database.get_chakra(chakra_id)
	if chakra == null:
		return 0
	var multiplier: float = 1.0
	if open_cost_multiplier_provider.is_valid():
		multiplier = open_cost_multiplier_provider.call(chakra_id)
	return maxi(int(round(chakra.open_cost_xp * multiplier)), 0)


## Chakras the character could open right now.
func get_openable_chakras() -> Array[StringName]:
	var result: Array[StringName] = []
	for chakra in database.get_all_chakras():
		if check_can_open(chakra.id).is_allowed():
			result.append(chakra.id)
	return result


## Every reason `chakra_id` cannot be chosen now (empty result = allowed).
func check_can_open(chakra_id: StringName) -> CheckResult:
	var result := CheckResult.new()
	var chakra: ChakraDef = database.get_chakra(chakra_id)
	if chakra == null:
		result.add_reason(REASON_UNKNOWN_CHAKRA, {"chakra": chakra_id})
		return result
	if is_open(chakra_id):
		result.add_reason(REASON_ALREADY_OPEN, {"chakra": chakra_id})
		return result
	if get_free_slots() <= 0:
		result.add_reason(REASON_NO_FREE_SLOT, {
			"total_slots": get_total_slots(),
			"next_slot_level": _get_next_slot_level(),
		})
	if progression.level < chakra.min_level:
		result.add_reason(REASON_LEVEL_TOO_LOW, {
			"required": chakra.min_level,
			"current": progression.level,
		})
	for prerequisite_id in chakra.prerequisite_chakras:
		if not is_open(prerequisite_id):
			result.add_reason(REASON_MISSING_PREREQUISITE, {"chakra": prerequisite_id})
	var cost: int = get_open_cost(chakra_id)
	var available: int = xp_policy.get_available_experience(progression)
	if available < cost:
		result.add_reason(REASON_NOT_ENOUGH_EXPERIENCE, {
			"required": cost,
			"available": available,
			"policy": xp_policy.get_policy_name(),
		})
	return result


func _get_next_slot_level() -> int:
	var interval: int = progression.levels_per_chakra_slot
	if interval <= 0:
		return -1
	var needed_slots: int = _chosen_chakras.size() - bonus_slots + 1
	return maxi(needed_slots * interval, progression.level + 1)


# --- Mutations ------------------------------------------------------------------

## Opens a chosen chakra if allowed, paying its cost. Returns the check result.
func open_chakra(chakra_id: StringName) -> CheckResult:
	var result: CheckResult = check_can_open(chakra_id)
	if not result.is_allowed():
		return result
	var cost: int = get_open_cost(chakra_id)
	xp_policy.spend(progression, cost)
	_chosen_chakras.append(chakra_id)
	opening_history.append({
		"chakra": String(chakra_id),
		"level": progression.level,
		"experience_spent": cost,
		"policy": String(xp_policy.get_policy_name()),
	})
	chakra_opened.emit(chakra_id, true)
	return result


## Opens a chakra for free on behalf of `source`; no slot, cost or requirements.
func grant_chakra(chakra_id: StringName, source: Variant) -> void:
	var was_open: bool = is_open(chakra_id)
	var granted: Array = _granted_by_source.get(source, [])
	if not granted.has(chakra_id):
		granted.append(chakra_id)
	_granted_by_source[source] = granted
	if not was_open:
		chakra_opened.emit(chakra_id, false)


## Revokes every chakra granted by `source` (chosen chakras stay open).
func revoke_source(source: Variant) -> void:
	if not _granted_by_source.has(source):
		return
	var granted: Array = _granted_by_source[source]
	_granted_by_source.erase(source)
	for chakra_id in granted:
		if not is_open(chakra_id):
			chakra_closed.emit(chakra_id)


# --- Persistence ----------------------------------------------------------------

## Saves chosen chakras and history. Granted chakras are re-granted by their
## sources (e.g. the class) on load.
func to_dict() -> Dictionary:
	var chosen: Array[String] = []
	for chakra_id in _chosen_chakras:
		chosen.append(String(chakra_id))
	return {"chosen": chosen, "history": opening_history.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	_chosen_chakras.clear()
	for chakra_id in data.get("chosen", []):
		_chosen_chakras.append(StringName(chakra_id))
	opening_history.clear()
	for entry in data.get("history", []):
		opening_history.append(entry)
