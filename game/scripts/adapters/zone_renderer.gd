class_name ZoneRenderer
extends Node2D

const SEGMENTS: int = 64
const OUTER_PAD: float = 4500.0
const ZONE_FILL: Color = Color(0.72, 0.14, 0.08, 0.28)
const ZONE_RING: Color = Color(1.0, 0.36, 0.24, 0.85)
const NEXT_RING: Color = Color(0.95, 0.90, 0.80, 0.45)

var _enabled: bool = false
var _center: Vector2 = Vector2.ZERO
var _radius: float = 1500.0
var _next_center: Vector2 = Vector2.ZERO
var _next_radius: float = 900.0

var _verts: PackedVector2Array = PackedVector2Array()
var _colors: PackedColorArray = PackedColorArray()
var _indices: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	_verts.resize((SEGMENTS + 1) * 2)
	_colors.resize((SEGMENTS + 1) * 2)
	_indices.resize(SEGMENTS * 6)
	for i in range((SEGMENTS + 1) * 2):
		_colors[i] = ZONE_FILL
	for s in range(SEGMENTS):
		var i0 := s * 2
		var b := s * 6
		_indices[b + 0] = i0
		_indices[b + 1] = i0 + 1
		_indices[b + 2] = i0 + 3
		_indices[b + 3] = i0
		_indices[b + 4] = i0 + 3
		_indices[b + 5] = i0 + 2


func update_zone(enabled: bool, center: Vector2, radius: float, next_center: Vector2, next_radius: float) -> void:
	if _enabled == enabled and _center.distance_squared_to(center) < 0.25 and absf(_radius - radius) < 0.25 and _next_center.distance_squared_to(next_center) < 1.0 and absf(_next_radius - next_radius) < 0.5:
		return
	_enabled = enabled
	_center = center
	_radius = maxf(0.0, radius)
	_next_center = next_center
	_next_radius = maxf(0.0, next_radius)
	visible = enabled
	if enabled:
		queue_redraw()


func _draw() -> void:
	if not _enabled:
		return
	var outer_r := _radius + OUTER_PAD
	for s in range(SEGMENTS + 1):
		var a := TAU * (float(s) / float(SEGMENTS))
		var dir := Vector2.from_angle(a)
		_verts[s * 2 + 0] = _center + dir * _radius
		_verts[s * 2 + 1] = _center + dir * outer_r

	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _verts, _colors)
	if _radius > 1.0:
		draw_arc(_center, _radius, 0.0, TAU, SEGMENTS, ZONE_RING, 3.0, true)
	if _next_radius > 1.0:
		draw_arc(_next_center, _next_radius, 0.0, TAU, SEGMENTS, NEXT_RING, 1.5, true)
