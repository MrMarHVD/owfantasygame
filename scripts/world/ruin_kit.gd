class_name RuinKit
extends RefCounted
## Modular Sunwell sections. All stand upright at their footprint centre,
## with carved faces pointing along local +Z. Foundations extend below grade.
## Cache the four packed scenes after the first site requests them.

const DIRECTORY := "res://assets/models/realism/kit/"
const KINDS: Array[String] = ["gate", "wall", "pillar", "relic"]
static var _scenes: Dictionary[String, PackedScene] = {}
static var _pending: Dictionary[String, String] = {}


static func prefetch() -> void:
	for kind in KINDS:
		if not _scenes.has(kind) and not _pending.has(kind):
			var path := DIRECTORY + kind + ".scn"
			if ResourceLoader.load_threaded_request(path, "PackedScene") == OK:
				_pending[kind] = path
			else:
				push_error("Failed to queue " + path)


static func is_ready() -> bool:
	for kind: String in _pending.keys():
		var path := _pending[kind]
		match ResourceLoader.load_threaded_get_status(path):
			ResourceLoader.THREAD_LOAD_LOADED:
				_scenes[kind] = ResourceLoader.load_threaded_get(path)
				_pending.erase(kind)
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_pending.erase(kind)
				push_error("Failed to load " + path)
	return _scenes.size() == KINDS.size()


## Streamers poll is_ready() first. Standalone tools can request one piece
## synchronously without loading the rest of the kit.
static func piece(kind: String) -> Node3D:
	assert(kind in KINDS)
	if not _scenes.has(kind):
		if _pending.has(kind):
			_scenes[kind] = ResourceLoader.load_threaded_get(_pending[kind])
			_pending.erase(kind)
		else:
			_scenes[kind] = load(DIRECTORY + kind + ".scn")
	return _scenes[kind].instantiate() as Node3D
