class_name InputCollector
extends RefCounted

var move_vec: Vector2 = Vector2.ZERO
var aim_vec: Vector2 = Vector2.RIGHT
var aim_active: bool = false
var buttons: int = 0


func collect(
	viewport: Viewport,
	player_world_pos: Vector2,
	camera: Camera2D,
	left_joy: Control,
	right_joy: Control,
	btn_fire: Control,
	btn_reload: Control,
	btn_ability: Control,
	btn_interact: Control,
	btn_swap: Control,
	proto: SimProtocol,
	settings: Dictionary
) -> void:
	var dz := clampf(float(settings.get("dead_zone", 0.15)), 0.05, 0.4)
	var touch_mode := DisplayServer.is_touchscreen_available()

	# 1. Movement (left joystick or WASD)
	var mv := Vector2.ZERO
	if left_joy != null and "output" in left_joy:
		mv = left_joy.output as Vector2
	if mv.length_squared() < 0.001:
		var kb := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		if kb.length_squared() > 0.001:
			if Input.is_action_pressed("sneak"):
				kb *= 0.42
			mv = kb
	move_vec = _apply_deadzone(mv, dz)

	# 2. Aim (right joystick or mouse pointer relative to player screen position)
	aim_active = false
	var av := Vector2.ZERO
	if right_joy != null and "output" in right_joy and (right_joy.output as Vector2).length() > dz:
		av = right_joy.output as Vector2
		aim_active = true
	elif not touch_mode and viewport != null and camera != null:
		var mouse_world := camera.get_global_mouse_position()
		var diff := mouse_world - player_world_pos
		if diff.length_squared() > 16.0:
			av = diff.normalized()
			aim_active = true
	aim_vec = av if aim_active else Vector2.RIGHT

	# 3. Buttons bitmask
	var b: int = 0
	if Input.is_action_pressed("fire") or _btn_down(btn_fire):
		b |= proto.btn_fire
	if Input.is_action_pressed("reload") or _btn_down(btn_reload):
		b |= proto.btn_reload
	if Input.is_action_pressed("ability") or _btn_down(btn_ability):
		b |= proto.btn_ability
	if Input.is_action_pressed("interact") or _btn_down(btn_interact):
		b |= proto.btn_interact
	if Input.is_action_pressed("swap_weapon") or _btn_down(btn_swap):
		b |= proto.btn_swap
	buttons = b


static func _apply_deadzone(v: Vector2, dz: float) -> Vector2:
	var mag := v.length()
	if mag <= dz:
		return Vector2.ZERO
	var scaled := minf((mag - dz) / maxf(0.01, 1.0 - dz), 1.0)
	return (v / mag) * scaled


static func _btn_down(btn: Control) -> bool:
	if btn != null and "is_down" in btn:
		return bool(btn.is_down)
	return false
