class_name BoardSim
extends RefCounted
## Deterministic, node-free simulation of a Voltbreak run.
## Adapters (BoardView / MatchController) only read state and drain `events`.

const PHASE_AIMING := "aiming"
const PHASE_FIRING := "firing"
const PHASE_PERK := "perk"
const PHASE_WON := "won"
const PHASE_LOST := "lost"


class Ball:
	extends RefCounted
	var id: int = 0
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var age: float = 0.0
	var child: bool = false
	var fire: bool = false
	var split_done: bool = false
	var shock_cd: float = 0.0
	var dead: bool = false


class Block:
	extends RefCounted
	var id: int = 0
	var shape: String = "square"
	var pos: Vector2 = Vector2.ZERO
	var hp: int = 1
	var max_hp: int = 1
	var color_id: String = "cyan"
	var half: float = 27.0
	var radius: float = 27.0
	var is_circle: bool = false
	var boss: bool = false
	var flash: float = 0.0
	var local_pts: PackedVector2Array = PackedVector2Array()
	var wpts: PackedVector2Array = PackedVector2Array()

	func refresh() -> void:
		wpts = PackedVector2Array()
		for p in local_pts:
			wpts.append(p + pos)

	func bottom() -> float:
		return pos.y + (radius if is_circle else half)


class Peg:
	extends RefCounted
	var id: int = 0
	var pos: Vector2 = Vector2.ZERO
	var radius: float = 9.0
	var kind: String = "score"
	var color_id: String = "blue"
	var color: Color = Color.WHITE
	var value: int = 12
	var dead: bool = false


# --- config (cached) ---
var cfg: Dictionary = {}
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var width: float = 540.0
var height: float = 660.0
var cell: float = 60.0
var cols: int = 9
var rows: int = 10
var danger_y: float = 600.0
var launch_pos: Vector2 = Vector2(270, 640)
var ball_radius: float = 7.0
var ball_speed: float = 900.0
var fire_interval: float = 0.075
var max_waves: int = 50
var boss_every: int = 10
var perk_every: int = 3

# --- state ---
var phase: String = PHASE_AIMING
var wave: int = 1
var score: int = 0
var coins: int = 0
var balls_total: int = 5
var balls_to_fire: int = 0
var fire_timer: float = 0.0
var launch_dir: Vector2 = Vector2.UP
var balls: Array[Ball] = []
var blocks: Array[Block] = []
var pegs: Array[Peg] = []
var perks: Dictionary = {}
var offered_perks: Array = []
var special_charge: float = 0.0
var special_armed: bool = false
var events: Array = []
var turn_time: float = 0.0
var blocks_destroyed: int = 0
var bosses_killed: int = 0
var total_hits: int = 0

var _next_id: int = 1
var _first_is_fire: bool = false
var _shapes: Array = []
var _palette: Array = []
var _peg_defs: Array = []
var _perk_defs: Array = []
var _colors: Dictionary = {}
var _blocks_dirty: bool = false
var _pegs_dirty: bool = false


func setup(seed_val: int, content: Dictionary) -> void:
	cfg = content["sim_config"]
	var b: Dictionary = cfg["board"]
	width = float(b["width"])
	height = float(b["height"])
	cell = float(b["cell"])
	cols = int(b["cols"])
	rows = int(b["rows"])
	danger_y = cell * rows
	launch_pos = Vector2(width * 0.5, float(b["launch_y"]))
	var bl: Dictionary = cfg["ball"]
	ball_radius = float(bl["radius"])
	ball_speed = float(bl["speed"])
	fire_interval = float(bl["fire_interval"])
	max_waves = int(cfg["max_waves"])
	boss_every = int(cfg["boss_every"])
	perk_every = int(cfg["perk_every"])
	_shapes = content["blocks"]["shapes"]
	_palette = content["blocks"]["palette"]
	_peg_defs = content["pegs"]["pegs"]
	_perk_defs = content["perks"]["perks"]
	_colors.clear()
	for p: Dictionary in _palette:
		_colors[str(p["id"])] = Color.html(str(p["color"]))
	for pd: Dictionary in _peg_defs:
		_colors[str(pd["id"])] = Color.html(str(pd["color"]))
	rng.seed = seed_val
	balls_total = int(cfg["start_balls"])
	wave = 1
	var prefill: int = int(cfg["prefill_rows"])
	for i in range(prefill):
		_spawn_row()
		if i < prefill - 1:
			_advance_rows()
	phase = PHASE_AIMING
	if bool(cfg["start_perk"]):
		_offer_perks()


func color_of(id: String) -> Color:
	return _colors.get(id, Color.WHITE)


func perk_def(id: String) -> Dictionary:
	for d: Dictionary in _perk_defs:
		if str(d["id"]) == id:
			return d
	return {}


# ---------------------------------------------------------------- stats
func perk_level(id: String) -> int:
	return int(perks.get(id, 0))


func power() -> int:
	return 1 + perk_level("power_shot")


func crit_chance() -> float:
	return float(cfg["crit"]["chance"]) + float(cfg["crit"]["per_perk"]) * perk_level("crit_chance")


func special_ready() -> bool:
	return special_charge >= float(cfg["special"]["charge_max"])


func special_ratio() -> float:
	return clampf(special_charge / float(cfg["special"]["charge_max"]), 0.0, 1.0)


func _charge(amount: float) -> void:
	var mult: float = 1.0 + float(cfg["special"]["fire_core_bonus"]) * perk_level("fire_core")
	special_charge = minf(float(cfg["special"]["charge_max"]), special_charge + amount * mult)


func drain_events() -> Array:
	var e: Array = events
	events = []
	return e


# ---------------------------------------------------------------- player actions
func fire(dir: Vector2) -> bool:
	if phase != PHASE_AIMING:
		return false
	var d: Vector2 = dir.normalized()
	var m: float = float(cfg["ball"]["min_aim_elevation"])
	if d.y > -m:
		var sx: float = 1.0 if d.x >= 0.0 else -1.0
		d = Vector2(sx * sqrt(1.0 - m * m), -m)
	launch_dir = d
	balls_to_fire = balls_total
	fire_timer = 0.0
	turn_time = 0.0
	_first_is_fire = special_armed
	special_armed = false
	phase = PHASE_FIRING
	return true


func arm_special() -> bool:
	if phase != PHASE_AIMING or special_armed or not special_ready():
		return false
	special_armed = true
	special_charge = 0.0
	events.append({"t": "armed"})
	return true


func choose_perk(id: String) -> bool:
	if phase != PHASE_PERK or not offered_perks.has(id):
		return false
	perks[id] = perk_level(id) + 1
	if id == "extra_ball":
		balls_total += 1
	offered_perks = []
	phase = PHASE_AIMING
	events.append({"t": "perk", "id": id})
	return true


# ---------------------------------------------------------------- stepping
func step(dt: float) -> void:
	if phase != PHASE_FIRING:
		return
	turn_time += dt
	_spawn_queued(dt)
	var n: int = balls.size()
	for k in range(n):
		_update_ball(balls[k], dt)
	var alive: Array[Ball] = []
	for b in balls:
		if not b.dead:
			alive.append(b)
	balls = alive
	for blk in blocks:
		if blk.flash > 0.0:
			blk.flash = maxf(0.0, blk.flash - dt * 6.0)
	if _blocks_dirty:
		var keep_b: Array[Block] = []
		for blk in blocks:
			if blk.hp > 0:
				keep_b.append(blk)
		blocks = keep_b
		_blocks_dirty = false
	if _pegs_dirty:
		var keep_p: Array[Peg] = []
		for pg in pegs:
			if not pg.dead:
				keep_p.append(pg)
		pegs = keep_p
		_pegs_dirty = false
	if balls.is_empty() and balls_to_fire <= 0:
		_end_turn()


func _spawn_queued(dt: float) -> void:
	if balls_to_fire <= 0:
		return
	fire_timer -= dt
	while balls_to_fire > 0 and fire_timer <= 0.0:
		var b: Ball = Ball.new()
		b.id = _nid()
		b.pos = launch_pos
		b.vel = launch_dir * ball_speed
		if _first_is_fire:
			b.fire = true
			_first_is_fire = false
		balls.append(b)
		balls_to_fire -= 1
		fire_timer += fire_interval
		events.append({"t": "launch", "pos": launch_pos, "fire": b.fire})


func _nid() -> int:
	_next_id += 1
	return _next_id


func _update_ball(ball: Ball, dt: float) -> void:
	if ball.dead:
		return
	ball.age += dt
	ball.shock_cd = maxf(0.0, ball.shock_cd - dt)
	if ball.age > float(cfg["ball"]["stall_gravity_after"]):
		ball.vel.y += float(cfg["ball"]["stall_gravity"]) * dt
	if ball.age > float(cfg["ball"]["max_age"]):
		ball.dead = true
		return
	ball.pos += ball.vel * dt
	var r: float = ball_radius
	var bounced: bool = false
	if ball.pos.x < r:
		ball.pos.x = r
		ball.vel.x = absf(ball.vel.x)
		bounced = true
	elif ball.pos.x > width - r:
		ball.pos.x = width - r
		ball.vel.x = -absf(ball.vel.x)
		bounced = true
	if ball.pos.y < r:
		ball.pos.y = r
		ball.vel.y = absf(ball.vel.y)
		bounced = true
	if ball.pos.y > height + r * 2.0 and ball.vel.y > 0.0:
		ball.dead = true
		return
	for blk in blocks:
		if blk.hp <= 0:
			continue
		if absf(ball.pos.y - blk.pos.y) > blk.radius + r + 1.0:
			continue
		var n: Vector2 = _collide_block(ball.pos, blk, ball)
		if n != Vector2.ZERO:
			if ball.vel.dot(n) < 0.0:
				ball.vel = ball.vel.bounce(n)
				bounced = true
				_on_block_hit(ball, blk, n)
				if ball.dead:
					return
	for pg in pegs:
		if pg.dead:
			continue
		if absf(ball.pos.y - pg.pos.y) > pg.radius + r + 1.0:
			continue
		var n2: Vector2 = _collide_circle(ball, pg.pos, pg.radius + r)
		if n2 != Vector2.ZERO:
			if ball.vel.dot(n2) < 0.0:
				ball.vel = ball.vel.bounce(n2)
				bounced = true
				_on_peg_hit(ball, pg)
				if ball.dead:
					return
	if bounced:
		_fix_velocity(ball)


func _fix_velocity(ball: Ball) -> void:
	var ratio: float = float(cfg["ball"]["min_vertical_ratio"])
	var v: Vector2 = ball.vel.normalized()
	if absf(v.y) < ratio:
		var sy: float = 1.0 if v.y >= 0.0 else -1.0
		var sx: float = 1.0 if v.x >= 0.0 else -1.0
		v = Vector2(sx * sqrt(1.0 - ratio * ratio), sy * ratio)
	ball.vel = v * ball_speed


## Circle vs circle. Pushes ball out of `c` and returns the contact normal (ZERO if none).
func _collide_circle(ball: Ball, c: Vector2, rr: float) -> Vector2:
	var d: Vector2 = ball.pos - c
	var d2: float = d.length_squared()
	if d2 >= rr * rr:
		return Vector2.ZERO
	var dist: float = sqrt(d2)
	var n: Vector2 = Vector2.UP if dist < 0.001 else d / dist
	ball.pos = c + n * rr
	return n


func _collide_block(_p: Vector2, blk: Block, ball: Ball) -> Vector2:
	if blk.is_circle:
		return _collide_circle(ball, blk.pos, blk.radius + ball_radius)
	var d: Vector2 = ball.pos - blk.pos
	var lim: float = blk.radius + ball_radius
	if d.length_squared() > lim * lim:
		return Vector2.ZERO
	var cp: Vector2 = SimGeometry.closest_on_polygon(ball.pos, blk.wpts)
	var inside: bool = Geometry2D.is_point_in_polygon(ball.pos, blk.wpts)
	var v: Vector2 = ball.pos - cp
	var dist: float = v.length()
	var n: Vector2
	if inside:
		n = (cp - ball.pos).normalized() if dist > 0.001 else Vector2.UP
	else:
		if dist >= ball_radius:
			return Vector2.ZERO
		n = v / maxf(dist, 0.0001)
	ball.pos = cp + n * ball_radius
	return n


# ---------------------------------------------------------------- hits
func _on_block_hit(ball: Ball, blk: Block, n: Vector2) -> void:
	total_hits += 1
	var contact: Vector2 = ball.pos - n * ball_radius
	if ball.fire:
		_explode(contact, float(cfg["special"]["fire_radius"]), _fire_damage())
		ball.dead = true
		return
	var crit: bool = rng.randf() < crit_chance()
	var dmg: int = power() * (int(cfg["crit"]["mult"]) if crit else 1)
	_damage_block(blk, dmg, contact, crit)
	_charge(float(cfg["special"]["charge_per_hit"]))
	if perk_level("split_shot") > 0 and not ball.child and not ball.split_done:
		ball.split_done = true
		var chance: float = float(cfg["split"]["base_chance"]) + float(cfg["split"]["per_level"]) * (perk_level("split_shot") - 1)
		if rng.randf() < minf(1.0, chance):
			_spawn_child(ball)
	_try_shock(ball, blk, contact)


func _fire_damage() -> int:
	var s: Dictionary = cfg["special"]
	return int(float(s["fire_damage_base"]) + float(s["fire_damage_per_wave"]) * wave)


func _damage_block(blk: Block, dmg: int, pos: Vector2, crit: bool) -> void:
	if blk.hp <= 0:
		return
	blk.hp -= dmg
	blk.flash = 1.0
	score += dmg
	events.append({"t": "hit", "pos": pos, "dmg": dmg, "crit": crit, "boss": blk.boss})
	if blk.hp <= 0:
		blk.hp = 0
		_blocks_dirty = true
		blocks_destroyed += 1
		score += blk.max_hp * int(cfg["score"]["block_break_mult"])
		_charge(float(cfg["special"]["charge_per_break"]))
		var sp: Dictionary = cfg["spawn"]
		if blk.boss:
			bosses_killed += 1
			coins += int(sp["boss_coin_drop"])
		elif rng.randf() < float(sp["coin_drop_chance"]):
			coins += 1
			events.append({"t": "coin", "pos": blk.pos, "n": 1})
		events.append({"t": "break", "pos": blk.pos, "color": blk.color_id, "boss": blk.boss})


func _try_shock(ball: Ball, src: Block, from: Vector2) -> void:
	var lvl: int = perk_level("electric_bounce")
	if lvl <= 0 or ball.shock_cd > 0.0:
		return
	var e: Dictionary = cfg["electric"]
	ball.shock_cd = float(e["cooldown"])
	var rng_px: float = float(e["range"]) + float(e["range_per_level"]) * lvl
	var cands: Array = []
	for b in blocks:
		if b == src or b.hp <= 0:
			continue
		var d: float = from.distance_to(b.pos)
		if d <= rng_px:
			cands.append([d, b])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var count: int = mini(mini(1 + lvl, int(e["max_targets"])), cands.size())
	for i in range(count):
		var tb: Block = cands[i][1]
		events.append({"t": "shock", "from": from, "to": tb.pos})
		_damage_block(tb, lvl, tb.pos, false)


func _spawn_child(ball: Ball) -> void:
	var c: Ball = Ball.new()
	c.id = _nid()
	c.pos = ball.pos
	c.child = true
	c.split_done = true
	var a: float = float(cfg["split"]["angle"])
	var sgn: float = 1.0 if rng.randf() < 0.5 else -1.0
	c.vel = ball.vel.rotated(a * sgn)
	balls.append(c)
	events.append({"t": "split", "pos": ball.pos})


func _on_peg_hit(ball: Ball, pg: Peg) -> void:
	total_hits += 1
	pg.dead = true
	_pegs_dirty = true
	score += pg.value
	_charge(float(cfg["special"]["charge_per_peg"]))
	events.append({"t": "peg", "pos": pg.pos, "value": pg.value, "color": pg.color})
	if ball.fire:
		_explode(pg.pos, float(cfg["special"]["fire_radius"]), _fire_damage())
		ball.dead = true
		return
	match pg.kind:
		"coin":
			coins += 1
			events.append({"t": "coin", "pos": pg.pos, "n": 1})
		"explode":
			var pc: Dictionary = cfg["peg"]
			_explode(pg.pos, float(pc["explode_radius"]), int(pc["explode_damage_base"]) + wave / int(pc["explode_wave_div"]), false)
		"split":
			if not ball.child:
				_spawn_child(ball)


func _explode(pos: Vector2, radius: float, dmg: int, is_fire: bool = true) -> void:
	events.append({"t": "explode", "pos": pos, "radius": radius, "fire": is_fire})
	for blk in blocks:
		if blk.hp > 0 and pos.distance_to(blk.pos) <= radius + blk.radius * 0.6:
			_damage_block(blk, dmg, blk.pos, false)
	for pg in pegs:
		if not pg.dead and pos.distance_to(pg.pos) <= radius:
			pg.dead = true
			_pegs_dirty = true
			score += pg.value
			events.append({"t": "peg", "pos": pg.pos, "value": pg.value, "color": pg.color})
			if pg.kind == "coin":
				coins += 1


# ---------------------------------------------------------------- turn flow
func _end_turn() -> void:
	wave += 1
	if wave > max_waves:
		wave = max_waves
		phase = PHASE_WON
		events.append({"t": "win"})
		return
	balls_total += int(cfg["balls_per_wave"])
	_advance_rows()
	_spawn_row()
	events.append({"t": "wave", "wave": wave})
	if _is_lost():
		phase = PHASE_LOST
		events.append({"t": "lose"})
		return
	if wave % perk_every == 0:
		_offer_perks()
	else:
		phase = PHASE_AIMING


func _is_lost() -> bool:
	for b in blocks:
		if b.hp > 0 and b.bottom() > danger_y + 8.0:
			return true
	return false


func _offer_perks() -> void:
	var pool: Array = []
	for d: Dictionary in _perk_defs:
		if perk_level(str(d["id"])) < int(d["max_level"]):
			pool.append(str(d["id"]))
	offered_perks = []
	while offered_perks.size() < 3 and not pool.is_empty():
		var i: int = rng.randi_range(0, pool.size() - 1)
		offered_perks.append(pool[i])
		pool.remove_at(i)
	phase = PHASE_PERK if not offered_perks.is_empty() else PHASE_AIMING


func _advance_rows() -> void:
	for b in blocks:
		if b.hp > 0:
			b.pos.y += cell
			b.refresh()
	var keep: Array[Peg] = []
	for p in pegs:
		if p.dead:
			continue
		p.pos.y += cell
		if p.pos.y < danger_y + cell * 0.5:
			keep.append(p)
	pegs = keep


func _pick_weighted(items: Array) -> Dictionary:
	var total: float = 0.0
	for it: Dictionary in items:
		if int(it.get("unlock_wave", 1)) > wave:
			continue
		total += float(it["weight"])
	var r: float = rng.randf() * total
	var acc: float = 0.0
	var last: Dictionary = {}
	for it: Dictionary in items:
		if int(it.get("unlock_wave", 1)) > wave:
			continue
		acc += float(it["weight"])
		last = it
		if r <= acc:
			return it
	return last


func _wave_hp() -> float:
	var h: Dictionary = cfg["hp"]
	return float(h["base"]) + float(h["per_wave"]) * wave


func _make_block(shape: String, pos: Vector2, hp: int, color_id: String, boss: bool) -> Block:
	var b: Block = Block.new()
	b.id = _nid()
	b.shape = shape
	b.pos = pos
	b.hp = hp
	b.max_hp = hp
	b.color_id = color_id
	b.boss = boss
	b.half = cell * 0.45
	if boss:
		b.is_circle = true
		b.radius = cell * 1.35
		b.half = b.radius
	elif shape == "circle":
		b.is_circle = true
		b.radius = b.half
	else:
		b.local_pts = SimGeometry.shape_points(shape, b.half)
		b.radius = b.half * 1.45
		b.refresh()
	return b


func _spawn_boss() -> void:
	var hp: int = int(round(_wave_hp() * float(cfg["hp"]["boss_mult"])))
	var boss: Block = _make_block("circle", Vector2(width * 0.5, cell), hp, "red", true)
	# the boss crushes whatever sits where it appears
	for b in blocks:
		if b.hp > 0 and b.pos.distance_to(boss.pos) < boss.radius + b.radius:
			b.hp = 0
			_blocks_dirty = true
	for p in pegs:
		if p.pos.distance_to(boss.pos) < boss.radius + p.radius:
			p.dead = true
			_pegs_dirty = true
	blocks.append(boss)
	events.append({"t": "boss", "pos": boss.pos})


func _overlaps_existing(pos: Vector2, margin: float) -> bool:
	for b in blocks:
		if b.hp > 0 and b.pos.distance_to(pos) < b.radius + margin:
			return true
	return false


func _spawn_row() -> void:
	var sp: Dictionary = cfg["spawn"]
	var is_boss: bool = wave > 0 and wave % boss_every == 0
	if is_boss:
		_spawn_boss()
	var prog: float = clampf(float(wave) / float(max_waves), 0.0, 1.0)
	var chance: float = lerpf(float(sp["block_chance_start"]), float(sp["block_chance_end"]), prog)
	var order: Array = range(cols)
	for i in range(order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	var placed: int = 0
	var max_blocks: int = int(sp["max_blocks_per_row"])
	var hp_mean: float = _wave_hp()
	var jit: float = float(cfg["hp"]["jitter"])
	var free_cols: Array = []
	for c: int in order:
		var pos: Vector2 = Vector2(c * cell + cell * 0.5, cell * 0.5)
		if _overlaps_existing(pos, cell * 0.5):
			continue
		free_cols.append(c)
		if placed < max_blocks and rng.randf() < chance:
			_place_block(pos, hp_mean, jit)
			placed += 1
		elif rng.randf() < float(sp["peg_chance"]):
			_place_peg(pos + Vector2(rng.randf_range(-12.0, 12.0), rng.randf_range(-12.0, 12.0)))
	if placed == 0 and not is_boss and not free_cols.is_empty():
		var c0: int = free_cols[0]
		_place_block(Vector2(c0 * cell + cell * 0.5, cell * 0.5), hp_mean, jit)


func _place_block(pos: Vector2, hp_mean: float, jit: float) -> void:
	var shape: String = str(_pick_weighted(_shapes)["id"])
	var hp: int = maxi(1, int(round(hp_mean * (1.0 + rng.randf_range(-jit, jit)))))
	var col: String = str(_palette[rng.randi_range(0, _palette.size() - 1)]["id"])
	# keep spawned pegs from overlapping the new block
	var keep: Array[Peg] = []
	for p in pegs:
		if p.pos.distance_to(pos) > cell * 0.6:
			keep.append(p)
	pegs = keep
	blocks.append(_make_block(shape, pos, hp, col, false))


func _place_peg(pos: Vector2) -> void:
	var d: Dictionary = _pick_weighted(_peg_defs)
	var p: Peg = Peg.new()
	p.id = _nid()
	p.pos = pos
	p.radius = float(cfg["peg"]["radius"])
	p.kind = str(d["effect"])
	p.color_id = str(d["id"])
	p.color = color_of(p.color_id)
	p.value = int(d["value"])
	pegs.append(p)


# ---------------------------------------------------------------- aim preview
func predict_path(dir: Vector2, max_bounces: int = 3, max_len: float = 1500.0) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array([launch_pos])
	var probe: Ball = Ball.new()
	probe.pos = launch_pos
	var d: Vector2 = dir.normalized()
	var stepl: float = 6.0
	var travelled: float = 0.0
	var bounces: int = 0
	var r: float = ball_radius
	while travelled < max_len and bounces <= max_bounces:
		probe.pos += d * stepl
		travelled += stepl
		var hit: bool = false
		if probe.pos.x < r:
			probe.pos.x = r
			d.x = absf(d.x)
			hit = true
		elif probe.pos.x > width - r:
			probe.pos.x = width - r
			d.x = -absf(d.x)
			hit = true
		if probe.pos.y < r:
			probe.pos.y = r
			d.y = absf(d.y)
			hit = true
		if probe.pos.y > height:
			break
		for blk in blocks:
			if blk.hp <= 0 or absf(probe.pos.y - blk.pos.y) > blk.radius + r + 1.0:
				continue
			var n: Vector2 = _collide_block(probe.pos, blk, probe)
			if n != Vector2.ZERO:
				d = d.bounce(n)
				hit = true
		if not hit:
			for pg in pegs:
				if pg.dead or absf(probe.pos.y - pg.pos.y) > pg.radius + r + 1.0:
					continue
				var n2: Vector2 = _collide_circle(probe, pg.pos, pg.radius + r)
				if n2 != Vector2.ZERO:
					d = d.bounce(n2)
					hit = true
		if hit:
			pts.append(probe.pos)
			bounces += 1
	pts.append(probe.pos)
	return pts


# ---------------------------------------------------------------- results / debug
func result() -> Dictionary:
	return {
		"won": phase == PHASE_WON,
		"wave": wave,
		"score": score,
		"coins": coins,
		"blocks_destroyed": blocks_destroyed,
		"bosses_killed": bosses_killed,
		"balls": balls_total,
		"perks": perks.duplicate(),
	}


func state_hash() -> int:
	var s: String = "%d|%d|%d|%d|%s" % [wave, score, coins, balls_total, phase]
	for b in blocks:
		s += "|%d:%d:%d:%d" % [b.id, b.hp, int(b.pos.x), int(b.pos.y)]
	for p in pegs:
		s += "|p%d:%d:%d" % [p.id, int(p.pos.x), int(p.pos.y)]
	for ball in balls:
		s += "|b%d,%d" % [int(ball.pos.x * 10.0), int(ball.pos.y * 10.0)]
	return s.hash()
