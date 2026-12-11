class_name CameraRig
extends Camera2D

var _target: Vector2 = Vector2.ZERO
var _initialized: bool = false
var _shake: float = 0.0
var _bounds: Rect2 = Rect2(0, 0, 2304, 1728)
var _zoom_target: float = 1.15


func set_map_bounds(width_px: float, height_px: float) -> void:
	_bounds = Rect2(0.0, 0.0, width_px, height_px)


func set_zoom_target(z: float, snap_immediately: bool = false) -> void:
	_zoom_target = clampf(z, 0.85, 4.0)
	if snap_immediately:
		zoom = Vector2(_zoom_target, _zoom_target)


func add_shake(amount: float) -> void:
	_shake = minf(10.0, _shake + amount)


func update_target(pos: Vector2, delta: float) -> void:
	_target = pos
	if not _initialized:
		global_position = _target
		_initialized = true
	else:
		var t: float = 1.0 - exp(-10.0 * delta)
		global_position = global_position.lerp(_target, t)

	var zt: float = 1.0 - exp(-10.0 * delta)
	var cur_z: float = lerpf(zoom.x, _zoom_target, zt)
	zoom = Vector2(cur_z, cur_z)

	var inv_z: float = 1.0 / maxf(cur_z, 1.0)
	var margin_x: float = minf(_bounds.size.x * 0.45, 220.0 * inv_z)
	var margin_y: float = minf(_bounds.size.y * 0.45, 140.0 * inv_z)
	global_position.x = clampf(global_position.x, margin_x, maxf(margin_x, _bounds.size.x - margin_x))
	global_position.y = clampf(global_position.y, margin_y, maxf(margin_y, _bounds.size.y - margin_y))

	if _shake > 0.05:
		offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
		_shake = maxf(0.0, _shake - delta * 28.0)
	else:
		_shake = 0.0
		offset = Vector2.ZERO
