class_name CheckResult
extends RefCounted
## Outcome of a rules check ("can this character open chakra X / cast spell Y?").
##
## Instead of a bare bool it carries every reason the check failed, so UI can
## explain the failure and AI can decide what to do about it. Each reason is a
## Dictionary with a `code` (StringName) plus code-specific details, e.g.
## `{code = &"level_too_low", required = 20, current = 12}`.
## Reason codes are defined as constants on the class that performs the check.

var reasons: Array[Dictionary] = []


func is_allowed() -> bool:
	return reasons.is_empty()


func add_reason(code: StringName, details: Dictionary = {}) -> void:
	var reason: Dictionary = details.duplicate()
	reason["code"] = code
	reasons.append(reason)


## Appends all reasons from another result (used to compose checks).
func merge(other: CheckResult) -> void:
	for reason in other.reasons:
		reasons.append(reason)


func has_reason(code: StringName) -> bool:
	for reason in reasons:
		if reason["code"] == code:
			return true
	return false


func get_reason_codes() -> Array[StringName]:
	var codes: Array[StringName] = []
	for reason in reasons:
		codes.append(reason["code"])
	return codes


func _to_string() -> String:
	if is_allowed():
		return "CheckResult(allowed)"
	return "CheckResult(denied: %s)" % [reasons]
