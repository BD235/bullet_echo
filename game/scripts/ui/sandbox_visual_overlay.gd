class_name SandboxVisualOverlay
extends Node2D

const AI_STATE_NAMES: Array[String] = [
	"IDLE",
	"PATROL",
	"EXPLORE",
	"INVESTIGATE",
	"SEARCH",
	"CHASE",
	"ENGAGE",
	"COVER",
	"RETREAT",
	"LOOT",
	"DEAD",
]

var show_grid: bool = false
var show_player_fov: bool = true
var show_bot_fov: bool = true
var show_aim_and_spread: bool = true
var show_sound_waves: bool = true
var show_colliders_and_ik: bool = false

var map_cols: int = 36
var map_rows: int = 26
var cell_size: float = 32.0

var player_pos: Vector2 = Vector2.ZERO
var player_facing: float = 0.0
var player_move_angle: float = 0.0
var player_move_ratio: float = 0.0
var player_metrics: Dictionary = {}
var player_fov_poly: PackedVector2Array = PackedVector2Array()
var bot_fov_polys: Array[PackedVector2Array] = []
var bot_labels: Array[Dictionary] = []
var actor_colliders: Array[Dictionary] = []
var active_sounds: PackedFloat32Array = PackedFloat32Array()
var ik_joints: PackedVector2Array = PackedVector2Array()

var _font: Font = null


func _ready() -> void:
	if ResourceLoader.exists("res://assets/fonts/ChakraPetch-SemiBold.ttf"):
		_font = load("res://assets/fonts/ChakraPetch-SemiBold.ttf") as Font
	else:
		_font = ThemeDB.fallback_font


func update_overlay(
	bridge: SimulationBridge,
	proto: SimProtocol,
	actors_snap: PackedFloat32Array,
	p_pos: Vector2,
	p_facing: float,
	p_move_angle: float,
	p_move_ratio: float,
	rig: CharacterRig2D
) -> void:
	player_pos = p_pos
	player_facing = p_facing
	player_move_angle = p_move_angle
	player_move_ratio = p_move_ratio
	player_metrics = bridge.get_debug_player_metrics() if bridge.sim != null else {}

	if show_player_fov and bridge.sim != null:
		player_fov_poly = bridge.get_player_fov_polygon()
	else:
		player_fov_poly = PackedVector2Array()

	bot_fov_polys.clear()
	bot_labels.clear()
	actor_colliders.clear()

	var count: int = actors_snap.size() / proto.actor_stride
	for i in range(count):
		var b: int = i * proto.actor_stride
		var flags: int = int(actors_snap[b + proto.af_flags])
		if (flags & proto.flag_alive) == 0:
			continue
		var is_p: bool = (flags & proto.flag_is_player) != 0
		var ax: float = actors_snap[b + proto.af_x]
		var ay: float = actors_snap[b + proto.af_y]
		var pos: Vector2 = Vector2(ax, ay)
		var facing: float = actors_snap[b + proto.af_facing]
		var ai_st: int = int(actors_snap[b + proto.af_ai_state])
		var eid: int = int(actors_snap[b + proto.af_id])
		var vis_to_p: bool = (flags & proto.flag_visible_to_player) != 0

		if show_colliders_and_ik:
			actor_colliders.append({"pos": pos, "is_player": is_p, "facing": facing})

		if not is_p and show_bot_fov and bridge.sim != null:
			var bpoly: PackedVector2Array = bridge.get_debug_actor_fov_polygon(i)
			if bpoly.size() >= 3:
				bot_fov_polys.append(bpoly)
			var st_name: String = AI_STATE_NAMES[ai_st] if (ai_st >= 0 and ai_st < AI_STATE_NAMES.size()) else "AI"
			bot_labels.append({
				"pos": pos,
				"id": eid,
				"state": st_name,
				"vis": vis_to_p,
				"hp": int(round(actors_snap[b + proto.af_hp])),
			})

	if show_sound_waves and bridge.sim != null:
		active_sounds = bridge.get_debug_active_sounds()
	else:
		active_sounds = PackedFloat32Array()

	if show_colliders_and_ik and rig != null:
		ik_joints = rig.get_ik_debug_joints()
	else:
		ik_joints = PackedVector2Array()

	queue_redraw()


func _draw() -> void:
	if show_grid:
		_draw_tile_grid()
	if show_bot_fov:
		_draw_bot_fovs()
	if show_player_fov:
		_draw_player_fov()
	if show_sound_waves:
		_draw_sound_waves()
	if show_aim_and_spread:
		_draw_aim_and_spread()
	if show_colliders_and_ik:
		_draw_colliders_and_ik()


func _draw_tile_grid() -> void:
	var w_px: float = float(map_cols) * cell_size
	var h_px: float = float(map_rows) * cell_size
	var col_grid: Color = Color(0.55, 0.72, 0.80, 0.20)
	var col_major: Color = Color(0.94, 0.63, 0.19, 0.30)
	for x in range(map_cols + 1):
		var px: float = float(x) * cell_size
		draw_line(Vector2(px, 0.0), Vector2(px, h_px), col_major if (x % 4 == 0) else col_grid, 1.0)
	for y in range(map_rows + 1):
		var py: float = float(y) * cell_size
		draw_line(Vector2(0.0, py), Vector2(w_px, py), col_major if (y % 4 == 0) else col_grid, 1.0)


func _draw_fov_fan(poly: PackedVector2Array, fill_col: Color, line_col: Color, line_w: float) -> void:
	var n: int = poly.size()
	if n < 3:
		return
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(n)
	colors.fill(fill_col)
	var indices: PackedInt32Array = PackedInt32Array()
	indices.resize((n - 2) * 3)
	for i in range(1, n - 1):
		var b: int = (i - 1) * 3
		indices[b + 0] = 0
		indices[b + 1] = i
		indices[b + 2] = i + 1
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, poly, colors)
	var border: PackedVector2Array = PackedVector2Array()
	border.append_array(poly)
	border.append(poly[0])
	draw_polyline(border, line_col, line_w)


func _draw_player_fov() -> void:
	if player_fov_poly.size() < 3:
		return
	_draw_fov_fan(player_fov_poly, Color(0.21, 0.88, 1.0, 0.10), Color(0.25, 0.90, 1.0, 0.55), 1.6)

	var v_range: float = float(player_metrics.get("vision_range", 600.0))
	var fov_deg: float = float(player_metrics.get("fov_deg", 110.0))
	var half_rad: float = deg_to_rad(fov_deg * 0.5)
	draw_arc(player_pos, v_range, player_facing - half_rad, player_facing + half_rad, 32, Color(0.21, 0.88, 1.0, 0.24), 1.2)


func _draw_bot_fovs() -> void:
	for bpoly in bot_fov_polys:
		_draw_fov_fan(bpoly, Color(1.0, 0.38, 0.25, 0.10), Color(1.0, 0.42, 0.28, 0.48), 1.3)

	if _font != null:
		for lbl in bot_labels:
			var pos: Vector2 = lbl["pos"] as Vector2
			var st: String = str(lbl["state"])
			var hp: int = int(lbl["hp"])
			var eid: int = int(lbl["id"])
			var vis_flag: String = "VIS" if bool(lbl["vis"]) else "HID"
			var txt: String = "#%d %s (%s) %dHP" % [eid, st, vis_flag, hp]
			var tpos: Vector2 = pos + Vector2(-42.0, -30.0)
			draw_string(_font, tpos + Vector2(1.0, 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.0, 0.0, 0.0, 0.85))
			draw_string(_font, tpos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.55, 0.38, 0.95))


func _draw_aim_and_spread() -> void:
	var eff_range: float = float(player_metrics.get("effective_range", 420.0))
	var spread_deg: float = float(player_metrics.get("spread_deg", 3.0))
	var spread_rad: float = deg_to_rad(spread_deg)

	var aim_end: Vector2 = player_pos + Vector2.RIGHT.rotated(player_facing) * eff_range
	draw_line(player_pos, aim_end, Color(0.95, 0.65, 0.20, 0.72), 1.6)
	draw_circle(aim_end, 3.5, Color(0.95, 0.65, 0.20, 0.85))

	var s_up: Vector2 = player_pos + Vector2.RIGHT.rotated(player_facing - spread_rad) * eff_range
	var s_dn: Vector2 = player_pos + Vector2.RIGHT.rotated(player_facing + spread_rad) * eff_range
	draw_line(player_pos, s_up, Color(0.95, 0.82, 0.35, 0.45), 1.1)
	draw_line(player_pos, s_dn, Color(0.95, 0.82, 0.35, 0.45), 1.1)
	draw_arc(player_pos, eff_range, player_facing - spread_rad, player_facing + spread_rad, 20, Color(0.95, 0.65, 0.20, 0.40), 1.2)


func _draw_sound_waves() -> void:
	var n: int = active_sounds.size() / 5
	for i in range(n):
		var b: int = i * 5
		var pos: Vector2 = Vector2(active_sounds[b + 0], active_sounds[b + 1])
		var max_r: float = active_sounds[b + 2]
		var age01: float = active_sounds[b + 3]
		var stype: int = int(active_sounds[b + 4])

		var cur_r: float = maxf(8.0, max_r * (0.25 + 0.75 * age01))
		var alpha: float = (1.0 - age01) * 0.55
		var col: Color = Color(0.35, 0.88, 1.0, alpha)  # Footstep
		if stype == 1:
			col = Color(1.0, 0.35, 0.24, alpha)  # Gunfire
		elif stype >= 2:
			col = Color(0.95, 0.68, 0.20, alpha)  # Reload/Ability/Door
		draw_arc(pos, cur_r, 0.0, TAU, 36, col, 1.8)
		draw_arc(pos, max_r, 0.0, TAU, 36, Color(col.r, col.g, col.b, alpha * 0.25), 1.0)


func _draw_colliders_and_ik() -> void:
	var actor_r: float = float(player_metrics.get("actor_radius", 13.0))
	var pickup_r: float = float(player_metrics.get("pickup_radius", 22.0))
	var interact_r: float = float(player_metrics.get("interact_radius", 48.0))

	for ac in actor_colliders:
		var pos: Vector2 = ac["pos"] as Vector2
		var is_p: bool = bool(ac["is_player"])
		var col: Color = Color(0.25, 0.95, 0.55, 0.75) if is_p else Color(1.0, 0.45, 0.35, 0.75)
		draw_arc(pos, actor_r, 0.0, TAU, 24, col, 1.5)

	# Player pickup & interact radii + movement vector
	draw_arc(player_pos, pickup_r, 0.0, TAU, 24, Color(0.4, 0.9, 1.0, 0.45), 1.1)
	draw_arc(player_pos, interact_r, 0.0, TAU, 32, Color(0.95, 0.8, 0.3, 0.35), 1.1)
	if player_move_ratio > 0.04:
		var mv_end: Vector2 = player_pos + Vector2.RIGHT.rotated(player_move_angle) * (36.0 * player_move_ratio)
		draw_line(player_pos, mv_end, Color(0.25, 1.0, 0.45, 0.9), 2.2)

	# Live 2-bone IK Arm Skeleton (Shoulder -> Elbow -> Hand)
	if ik_joints.size() == 6:
		var ik_l: Color = Color(0.25, 0.95, 1.0, 0.95)
		var ik_r: Color = Color(1.0, 0.72, 0.25, 0.95)
		var j0: Vector2 = to_local(ik_joints[0])
		var j1: Vector2 = to_local(ik_joints[1])
		var j2: Vector2 = to_local(ik_joints[2])
		var j3: Vector2 = to_local(ik_joints[3])
		var j4: Vector2 = to_local(ik_joints[4])
		var j5: Vector2 = to_local(ik_joints[5])
		draw_line(j0, j1, ik_l, 2.0)
		draw_line(j1, j2, ik_l, 2.0)
		draw_line(j3, j4, ik_r, 2.0)
		draw_line(j4, j5, ik_r, 2.0)
		for pt in [j0, j1, j2]:
			draw_circle(pt, 2.5, ik_l)
		for pt in [j3, j4, j5]:
			draw_circle(pt, 2.5, ik_r)
