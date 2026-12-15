extends Node
## Giriş eylemlerini kodla tanımlar (klavye). Dokunmatik kontroller
## aynı eylemleri Input.action_press ile tetikler.

const ACTIONS := {
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"brake": [KEY_S, KEY_DOWN],
	"accelerate": [KEY_W, KEY_UP, KEY_SHIFT],
	"pause": [KEY_ESCAPE, KEY_P],
	"attack": [KEY_F, KEY_E],
	"flip_forward": [KEY_I],
	"flip_back": [KEY_K],
}


func _ready() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.1)
		for key: int in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
