class_name AshlineVirtualJoystick
extends Control

var output: Vector2 = Vector2.ZERO
var _touch_id: int = -1
var _base_center: Vector2 = Vector2.ZERO
var _knob_pos: Vector2 = Vector2.ZERO
var _active: bool = false
var _radius: float = 64.0
var _scale_mult: float = 1.0

var _base_tex: Texture2D
var _knob_tex: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base_tex = load("res://assets/ui/icons/joystick_base.svg") as Texture2D
	_knob_tex = load("res://assets/ui/icons/joystick_knob.svg") as Texture2D
	_base_center = size * 0.5
	_knob_pos = _base_center


func apply_control_settings(scale_mult: float, opacity: float) -> void:
	_scale_mult = clampf(scale_mult, 0.8, 1.2)
	_radius = 64.0 * _scale_mult
	modulate.a = clampf(opacity, 0.3, 1.0)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var local := st.position - global_position
		if st.pressed:
			if _touch_id == -1 and Rect2(Vector2.ZERO, size).has_point(local):
				_touch_id = st.index
				_active = true
				_base_center = local
				_knob_pos = local
				output = Vector2.ZERO
				queue_redraw()
				get_viewport().set_input_as_handled()
		elif st.index == _touch_id:
			_reset()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _touch_id and _active:
			var local := sd.position - global_position
			var delta := local - _base_center
			var dist := delta.length()
			if dist > _radius and dist > 0.001:
				delta = delta / dist * _radius
			_knob_pos = _base_center + delta
			output = delta / maxf(1.0, _radius)
			queue_redraw()
			get_viewport().set_input_as_handled()


func _reset() -> void:
	_touch_id = -1
	_active = false
	output = Vector2.ZERO
	_base_center = size * 0.5
	_knob_pos = _base_center
	queue_redraw()


func _draw() -> void:
	var c := _base_center if _active else (size * 0.5)
	var k := _knob_pos if _active else (size * 0.5)
	var br := 74.0 * _scale_mult
	var kr := 32.0 * _scale_mult
	if _base_tex != null:
		draw_texture_rect(_base_tex, Rect2(c - Vector2(br, br), Vector2(br * 2.0, br * 2.0)), false)
	if _knob_tex != null:
		draw_texture_rect(_knob_tex, Rect2(k - Vector2(kr, kr), Vector2(kr * 2.0, kr * 2.0)), false)
