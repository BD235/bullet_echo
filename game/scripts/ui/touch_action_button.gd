class_name TouchActionButton
extends Control

signal pressed
signal released

@export var icon_texture: Texture2D
@export var label_text: String = ""

var is_down: bool = false
var cooldown_ratio: float = 0.0  # 0 = ready, >0 = cooling
var _touch_id: int = -1
var _ring_tex: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring_tex = load("res://assets/ui/icons/button_round.svg") as Texture2D


func set_cooldown_ratio(r: float) -> void:
	var clamped := clampf(r, 0.0, 1.0)
	if absf(clamped - cooldown_ratio) > 0.01:
		cooldown_ratio = clamped
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var local := st.position - global_position
		var center := size * 0.5
		var rad := minf(size.x, size.y) * 0.52
		if st.pressed:
			if _touch_id == -1 and local.distance_to(center) <= rad:
				_touch_id = st.index
				is_down = true
				pressed.emit()
				queue_redraw()
				get_viewport().set_input_as_handled()
		elif st.index == _touch_id:
			_touch_id = -1
			is_down = false
			released.emit()
			queue_redraw()
			get_viewport().set_input_as_handled()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var tint := Color(1.0, 0.82, 0.45, 1.0) if is_down else Color.WHITE
	if _ring_tex != null:
		draw_texture_rect(_ring_tex, rect, false, tint)
	if icon_texture != null:
		var pad := size * 0.24
		draw_texture_rect(icon_texture, Rect2(pad, size - pad * 2.0), false, tint)
	if cooldown_ratio > 0.01:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * cooldown_ratio, 24, Color(0.94, 0.63, 0.19, 0.85), 4.0)
