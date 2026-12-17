class_name TagContainer
extends RefCounted
## Reference-counted set of gameplay tags (e.g. `&"state.silenced"`).
## Several sources can grant the same tag; it disappears when the last one is removed.

signal tag_added(tag: StringName)
signal tag_removed(tag: StringName)

var _counts: Dictionary[StringName, int] = {}


func add_tag(tag: StringName) -> void:
	var count: int = _counts.get(tag, 0)
	_counts[tag] = count + 1
	if count == 0:
		tag_added.emit(tag)


func remove_tag(tag: StringName) -> void:
	var count: int = _counts.get(tag, 0)
	if count <= 0:
		return
	if count == 1:
		_counts.erase(tag)
		tag_removed.emit(tag)
	else:
		_counts[tag] = count - 1


func has_tag(tag: StringName) -> bool:
	return _counts.has(tag)


func has_any(tags: Array[StringName]) -> bool:
	for tag in tags:
		if _counts.has(tag):
			return true
	return false


func get_tags() -> Array[StringName]:
	var tags: Array[StringName] = []
	tags.assign(_counts.keys())
	return tags
