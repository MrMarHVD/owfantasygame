extends Node
## Registers all gameplay input actions at startup so they live in code
## rather than as serialized InputEvents in project.godot.

const KEY_ACTIONS := {
	"inventory": [KEY_I],
	"character_forms": [KEY_O],
	"creative_menu": [KEY_P],
	"inspect_fighter": [KEY_T],
	"spellbook": [KEY_B],
	"map": [KEY_M],
	"toggle_view": [KEY_V],
	"toggle_render_scale": [KEY_F8],
	"pick_up": [KEY_G],
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"sneak": [KEY_CTRL, KEY_C],
	"walk_toggle": [KEY_CAPSLOCK],
	"jump": [KEY_SPACE],
	"parry": [KEY_F],
	"heavy_attack": [KEY_X],
	"toggle_axe": [KEY_Q],
	"toggle_sword": [KEY_E],
	"dodge": [KEY_ALT],
	"rematch": [KEY_R],
	"toggle_mouse_capture": [KEY_ESCAPE],
}


# Follow the printed symbols across keyboard layouts.
const SYMBOL_ACTIONS := {
	"zoom_in": [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD],
	"zoom_out": [KEY_MINUS, KEY_KP_SUBTRACT],
}

const MOUSE_ACTIONS := {
	"attack": MOUSE_BUTTON_LEFT,
	"guard": MOUSE_BUTTON_RIGHT,
	"lock_target": MOUSE_BUTTON_MIDDLE,
}


func _ready() -> void:
	for action_name in MOUSE_ACTIONS:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_ACTIONS[action_name]
		InputMap.action_add_event(action_name, mouse)

	for action_name in SYMBOL_ACTIONS:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for symbol in SYMBOL_ACTIONS[action_name]:
			var event := InputEventKey.new()
			event.keycode = symbol
			InputMap.action_add_event(action_name, event)

	for action_name in KEY_ACTIONS:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		for keycode in KEY_ACTIONS[action_name]:
			var event := InputEventKey.new()
			event.physical_keycode = keycode
			InputMap.action_add_event(action_name, event)
