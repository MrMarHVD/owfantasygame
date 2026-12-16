extends Node
## Registers all gameplay input actions at startup so they live in code
## rather than as serialized InputEvents in project.godot.

const KEY_ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"sneak": [KEY_CTRL, KEY_C],
	"walk_toggle": [KEY_CAPSLOCK],
	"jump": [KEY_SPACE],
	"toggle_mouse_capture": [KEY_ESCAPE],
}


func _ready() -> void:
	for action_name in KEY_ACTIONS:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in KEY_ACTIONS[action_name]:
			var event := InputEventKey.new()
			event.physical_keycode = keycode
			InputMap.action_add_event(action_name, event)
