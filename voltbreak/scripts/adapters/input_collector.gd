class_name InputCollector
extends Control
## Drag-to-aim, release-to-fire. Position is in board-local coordinates.

signal aim_changed(dir: Vector2)
signal fire_requested(dir: Vector2)

var launch_local: Vector2 = Vector2(270, 640)
var enabled: bool = false:
	set(v):
		enabled = v
		if not v and _dragging:
			_dragging = false
			aim_changed.emit(Vector2.ZERO)

var _dragging: bool = false


func _gui_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			aim_changed.emit(_dir(event.position))
		elif _dragging:
			_dragging = false
			var d: Vector2 = _dir(event.position)
			aim_changed.emit(Vector2.ZERO)
			if d != Vector2.ZERO:
				fire_requested.emit(d)
	elif event is InputEventMouseMotion and _dragging:
		aim_changed.emit(_dir(event.position))


## Pointer below / too close to the cannon cancels the shot.
func _dir(pos: Vector2) -> Vector2:
	var v: Vector2 = pos - launch_local
	if v.y > -30.0 or v.length() < 20.0:
		return Vector2.ZERO
	return v.normalized()
