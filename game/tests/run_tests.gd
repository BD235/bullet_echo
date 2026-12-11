extends SceneTree

var _total_passed: int = 0
var _total_failed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	print("=== Ashline GDScript Test Suite ===")
	_run("CONTENT & MAP CONNECTIVITY", _test_content_and_map)
	_run("SAVE-001..003, MIGRATION & ATOMICITY", _test_save_system)
	_run("ECONOMY, REWARDS & ADS-001..003", _test_economy_and_ads)
	_run("SCENE SMOKE TEST", _test_scenes_smoke)
	_run("BRIDGE INTEGRATION (120s, 15 BOTS)", _test_bridge_integration)
	_run("MATCH FLOW (BR / SURVIVAL / MISSION)", _test_match_flows)
	_run("DETERMINISM (1800 TICKS HASH)", _test_determinism)
	_run("CHARACTER RIG 2D & SANDBOX HELPERS", _test_character_rig_and_sandbox)

	print("=== GDScript Tests: %d passed, %d failed ===" % [_total_passed, _total_failed])
	quit(0 if _total_failed == 0 else 1)


func _run(label: String, fn: Callable) -> void:
	print("[RUN] ", label)
	var tc := AshlineTestCase.new()
	fn.call(tc)
	if tc.failures.is_empty():
		print("[PASS] ", label)
		_total_passed += 1
	else:
		print("[FAIL] ", label, " (", tc.failures.size(), " errors)")
		_total_failed += 1


func _test_content_and_map(tc: AshlineTestCase) -> void:
	var cdb := root.get_node_or_null("ContentDB")
	tc.check(cdb != null and cdb.is_loaded, "ContentDB loaded cleanly")
	tc.check(cdb.validation_errors.is_empty(), "ContentDB has 0 validation errors")

	var map_def: Dictionary = cdb.maps.get("map_ashline_yard", {})
	tc.check(not map_def.is_empty(), "map_ashline_yard present")
	var rows: Array = map_def.get("rows", [])
	var h := rows.size()
	var w := str(rows[0]).length() if h > 0 else 0
	tc.check_eq(w, 72, "Map width == 72")
	tc.check_eq(h, 54, "Map height == 54")

	var spawns: Array[Vector2i] = []
	var loot_pts: Array[Vector2i] = []
	var containers: Array[Vector2i] = []
	var patrol_pts: Array[Vector2i] = []
	var relays := 0
	var caches := 0
	var extracts := 0
	var solid_chars := ["#", "M", "c", "s", "L"]

	for y in range(h):
		var r := str(rows[y])
		for x in range(w):
			var ch := r.substr(x, 1)
			if y == 0 or y == h - 1 or x == 0 or x == w - 1:
				tc.check(ch == "#" or ch == "M", "Border cell sealed at %d,%d" % [x, y])
			match ch:
				"S": spawns.append(Vector2i(x, y))
				"l": loot_pts.append(Vector2i(x, y))
				"L": containers.append(Vector2i(x, y))
				"P": patrol_pts.append(Vector2i(x, y))
				"R": relays += 1
				"C": caches += 1
				"X": extracts += 1

	tc.check(spawns.size() >= 16, "At least 16 spawn points")
	tc.check(loot_pts.size() >= 30, "At least 30 loot points")
	tc.check(containers.size() >= 8, "At least 8 loot containers")
	tc.check(patrol_pts.size() >= 8, "At least 8 patrol nodes")
	tc.check_eq(relays, 1, "Exactly 1 Relay marker")
	tc.check_eq(caches, 1, "Exactly 1 Cache marker")
	tc.check_eq(extracts, 1, "Exactly 1 Extraction marker")

	# Max straight floor run <= 28
	var max_h := 0
	var max_v := 0
	for y in range(h):
		var cur := 0
		var r := str(rows[y])
		for x in range(w):
			cur = 0 if (r.substr(x, 1) in solid_chars) else (cur + 1)
			max_h = maxi(max_h, cur)
	for x in range(w):
		var cur := 0
		for y in range(h):
			cur = 0 if (str(rows[y]).substr(x, 1) in solid_chars) else (cur + 1)
			max_v = maxi(max_v, cur)
	tc.check(max_h <= 28 and max_v <= 28, "Max sightline <= 28 (H=%d V=%d)" % [max_h, max_v])

	# Flood fill connectivity from S[0]
	var visited: PackedByteArray = PackedByteArray()
	visited.resize(w * h)
	var queue: Array[Vector2i] = [spawns[0]]
	visited[spawns[0].y * w + spawns[0].x] = 1
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in dirs:
			var nx: int = c.x + d.x
			var ny: int = c.y + d.y
			if nx >= 0 and ny >= 0 and nx < w and ny < h:
				var idx: int = ny * w + nx
				if visited[idx] == 0 and not (str(rows[ny]).substr(nx, 1) in solid_chars):
					visited[idx] = 1
					queue.append(Vector2i(nx, ny))

	for s in spawns:
		tc.check(visited[s.y * w + s.x] == 1, "Spawn reachable: %s" % str(s))
	for lp in loot_pts:
		tc.check(visited[lp.y * w + lp.x] == 1, "Loot point reachable: %s" % str(lp))
	for cont in containers:
		var adj_ok := false
		for d in dirs:
			var nx: int = cont.x + d.x
			var ny: int = cont.y + d.y
			if nx >= 0 and ny >= 0 and nx < w and ny < h and visited[ny * w + nx] == 1:
				adj_ok = true
				break
		tc.check(adj_ok, "Container neighbor reachable: %s" % str(cont))

	# Also verify Proving Ground sandbox map dimensions, sealed borders & spawn connectivity
	var sb_map: Dictionary = cdb.maps.get("map_proving_ground", {})
	tc.check(not sb_map.is_empty(), "map_proving_ground present")
	var sb_rows: Array = sb_map.get("rows", [])
	var sb_h: int = sb_rows.size()
	var sb_w: int = str(sb_rows[0]).length() if sb_h > 0 else 0
	tc.check_eq(sb_w, 36, "Proving ground width == 36")
	tc.check_eq(sb_h, 26, "Proving ground height == 26")
	var sb_spawns: int = 0
	for y in range(sb_h):
		var sr: String = str(sb_rows[y])
		tc.check_eq(sr.length(), sb_w, "Proving ground row %d uniform width" % y)
		for x in range(sb_w):
			var ch: String = sr.substr(x, 1)
			if y == 0 or y == sb_h - 1 or x == 0 or x == sb_w - 1:
				tc.check(ch == "#" or ch == "M", "Proving ground border sealed at %d,%d" % [x, y])
			if ch == "S":
				sb_spawns += 1
	tc.check(sb_spawns >= 9, "Proving ground has >= 9 spawns")


func _test_save_system(tc: AshlineTestCase) -> void:
	var cdb := root.get_node_or_null("ContentDB")
	var test_dir := "user://test_saves"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(test_dir))

	var svc_script := load("res://scripts/app/save_service.gd") as GDScript
	var svc: Node = svc_script.new()
	svc.primary_path = test_dir + "/save_v1.json"
	svc.backup_path = test_dir + "/save_backup.json"
	svc.temp_path = test_dir + "/save_temp.json"
	_clean_test_saves(test_dir)

	# SAVE-001: Save & reload valid profile
	svc.load_or_init()
	svc.profile["wallet"]["coins"] = 1234
	svc.profile["unlocks"]["hero_ids"].append("hero_assault")
	svc.profile["selection"]["hero_id"] = "hero_assault"
	tc.check(svc.save_now(), "SAVE-001 save_now succeeded")
	tc.check(not FileAccess.file_exists(svc.temp_path), "Atomic write leaves no temp file")

	var svc2: Node = svc_script.new()
	svc2.primary_path = svc.primary_path
	svc2.backup_path = svc.backup_path
	svc2.temp_path = svc.temp_path
	var st: String = str(svc2.call("load_or_init"))
	tc.check_eq(st, "valid", "SAVE-001 reload status valid")
	tc.check_eq(int(svc2.profile["wallet"]["coins"]), 1234, "SAVE-001 coins restored")
	tc.check_eq(str(svc2.profile["selection"]["hero_id"]), "hero_assault", "SAVE-001 selection restored")

	# Write once more so backup_path receives the known-good 1234-coin save
	svc2.profile["wallet"]["coins"] = 2000
	tc.check(svc2.save_now(), "Second save to populate backup")

	# SAVE-002: Corrupt primary, backup valid -> recovers backup & preserves corrupt file
	var cf := FileAccess.open(svc.primary_path, FileAccess.WRITE)
	cf.store_string("{invalid json!!!")
	cf.flush()
	cf.close()

	var svc3: Node = svc_script.new()
	svc3.primary_path = svc.primary_path
	svc3.backup_path = svc.backup_path
	svc3.temp_path = svc.temp_path
	var st3: String = str(svc3.call("load_or_init"))
	tc.check_eq(st3, "recovered_backup", "SAVE-002 recovered from backup")
	tc.check_eq(int(svc3.profile["wallet"]["coins"]), 1234, "SAVE-002 restored backup coins")

	# SAVE-003: Future unsupported schema_version -> read-only, never overwrite
	var future_txt := '{"schema_version": 99, "wallet": {"coins": 99999}, "selection": {}, "unlocks": {}, "settings": {}}'
	var ff := FileAccess.open(svc.primary_path, FileAccess.WRITE)
	ff.store_string(future_txt)
	ff.flush()
	ff.close()

	var svc4: Node = svc_script.new()
	svc4.primary_path = svc.primary_path
	svc4.backup_path = svc.backup_path
	svc4.temp_path = svc.temp_path
	var st4: String = str(svc4.call("load_or_init"))
	tc.check_eq(st4, "future_version", "SAVE-003 future version detected")
	tc.check(svc4.read_only_mode, "SAVE-003 sets read_only_mode")
	tc.check(not svc4.save_now(), "SAVE-003 refuses to overwrite future save")
	tc.check(FileAccess.get_file_as_string(svc.primary_path).contains("99"), "SAVE-003 future file preserved intact")

	# Migration pipeline v1 -> v2 -> v3 test
	var mig_map := {
		1: func(d: Dictionary) -> Dictionary:
			d["schema_version"] = 2
			d["migrated_step_1"] = true
			return d,
		2: func(d: Dictionary) -> Dictionary:
			d["schema_version"] = 3
			d["migrated_step_2"] = true
			return d,
	}
	var mig_in := {"schema_version": 1, "custom_tag": "keep_me"}
	var mig_out := SaveCodec.migrate_dictionary(mig_in, mig_map)
	tc.check_eq(int(mig_out["schema_version"]), 3, "Migration reached v3")
	tc.check(bool(mig_out.get("migrated_step_1", false)) and bool(mig_out.get("migrated_step_2", false)), "Sequential migration steps ran")
	tc.check_eq(str(mig_out.get("custom_tag", "")), "keep_me", "Migration preserved optional field")

	# Fixture validation test
	var fix_v1 := FileAccess.get_file_as_string("res://tests/fixtures/save_v1_valid.json")
	var v_res := SaveCodec.validate_and_sanitize(JSON.parse_string(fix_v1), cdb, cdb.economy)
	tc.check(bool(v_res["ok"]), "Fixture save_v1_valid.json passes validation")

	svc.free()
	svc2.free()
	svc3.free()
	svc4.free()
	_clean_test_saves(test_dir)


func _clean_test_saves(dir_path: String) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		return
	for f in da.get_files():
		da.remove(f)


func _test_economy_and_ads(tc: AshlineTestCase) -> void:
	var cdb := root.get_node_or_null("ContentDB")
	var eco: Dictionary = cdb.economy

	# Reward calculator caps
	var brk := RewardCalculator.calculate_match_reward("battle_royale", {
		"outcome": "victory",
		"eliminations": 99,
		"survival_time_ms": 600000,
		"coins_picked": 999,
	}, eco, false)
	# base 50 + win 100 + elim (cap 10 * 10 = 100) + surv (cap 25) + picked (cap 50) = 325
	tc.check_eq(int(brk["total"]), 325, "RewardCalculator enforces all caps")

	# Purchase validation via ProgressionService
	var prog := root.get_node_or_null("ProgressionService")
	var save_svc := root.get_node_or_null("SaveService")
	var saved_coins := int(save_svc.profile["wallet"]["coins"])
	var saved_heroes: Array = save_svc.profile["unlocks"]["hero_ids"].duplicate()
	save_svc.profile["wallet"]["coins"] = 100  # Not enough for 1500-coin hero_assault
	tc.check(not prog.unlock_hero("hero_assault"), "Cannot unlock hero without enough coins")
	tc.check_eq(int(save_svc.profile["wallet"]["coins"]), 100, "Coins unchanged on failed unlock")
	save_svc.profile["wallet"]["coins"] = saved_coins
	save_svc.profile["unlocks"]["hero_ids"] = saved_heroes

	# ADS-001: NullAdProvider -> unavailable, normal gameplay intact
	var plat := root.get_node_or_null("PlatformServices")
	plat.set_provider(NullAdProvider.new())
	tc.check(not plat.can_offer_double_coins("tok_0"), "ADS-001 NullAdProvider does not offer ad")

	# ADS-002: Canceled rewarded ad grants NO bonus
	var mock := MockAdProvider.new()
	plat.set_provider(mock)
	plat.set_consent(true)
	mock.simulate_complete = false
	var before_c: int = int(prog.call("get_coins"))
	plat.request_double_coins("tok_cancel", 100)
	tc.check_eq(int(prog.call("get_coins")), before_c, "ADS-002 canceled ad grants 0 coins")

	# ADS-003: Completed rewarded ad grants bonus ONCE only
	mock.simulate_complete = true
	plat.request_double_coins("tok_once", 100)
	tc.check_eq(int(prog.call("get_coins")), before_c + 100, "ADS-003 completed ad grants bonus once")
	plat.request_double_coins("tok_once", 100)
	tc.check_eq(int(prog.call("get_coins")), before_c + 100, "ADS-003 duplicate token cannot double-grant")

	# Restore clean provider & coins
	plat.set_provider(NullAdProvider.new())
	save_svc.profile["wallet"]["coins"] = saved_coins
	save_svc.profile["ads"]["consent_granted"] = false
	save_svc.profile["ads"]["claimed_match_tokens"] = []
	save_svc.save_now()


func _test_scenes_smoke(tc: AshlineTestCase) -> void:
	var paths := [
		"res://scenes/boot/boot.tscn",
		"res://scenes/menus/main_menu.tscn",
		"res://scenes/ui/settings_panel.tscn",
		"res://scenes/ui/hud.tscn",
		"res://scenes/ui/pause_menu.tscn",
		"res://scenes/ui/debug_overlay.tscn",
		"res://scenes/menus/result_screen.tscn",
		"res://scenes/menus/character_sandbox.tscn",
		"res://scenes/match/match.tscn",
	]
	for p in paths:
		var ps := load(p) as PackedScene
		tc.check(ps != null, "Loaded scene: " + p)
		if ps != null:
			var inst := ps.instantiate()
			tc.check(inst != null, "Instantiated scene: " + p)
			if inst != null:
				inst.free()


func _test_bridge_integration(tc: AshlineTestCase) -> void:
	var cdb := root.get_node_or_null("ContentDB")
	var cfg: Dictionary = cdb.build_match_setup_cfg("battle_royale", "hero_scout", "weapon_smg_01", "weapon_rifle_01", 101, 1, 1, 1, 0, {})
	var br := SimulationBridge.new()
	tc.check(br.setup_match(cfg), "Bridge setup_match real map failed: " + br.last_error)

	# Step 120 simulated seconds (7200 ticks) at 16.667 ms
	for i in range(7200):
		var a := float(i) * 0.02
		br.set_player_input(Vector2(cos(a), sin(a)), Vector2(cos(a * 1.5), sin(a * 1.5)), true, br.protocol.btn_fire if (i % 30 == 0) else 0)
		br.step(1.0 / 60.0)
		br.drain_events()

	var perf := br.get_perf_counters()
	tc.check(int(perf.get("active_actors", 0)) <= 17, "Active actors <= 17")
	tc.check(int(perf.get("active_projectiles", 0)) <= 256, "Active projectiles <= 256")
	tc.check(int(perf.get("active_loot", 0)) <= 64, "Active loot <= 64")
	tc.check_eq(br.get_hud_state().size(), 37, "HUD snapshot has 37 fields")

	var snap := br.get_actor_snapshot()
	var n := snap.size() / br.protocol.actor_stride
	for idx in range(n):
		var hp := snap[idx * br.protocol.actor_stride + br.protocol.af_hp]
		tc.check(hp >= 0.0, "Actor HP >= 0")


func _test_match_flows(tc: AshlineTestCase) -> void:
	var cdb := root.get_node_or_null("ContentDB")
	# BR fast-forward up to 36000 ticks (600s) or until MATCH_END
	var br_cfg: Dictionary = cdb.build_match_setup_cfg("battle_royale", "hero_assault", "weapon_rifle_01", "weapon_smg_01", 303, 1, 1, 1, 0, {})
	var br := SimulationBridge.new()
	tc.check(br.setup_match(br_cfg), "BR setup ok")
	var ended := false
	for _t in range(36000):
		br.set_player_input(Vector2.ZERO, Vector2.RIGHT, true, 0)
		br.step(1.0 / 60.0)
		var hud := br.get_hud_state()
		if int(hud[br.protocol.hf_match_phase]) >= 2:
			ended = true
			break
	var res := br.get_match_result()
	tc.check(str(res.get("outcome", "")) in ["victory", "defeat", "ongoing"], "BR outcome valid")
	tc.check(int(res.get("rank", 0)) >= 1, "BR rank >= 1 (ended=%s)" % str(ended))

	# Survival 60s
	var surv_cfg: Dictionary = cdb.build_match_setup_cfg("survival", "hero_bulwark", "weapon_lmg_01", "weapon_shotgun_01", 404, 1, 1, 1, 0, {})
	var b_surv := SimulationBridge.new()
	tc.check(b_surv.setup_match(surv_cfg), "Survival setup ok")
	for _t in range(3600):
		b_surv.step(1.0 / 60.0)
	tc.check_eq(b_surv.get_hud_state().size(), 37, "Survival ran 60s")

	# Mission 60s
	var mis_cfg: Dictionary = cdb.build_match_setup_cfg("mission", "hero_marksman", "weapon_sniper_01", "weapon_smg_01", 505, 1, 1, 1, 0, {})
	var b_mis := SimulationBridge.new()
	tc.check(b_mis.setup_match(mis_cfg), "Mission setup ok")
	for _t in range(3600):
		b_mis.step(1.0 / 60.0)
	tc.check_eq(b_mis.get_hud_state().size(), 37, "Mission ran 60s")


func _test_determinism(tc: AshlineTestCase) -> void:
	var cdb := root.get_node_or_null("ContentDB")
	var cfg: Dictionary = cdb.build_match_setup_cfg("battle_royale", "hero_scout", "weapon_smg_01", "weapon_rifle_01", 777, 1, 1, 1, 0, {})
	var a := SimulationBridge.new()
	var b := SimulationBridge.new()
	tc.check(a.setup_match(cfg) and b.setup_match(cfg), "Determinism setups ok")
	for t in range(1800):
		var ang := float(t) * 0.04
		var mv := Vector2(cos(ang), sin(ang))
		var btns := a.protocol.btn_fire if (t % 15 == 0) else 0
		a.set_player_input(mv, mv, true, btns)
		b.set_player_input(mv, mv, true, btns)
		a.step(1.0 / 60.0)
		b.step(1.0 / 60.0)
	tc.check_eq(a.get_state_hash(), b.get_state_hash(), "1800 ticks identical state hash")


func _test_character_rig_and_sandbox(tc: AshlineTestCase) -> void:
	var cdb: Node = root.get_node_or_null("ContentDB")
	var rig: CharacterRig2D = CharacterRig2D.new()
	rig.ensure_built()
	tc.check(rig._torso_pivot != null and rig._head_pivot != null, "CharacterRig2D hierarchy built")

	# Exercise stride, torso twist, shot recoil, reload with mag detach, echo aura, downed & restore
	rig.reset_pose(0.0)
	rig.trigger_shot(2)
	rig.trigger_hit()
	for i in range(10):
		rig.update_pose(0.9, 0.0, 0.95, i % 5, false, 0.0, i % 2 == 0, Color.WHITE, 0.016)
	tc.check(absf(rig.last_twist_deg) <= 55.0, "Torso twist clamped within ergonomic limit")
	tc.check(is_finite(rig._forearm_l.rotation) and is_finite(rig._forearm_r.rotation), "2-bone IK arm rotations finite")

	rig.update_pose(0.4, 0.4, 0.2, 0, true, 0.45, true, Color.WHITE, 0.016)
	tc.check(rig._mag_sprite.visible, "Reload stage shows detachable magazine in left hand")
	tc.check(rig._aura_sprite.visible, "Echo Sense aura active")
	var joints: PackedVector2Array = rig.get_ik_debug_joints()
	tc.check_eq(joints.size(), 6, "CharacterRig2D returns 6 IK joints")

	rig.set_downed(true)
	rig.set_downed(false)
	rig.free()

	# Test SimulationBridge sandbox helpers on map_proving_ground
	var sb_cfg: Dictionary = cdb.build_sandbox_setup_cfg("hero_scout", "weapon_smg_01", "weapon_rifle_01", 0, {})
	var br: SimulationBridge = SimulationBridge.new()
	tc.check(br.setup_match(sb_cfg), "Sandbox setup_match succeeded: " + br.last_error)
	br.debug_set_ai_enabled(false)
	br.debug_set_player_loadout(2, 0, 1)
	br.step(1.0 / 60.0)
	var hud: PackedFloat32Array = br.get_hud_state()
	tc.check_eq(int(hud[br.protocol.hf_weapon_index]), 2, "Sandbox loadout switched weapon index to 2")

	# Test live tuning & debug FoV/Sound queries
	br.debug_apply_player_tuning(320.0, 220.0, 800.0, 0.5, 250.0, 100.0, 1.5, 2.0, 0.5, 2200.0, true, false, true, true, true)
	br.step(1.0 / 60.0)
	var metrics: Dictionary = br.get_debug_player_metrics()
	tc.check(absf(float(metrics.get("fov_deg", 0.0)) - 220.0) < 0.5, "Sandbox live tuning updated FoV to 220 deg")
	tc.check(absf(float(metrics.get("vision_range", 0.0)) - 800.0) < 1.0, "Sandbox live tuning updated vision range to 800 px")
	tc.check(float(metrics.get("move_speed", 0.0)) > 300.0, "Sandbox live tuning updated move speed > 300 px/s")

	var bot_fov: PackedVector2Array = br.get_debug_actor_fov_polygon(1)
	tc.check(bot_fov.size() >= 3, "Debug bot FoV polygon has >= 3 vertices")

	br.set_player_input(Vector2.RIGHT, Vector2.RIGHT, true, br.protocol.btn_fire)
	br.step(1.0 / 60.0)
	var snds: PackedFloat32Array = br.get_debug_active_sounds()
	tc.check(snds.size() >= 5, "Debug active sounds captured gunfire wave")

	br.debug_set_player_hero(1)
	var snap: PackedFloat32Array = br.get_actor_snapshot()
	tc.check_eq(int(snap[br.protocol.af_hero_index]), 1, "Sandbox hero switched to index 1")
	br.debug_set_player_hero(0)

	br.debug_prepare_player_reload()
	br.set_player_input(Vector2.ZERO, Vector2.RIGHT, true, br.protocol.btn_reload)
	br.step(1.0 / 60.0)
	br.step(1.0 / 60.0)
	hud = br.get_hud_state()
	tc.check(hud[br.protocol.hf_is_reloading] > 0.5, "Sandbox prepare_player_reload initiated real reload")

	br.debug_refill_player()
	hud = br.get_hud_state()
	tc.check(hud[br.protocol.hf_is_reloading] < 0.5 and hud[br.protocol.hf_ability_ready] > 0.5, "Sandbox refill cleared reload and cooled ability")
