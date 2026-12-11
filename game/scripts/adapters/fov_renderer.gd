class_name FovRenderer
extends Node2D

const FAR_DIST: float = 4000.0
const FEATHER_PX: float = 16.0
const FEATHER_INNER_COLOR: Color = Color(0.03, 0.04, 0.05, 0.0)

var _dark_alpha: float = 0.80
var _polygon: PackedVector2Array = PackedVector2Array()
var _verts: PackedVector2Array = PackedVector2Array()
var _colors: PackedColorArray = PackedColorArray()
var _indices: PackedInt32Array = PackedInt32Array()


func set_darkness_alpha(a: float) -> void:
	var clamped: float = clampf(a, 0.0, 0.95)
	if absf(clamped - _dark_alpha) > 0.005:
		_dark_alpha = clamped
		queue_redraw()


func update_polygon(poly: PackedVector2Array) -> void:
	if poly == _polygon:
		return
	_polygon = poly
	queue_redraw()


func _draw() -> void:
	if _dark_alpha <= 0.005:
		return
	var dark_col: Color = Color(0.03, 0.04, 0.05, _dark_alpha)
	var n := _polygon.size()
	if n < 3:
		return

	var origin := _polygon[0]
	var boundary_count := n - 1

	# Compute how many rear wedge segments we need (from last boundary ray around back to first)
	var first_dir := (_polygon[1] - origin).normalized()
	var last_dir := (_polygon[n - 1] - origin).normalized()
	var start_ang := atan2(last_dir.y, last_dir.x)
	var end_ang := atan2(first_dir.y, first_dir.x)
	var sweep := wrapf(end_ang - start_ang, 0.0, TAU)
	var rear_segs := maxi(1, int(ceil(sweep / (PI / 6.0))))

	# Total quads:
	# - (boundary_count - 1) feather quads + (boundary_count - 1) outer darkness quads
	# - rear_segs triangles from origin to far rear arc
	var quad_count := (boundary_count - 1) * 2
	var vert_count := quad_count * 4 + (rear_segs + 2)
	var idx_count := quad_count * 6 + rear_segs * 3

	_verts.resize(vert_count)
	_colors.resize(vert_count)
	_indices.resize(idx_count)

	var v_cur := 0
	var i_cur := 0

	for b in range(1, n - 1):
		var p0 := _polygon[b]
		var p1 := _polygon[b + 1]
		var d0 := (p0 - origin)
		var l0 := d0.length()
		var dir0 := d0 / l0 if l0 > 0.001 else Vector2.RIGHT
		var d1 := (p1 - origin)
		var l1 := d1.length()
		var dir1 := d1 / l1 if l1 > 0.001 else Vector2.RIGHT

		var f0 := p0 + dir0 * FEATHER_PX
		var f1 := p1 + dir1 * FEATHER_PX
		var far0 := origin + dir0 * FAR_DIST
		var far1 := origin + dir1 * FAR_DIST

		# Soft feather band along FoV boundary (0 -> DARK_COLOR)
		_verts[v_cur + 0] = p0
		_verts[v_cur + 1] = p1
		_verts[v_cur + 2] = f1
		_verts[v_cur + 3] = f0
		_colors[v_cur + 0] = FEATHER_INNER_COLOR
		_colors[v_cur + 1] = FEATHER_INNER_COLOR
		_colors[v_cur + 2] = dark_col
		_colors[v_cur + 3] = dark_col
		_indices[i_cur + 0] = v_cur + 0
		_indices[i_cur + 1] = v_cur + 1
		_indices[i_cur + 2] = v_cur + 2
		_indices[i_cur + 3] = v_cur + 0
		_indices[i_cur + 4] = v_cur + 2
		_indices[i_cur + 5] = v_cur + 3
		v_cur += 4
		i_cur += 6

		# Solid outer darkness beyond feather band
		_verts[v_cur + 0] = f0
		_verts[v_cur + 1] = f1
		_verts[v_cur + 2] = far1
		_verts[v_cur + 3] = far0
		_colors[v_cur + 0] = dark_col
		_colors[v_cur + 1] = dark_col
		_colors[v_cur + 2] = dark_col
		_colors[v_cur + 3] = dark_col
		_indices[i_cur + 0] = v_cur + 0
		_indices[i_cur + 1] = v_cur + 1
		_indices[i_cur + 2] = v_cur + 2
		_indices[i_cur + 3] = v_cur + 0
		_indices[i_cur + 4] = v_cur + 2
		_indices[i_cur + 5] = v_cur + 3
		v_cur += 4
		i_cur += 6

	# Rear blind-spot fan behind player
	var fan_center_idx := v_cur
	_verts[v_cur] = origin
	_colors[v_cur] = dark_col
	v_cur += 1

	for s in range(rear_segs + 1):
		var a := start_ang + sweep * (float(s) / float(rear_segs))
		_verts[v_cur + s] = origin + Vector2.from_angle(a) * FAR_DIST
		_colors[v_cur + s] = dark_col

	for s in range(rear_segs):
		_indices[i_cur + 0] = fan_center_idx
		_indices[i_cur + 1] = v_cur + s
		_indices[i_cur + 2] = v_cur + s + 1
		i_cur += 3

	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _indices, _verts, _colors)
