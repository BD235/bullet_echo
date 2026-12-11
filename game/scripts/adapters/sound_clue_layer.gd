class_name SoundClueLayer
extends Control

var _clues: PackedFloat32Array = PackedFloat32Array()
var _stride: int = 4
var _tri_pts: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tri_pts.resize(3)


func update_clues(clues: PackedFloat32Array, stride: int) -> void:
	if clues == _clues and _clues.is_empty():
		return
	_clues = clues
	_stride = stride
	queue_redraw()


func _draw() -> void:
	if _stride <= 0 or _clues.is_empty():
		return
	var center := size * 0.5
	var ring_rx := minf(size.x * 0.36, 260.0)
	var ring_ry := minf(size.y * 0.34, 185.0)
	var count := _clues.size() / _stride

	for i in range(count):
		var b := i * _stride
		var dir := Vector2(_clues[b + 0], _clues[b + 1]).normalized()
		var intensity01 := clampf(_clues[b + 2], 0.1, 1.0)
		var age01 := clampf(_clues[b + 3], 0.0, 1.0)
		var alpha := (1.0 - age01) * (0.45 + 0.55 * intensity01)
		if alpha <= 0.03:
			continue

		var pos := center + Vector2(dir.x * ring_rx, dir.y * ring_ry)
		var ang := dir.angle()
		var col := Color(0.95, 0.63, 0.19, alpha)

		# Directional chevron wedge
		var tip := pos + dir * (12.0 + 6.0 * intensity01)
		var perp := Vector2(-dir.y, dir.x)
		var p1 := pos - dir * 4.0 + perp * 9.0
		var p2 := pos - dir * 4.0 - perp * 9.0
		_tri_pts[0] = tip
		_tri_pts[1] = p1
		_tri_pts[2] = p2
		draw_colored_polygon(_tri_pts, col)

		# Small acoustic arc behind chevron
		draw_arc(pos - dir * 6.0, 14.0 + 8.0 * age01, ang - 0.55, ang + 0.55, 8, Color(col.r, col.g, col.b, alpha * 0.65), 2.0)
