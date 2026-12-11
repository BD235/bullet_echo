class_name BoardView
extends Node2D
## Renders a BoardSim (read-only) plus purely visual effects.

var sim: BoardSim = null
var aim_dir: Vector2 = Vector2.ZERO

var _trails: Dictionary = {}
var _sparks: Array = []
var _texts: Array = []
var _bolts: Array = []
var _rings: Array = []
var _time: float = 0.0
var _font: Font = ThemeDB.fallback_font


func bind(s: BoardSim) -> void:
	sim = s


func set_aim(d: Vector2) -> void:
	aim_dir = d


func handle_events(evts: Array) -> void:
	for e: Dictionary in evts:
		match str(e["t"]):
			"hit":
				_burst(e["pos"], Color(1, 0.9, 0.5), 4, 140.0)
				if bool(e["crit"]):
					_text(e["pos"] + Vector2(0, -16), "CRIT!", Color("#ff8a2a"), 20)
			"peg":
				_burst(e["pos"], e["color"], 8, 160.0)
				_text(e["pos"] + Vector2(0, -12), "+%d" % int(e["value"]), Color("#ffd23a"), 15)
			"break":
				var c: Color = sim.color_of(str(e["color"]))
				_burst(e["pos"], c, 30 if bool(e["boss"]) else 16, 260.0)
				_rings.append({"pos": e["pos"], "r": 20.0, "max": 70.0, "life": 0.35, "col": c})
			"shock":
				_add_bolt(e["from"], e["to"])
				if randf() < 0.35:
					_text(e["to"] + Vector2(0, -22), "SHOCK!", Color("#59d8ff"), 16)
			"explode":
				var r: float = float(e["radius"])
				var col: Color = Color("#ff8a2a") if bool(e["fire"]) else Color("#ff4a4a")
				_rings.append({"pos": e["pos"], "r": 10.0, "max": r, "life": 0.45, "col": col})
				_burst(e["pos"], col, 36, 340.0)
			"split":
				_burst(e["pos"], Color("#b05cff"), 8, 150.0)
			"coin":
				_text(e["pos"] + Vector2(0, -10), "+%d coin" % int(e["n"]), Color("#ffd23a"), 14)


func _burst(p: Vector2, col: Color, n: int, speed: float) -> void:
	if _sparks.size() > 400:
		return
	for i in range(n):
		var a: float = randf() * TAU
		var s: float = randf_range(0.3, 1.0) * speed
		_sparks.append({"pos": p, "vel": Vector2(cos(a), sin(a)) * s, "life": randf_range(0.25, 0.6), "max": 0.6, "col": col, "size": randf_range(1.5, 3.5)})


func _text(p: Vector2, s: String, col: Color, size: int) -> void:
	_texts.append({"pos": p, "text": s, "life": 0.8, "col": col, "size": size})


func _add_bolt(a: Vector2, b: Vector2) -> void:
	var pts: PackedVector2Array = PackedVector2Array([a])
	var seg: int = 7
	var dir: Vector2 = b - a
	var perp: Vector2 = dir.orthogonal().normalized()
	for i in range(1, seg):
		pts.append(a + dir * (float(i) / seg) + perp * randf_range(-10.0, 10.0))
	pts.append(b)
	_bolts.append({"pts": pts, "life": 0.18})


func _process(delta: float) -> void:
	_time += delta
	for s: Dictionary in _sparks:
		s["pos"] += s["vel"] * delta
		s["vel"] *= 0.94
		s["life"] -= delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return float(s["life"]) > 0.0)
	for t: Dictionary in _texts:
		t["pos"] += Vector2(0, -34) * delta
		t["life"] -= delta
	_texts = _texts.filter(func(t: Dictionary) -> bool: return float(t["life"]) > 0.0)
	for b: Dictionary in _bolts:
		b["life"] -= delta
	_bolts = _bolts.filter(func(b: Dictionary) -> bool: return float(b["life"]) > 0.0)
	for r: Dictionary in _rings:
		r["life"] -= delta
	_rings = _rings.filter(func(r: Dictionary) -> bool: return float(r["life"]) > 0.0)
	if sim != null:
		var seen: Dictionary = {}
		for b in sim.balls:
			seen[b.id] = true
			var tr: PackedVector2Array = _trails.get(b.id, PackedVector2Array())
			tr.append(b.pos)
			if tr.size() > 9:
				tr.remove_at(0)
			_trails[b.id] = tr
		for k in _trails.keys():
			if not seen.has(k):
				_trails.erase(k)
	queue_redraw()


# ------------------------------------------------------------------ drawing
func _draw() -> void:
	if sim == null:
		return
	var w: float = sim.width
	var h: float = sim.height
	draw_rect(Rect2(0, 0, w, h), Color("#0a1424"))
	for i in range(1, sim.cols):
		draw_line(Vector2(i * sim.cell, 0), Vector2(i * sim.cell, h), Color(0.2, 0.5, 0.8, 0.05), 1.0)
	for j in range(1, sim.rows + 1):
		draw_line(Vector2(0, j * sim.cell), Vector2(w, j * sim.cell), Color(0.2, 0.5, 0.8, 0.05), 1.0)
	_draw_danger_line()
	for blk in sim.blocks:
		if blk.hp > 0:
			_draw_block(blk)
	for pg in sim.pegs:
		if not pg.dead:
			_glow(pg.pos, pg.radius, pg.color)
			draw_circle(pg.pos, pg.radius * 0.45, Color(1, 1, 1, 0.7))
	for r: Dictionary in _rings:
		var k: float = 1.0 - float(r["life"]) / 0.45
		var col: Color = r["col"]
		draw_arc(r["pos"], lerpf(float(r["r"]), float(r["max"]), clampf(k, 0, 1)), 0, TAU, 40, Color(col, clampf(1.0 - k, 0, 1)), 4.0)
	_draw_aim()
	_draw_cannon()
	for b in sim.balls:
		_draw_ball(b)
	for bolt: Dictionary in _bolts:
		var pts: PackedVector2Array = bolt["pts"]
		draw_polyline(pts, Color(0.35, 0.85, 1.0, 0.35), 7.0)
		draw_polyline(pts, Color(0.85, 1.0, 1.0, 0.95), 2.0)
	for s: Dictionary in _sparks:
		var c: Color = s["col"]
		draw_circle(s["pos"], float(s["size"]), Color(c, clampf(float(s["life"]) / 0.4, 0, 1)))
	for t: Dictionary in _texts:
		var c2: Color = t["col"]
		_center_text(t["pos"], str(t["text"]), int(t["size"]), Color(c2, clampf(float(t["life"]) / 0.4, 0, 1)))


func _draw_danger_line() -> void:
	var y: float = sim.danger_y
	var x: float = 0.0
	while x < sim.width:
		draw_line(Vector2(x, y), Vector2(x + 12, y), Color(1, 0.25, 0.3, 0.55), 2.0)
		x += 22.0


func _glow(p: Vector2, r: float, col: Color) -> void:
	draw_circle(p, r + 7.0, Color(col, 0.10))
	draw_circle(p, r + 3.5, Color(col, 0.18))
	draw_circle(p, r, Color(col, 0.9))


func _center_text(p: Vector2, s: String, size: int, col: Color) -> void:
	var wd: float = 200.0
	draw_string(_font, Vector2(p.x - wd * 0.5, p.y + size * 0.35), s, HORIZONTAL_ALIGNMENT_CENTER, wd, size, col)


func _draw_block(blk: BoardSim.Block) -> void:
	var col: Color = sim.color_of(blk.color_id)
	var flash: float = blk.flash
	var fill: Color = Color(col, 0.22 + 0.5 * flash)
	var edge: Color = col.lerp(Color.WHITE, flash * 0.7)
	if blk.is_circle:
		draw_circle(blk.pos, blk.radius + 5.0, Color(col, 0.10))
		draw_circle(blk.pos, blk.radius, fill)
		draw_arc(blk.pos, blk.radius, 0, TAU, 48, edge, 4.0 if blk.boss else 3.0)
		if blk.boss:
			draw_arc(blk.pos, blk.radius - 10.0, 0, TAU, 48, Color(edge, 0.5), 2.0)
	else:
		var pts: PackedVector2Array = blk.wpts
		draw_colored_polygon(pts, fill)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(col, 0.25), 8.0)
		draw_polyline(closed, edge, 3.0)
	var size: int = 30 if blk.boss else 20
	var off: Vector2 = Vector2.ZERO
	if blk.shape == "tri_down":
		off = Vector2(0, -8)
	elif blk.shape == "tri_up":
		off = Vector2(0, 8)
	elif blk.shape == "tri_bl":
		off = Vector2(-8, 8)
	elif blk.shape == "tri_br":
		off = Vector2(8, 8)
	_center_text(blk.pos + off, str(blk.hp), size, Color(1, 1, 1, 0.95))
	if blk.boss:
		_center_text(blk.pos + Vector2(0, -blk.radius * 0.5), "BOSS", 16, Color(1, 0.7, 0.7, 0.9))


func _draw_ball(b: BoardSim.Ball) -> void:
	var col: Color = Color("#ffc23a")
	if b.fire:
		col = Color("#ff6a1a")
	elif b.child:
		col = Color("#59d8ff")
	var tr: PackedVector2Array = _trails.get(b.id, PackedVector2Array())
	var n: int = tr.size()
	for i in range(1, n):
		var a: float = float(i) / n
		draw_line(tr[i - 1], tr[i], Color(col, a * 0.5), sim.ball_radius * 1.6 * a)
	_glow(b.pos, sim.ball_radius * (1.5 if b.fire else 1.0), col)
	draw_circle(b.pos, sim.ball_radius * 0.5, Color.WHITE)


func _draw_aim() -> void:
	if aim_dir == Vector2.ZERO or sim.phase != BoardSim.PHASE_AIMING:
		return
	var path: PackedVector2Array = sim.predict_path(aim_dir)
	var carry: float = 0.0
	var gap: float = 16.0
	for i in range(1, path.size()):
		var a: Vector2 = path[i - 1]
		var b: Vector2 = path[i]
		var seg: float = a.distance_to(b)
		if seg < 0.01:
			continue
		var dir: Vector2 = (b - a) / seg
		var d: float = gap - carry
		while d <= seg:
			var p: Vector2 = a + dir * d
			var fade: float = 1.0 - float(i - 1) / maxf(1.0, path.size())
			draw_circle(p, 3.0, Color(1, 0.92, 0.6, 0.85 * fade))
			d += gap
		carry = seg - (d - gap)
	if path.size() > 1:
		draw_arc(path[path.size() - 1], 8.0, 0, TAU, 16, Color(1, 0.92, 0.6, 0.6), 2.0)


func _draw_cannon() -> void:
	var p: Vector2 = sim.launch_pos
	var ang: float = (aim_dir.angle() if aim_dir != Vector2.ZERO else sim.launch_dir.angle()) + PI * 0.5
	var armed: bool = sim.special_armed
	var glow: Color = Color("#ff7a2a") if armed else Color("#2fd4ff")
	draw_circle(p, 30.0, Color(glow, 0.12))
	draw_circle(p, 24.0, Color("#26364d"))
	draw_arc(p, 24.0, 0, TAU, 32, glow, 3.0)
	draw_set_transform(p, ang, Vector2.ONE)
	draw_rect(Rect2(-9, -40, 18, 40), Color("#3a4c66"))
	draw_rect(Rect2(-9, -40, 18, 6), glow)
	draw_rect(Rect2(-5, -30, 10, 18), Color(1.0, 0.45, 0.2) if armed else Color(0.3, 0.7, 0.9))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(p, 8.0, Color("#101a2b"))
