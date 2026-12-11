extends SceneTree
## Headless test suite. Run: tools/run_tests.ps1

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Voltbreak Test Suite ===")
	_run("CONTENT VALIDATION", _test_content)
	_run("SIM SETUP & BOARD BOUNDS", _test_setup)
	_run("BALL LIFECYCLE & WAVE ADVANCE", _test_turn)
	_run("PERKS (SPLIT / ELECTRIC / POWER / FIRE BLAST)", _test_perks)
	_run("COLLISION (SHAPES)", _test_collision)
	_run("FULL RUN & LOSE CONDITION", _test_full_run)
	_run("DETERMINISM", _test_determinism)
	_run("SAVE / BACKUP / REWARDS", _test_save)
	_run("SCENE SMOKE", _test_scenes)
	print("=== Tests: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _run(label: String, fn: Callable) -> void:
	print("[RUN] ", label)
	var fails: Array[String] = []
	fn.call(fails)
	if fails.is_empty():
		print("[PASS] ", label)
		_passed += 1
	else:
		for f in fails:
			print("   [FAIL] ", f)
		print("[FAIL] ", label)
		_failed += 1


func _ck(fails: Array[String], cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)


func _content() -> Dictionary:
	return root.get_node("ContentDB").sim_content()


func _new_sim(seed_val: int, with_perk: bool = false) -> BoardSim:
	var c: Dictionary = _content()
	if not with_perk:
		c = c.duplicate(true)
		c["sim_config"]["start_perk"] = false
	var s: BoardSim = BoardSim.new()
	s.setup(seed_val, c)
	return s


func _run_turn(s: BoardSim, dir: Vector2, max_steps: int = 120 * 90) -> int:
	s.fire(dir)
	var n: int = 0
	while s.phase == BoardSim.PHASE_FIRING and n < max_steps:
		s.step(1.0 / 120.0)
		n += 1
	return n


func _test_content(f: Array[String]) -> void:
	var db: Node = root.get_node("ContentDB")
	_ck(f, db.is_loaded, "ContentDB loaded: " + str(db.validation_errors))


func _test_setup(f: Array[String]) -> void:
	var s: BoardSim = _new_sim(7)
	_ck(f, s.phase == BoardSim.PHASE_AIMING, "starts aiming")
	_ck(f, s.wave == 1, "wave 1")
	_ck(f, s.blocks.size() >= 3, "prefilled blocks: %d" % s.blocks.size())
	for b in s.blocks:
		_ck(f, b.pos.x > 0 and b.pos.x < s.width and b.hp >= 1, "block in bounds & hp>=1")
	var s2: BoardSim = _new_sim(7, true)
	_ck(f, s2.phase == BoardSim.PHASE_PERK and s2.offered_perks.size() == 3, "start perk offer")
	_ck(f, s2.choose_perk(s2.offered_perks[0]) and s2.phase == BoardSim.PHASE_AIMING, "choose perk -> aiming")


func _test_turn(f: Array[String]) -> void:
	var s: BoardSim = _new_sim(11)
	var before_balls: int = s.balls_total
	var steps: int = _run_turn(s, Vector2(0.2, -1.0))
	_ck(f, steps < 120 * 90, "turn terminates (steps=%d)" % steps)
	_ck(f, s.wave == 2, "wave advanced")
	_ck(f, s.balls_total == before_balls + 1, "+1 ball per wave")
	_ck(f, s.phase != BoardSim.PHASE_FIRING, "no longer firing")
	_ck(f, not s.fire(Vector2.UP) or s.phase == BoardSim.PHASE_FIRING, "fire guard")
	var s3: BoardSim = _new_sim(11)
	_ck(f, s3.fire(Vector2(1, 0.5)), "fire accepts bad angle")
	_ck(f, s3.launch_dir.y <= -0.1, "angle clamped upward")


func _test_perks(f: Array[String]) -> void:
	var s: BoardSim = _new_sim(3)
	s.perks = {"power_shot": 2, "electric_bounce": 2, "split_shot": 3}
	_ck(f, s.power() == 3, "power level")
	var shocks: int = 0
	var splits: int = 0
	for i in range(6):
		s.fire(Vector2(randf_range(-0.6, 0.6), -1.0))
		var n: int = 0
		while s.phase == BoardSim.PHASE_FIRING and n < 120 * 60:
			s.step(1.0 / 120.0)
			n += 1
			for e: Dictionary in s.drain_events():
				if e["t"] == "shock":
					shocks += 1
				elif e["t"] == "split":
					splits += 1
		if s.phase == BoardSim.PHASE_PERK:
			s.choose_perk(s.offered_perks[0])
		if s.phase == BoardSim.PHASE_LOST:
			break
	_ck(f, shocks > 0, "electric bounce produced shocks")
	_ck(f, splits > 0, "split shot produced splits")
	var s2: BoardSim = _new_sim(5)
	s2.special_charge = 100.0
	_ck(f, s2.arm_special() and s2.special_armed and s2.special_charge == 0.0, "arm special")
	var hp_before: int = 0
	for b in s2.blocks:
		hp_before += b.hp
	var exploded: bool = false
	s2.fire(Vector2(0, -1))
	var n2: int = 0
	while s2.phase == BoardSim.PHASE_FIRING and n2 < 120 * 60:
		s2.step(1.0 / 120.0)
		n2 += 1
		for e: Dictionary in s2.drain_events():
			if e["t"] == "explode":
				exploded = true
	_ck(f, exploded, "fire blast exploded")


func _test_collision(f: Array[String]) -> void:
	for shape in ["square", "circle", "tri_down", "tri_up", "tri_bl", "tri_br"]:
		var s: BoardSim = _new_sim(1)
		s.blocks.clear()
		s.pegs.clear()
		var blk: BoardSim.Block = s._make_block(shape, Vector2(270, 300), 5, "cyan", false)
		s.blocks.append(blk)
		var ball: BoardSim.Ball = BoardSim.Ball.new()
		ball.pos = Vector2(270, 300 + blk.half + 3.0)
		var n: Vector2 = s._collide_block(ball.pos, blk, ball)
		_ck(f, n != Vector2.ZERO, "%s: overlap detected" % shape)
		var far: BoardSim.Ball = BoardSim.Ball.new()
		far.pos = Vector2(270, 300 + blk.half + 60.0)
		_ck(f, s._collide_block(far.pos, blk, far) == Vector2.ZERO, "%s: no false hit" % shape)
	var s2: BoardSim = _new_sim(2)
	s2.blocks.clear()
	s2.pegs.clear()
	var path: PackedVector2Array = s2.predict_path(Vector2(1, -1))
	_ck(f, path.size() >= 3, "predict path bounces off wall")


func _test_full_run(f: Array[String]) -> void:
	var s: BoardSim = _new_sim(99)
	var rg: RandomNumberGenerator = RandomNumberGenerator.new()
	rg.seed = 5
	var turns: int = 0
	while s.phase != BoardSim.PHASE_LOST and s.phase != BoardSim.PHASE_WON and turns < 80:
		if s.phase == BoardSim.PHASE_PERK:
			s.choose_perk(s.offered_perks[0])
			continue
		var steps: int = _run_turn(s, Vector2(rg.randf_range(-0.9, 0.9), -1.0))
		turns += 1
		_ck(f, steps < 120 * 90, "turn %d terminates" % turns)
		for b in s.balls:
			_ck(f, b.pos.x >= 0 and b.pos.x <= s.width, "ball in x bounds")
	_ck(f, s.phase == BoardSim.PHASE_LOST or s.phase == BoardSim.PHASE_WON or turns >= 80, "run ended or capped")
	_ck(f, s.score > 0, "score accumulated: %d" % s.score)
	print("     full run: turns=%d wave=%d score=%d phase=%s" % [turns, s.wave, s.score, s.phase])
	# forced lose
	var l: BoardSim = _new_sim(4)
	for i in range(14):
		l._advance_rows()
	_ck(f, l._is_lost(), "blocks past danger line => lost")


func _test_determinism(f: Array[String]) -> void:
	var hashes: Array[int] = []
	for run_i in range(2):
		var s: BoardSim = _new_sim(1234)
		var rg: RandomNumberGenerator = RandomNumberGenerator.new()
		rg.seed = 77
		for t in range(6):
			if s.phase == BoardSim.PHASE_PERK:
				s.choose_perk(s.offered_perks[0])
			if s.phase == BoardSim.PHASE_AIMING:
				_run_turn(s, Vector2(rg.randf_range(-0.7, 0.7), -1.0))
		hashes.append(s.state_hash())
	_ck(f, hashes[0] == hashes[1], "same seed => same hash (%d vs %d)" % [hashes[0], hashes[1]])
	var other: BoardSim = _new_sim(4321)
	_run_turn(other, Vector2(0.1, -1))
	_ck(f, other.state_hash() != hashes[0], "different seed differs")


func _test_save(f: Array[String]) -> void:
	var script: GDScript = load("res://scripts/app/save_service.gd")
	var svc: Node = script.new()
	svc.primary_path = "user://t_save.json"
	svc.backup_path = "user://t_backup.json"
	svc.temp_path = "user://t_temp.json"
	for p in [svc.primary_path, svc.backup_path, svc.temp_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_ck(f, svc.load_or_init() == "fresh", "fresh profile")
	var flags: Dictionary = svc.apply_run_result({"wave": 12, "score": 5000, "won": false}, 40)
	_ck(f, bool(flags["new_best_wave"]), "new best wave flagged")
	svc.apply_run_result({"wave": 20, "score": 9000, "won": true}, 60)
	var again: Node = script.new()
	again.primary_path = svc.primary_path
	again.backup_path = svc.backup_path
	again.temp_path = svc.temp_path
	_ck(f, again.load_or_init() == "ok", "reload ok")
	_ck(f, int(again.profile["coins"]) == 100 and int(again.profile["best_wave"]) == 20 and int(again.profile["wins"]) == 1, "persisted values")
	var cf: FileAccess = FileAccess.open(svc.primary_path, FileAccess.WRITE)
	cf.store_string("{ not json")
	cf.close()
	_ck(f, again.load_or_init() == "restored_backup", "corrupt primary => backup")
	_ck(f, int(again.profile["coins"]) == 40, "backup holds previous state (coins=%d)" % int(again.profile["coins"]))
	var calc: Dictionary = RewardCalculator.compute({"coins": 5, "wave": 11, "bosses_killed": 1, "won": true}, root.get_node("ContentDB").economy)
	_ck(f, int(calc["total"]) == 5 + 20 + 10 + 100, "reward total %d" % int(calc["total"]))
	svc.free()
	again.free()


func _test_scenes(f: Array[String]) -> void:
	for key: String in ["boot", "main_menu", "match", "result"]:
		var ps: PackedScene = load(str(root.get_node("SceneRouter").SCENES[key]))
		_ck(f, ps != null, "scene loads: " + key)
		if ps == null:
			continue
		var inst: Node = ps.instantiate()
		root.add_child(inst)
		inst.free()
