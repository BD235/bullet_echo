extends Node


func _ready() -> void:
	register_actions()


static func register_actions() -> void:
	_ensure_key("move_up", KEY_W)
	_ensure_key("move_up", KEY_UP)
	_ensure_key("move_down", KEY_S)
	_ensure_key("move_down", KEY_DOWN)
	_ensure_key("move_left", KEY_A)
	_ensure_key("move_left", KEY_LEFT)
	_ensure_key("move_right", KEY_D)
	_ensure_key("move_right", KEY_RIGHT)

	_ensure_mouse("fire", MOUSE_BUTTON_LEFT)
	_ensure_key("fire", KEY_SPACE)
	_ensure_key("reload", KEY_R)
	_ensure_key("ability", KEY_Q)
	_ensure_key("interact", KEY_E)
	_ensure_key("swap_weapon", KEY_TAB)
	_ensure_key("sneak", KEY_SHIFT)
	_ensure_key("pause", KEY_ESCAPE)
	_ensure_key("toggle_debug", KEY_F3)


static func _ensure_key(action: StringName, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)


static func _ensure_mouse(action: StringName, btn: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)
