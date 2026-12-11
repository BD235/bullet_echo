extends SceneTree


func _init() -> void:
	call_deferred("_run_bench")


func _run_bench() -> void:
	var cdb := root.get_node_or_null("ContentDB")
	if cdb == null or not cdb.is_loaded:
		push_error("ContentDB not loaded")
		quit(1)
		return

	var cfg: Dictionary = cdb.build_match_setup_cfg(
		"battle_royale",
		"hero_scout",
		"weapon_smg_01",
		"weapon_rifle_01",
		9001,
		1, 1, 1, 0, {}
	)
	var br := SimulationBridge.new()
	if not br.setup_match(cfg):
		push_error("Stress setup failed: " + br.last_error)
		quit(1)
		return

	var tick_times: Array[float] = []
	tick_times.resize(1200)

	for t in range(1200):
		# Keep projectile pool near stress ceiling (256)
		var cur_p := int(br.get_perf_counters().get("active_projectiles", 0))
		while cur_p < 256:
			var ang := float(cur_p) * 0.025
			if not br.debug_force_spawn_projectile(Vector2(1150.0, 860.0), Vector2.from_angle(ang) * 1200.0, 1.0, 700.0):
				break
			cur_p += 1

		br.set_player_input(Vector2(cos(float(t) * 0.03), sin(float(t) * 0.03)), Vector2.RIGHT, true, 0)
		var t0 := Time.get_ticks_usec()
		br.step(1.0 / 60.0)
		br.drain_events()
		var t1 := Time.get_ticks_usec()
		tick_times[t] = float(t1 - t0) / 1000.0

	tick_times.sort()
	var p50 := tick_times[int(1200 * 0.50)]
	var p95 := tick_times[int(1200 * 0.95)]
	var p99 := tick_times[int(1200 * 0.99)]
	var perf := br.get_perf_counters()
	print("=== Stress Benchmark (1 player + 15 bots + 256 projectiles, 1200 ticks) ===")
	print("NOTE: Desktop headless measurement ONLY — NOT Android device evidence.")
	print("Sim step ms: p50=%.4f  p95=%.4f  p99=%.4f  max_native=%.4f" % [
		p50, p95, p99, float(perf.get("max_tick_ms", 0.0))
	])
	print("Overflows (proj/loot/ev): %d / %d / %d" % [
		int(perf.get("projectile_overflow_count", 0)),
		int(perf.get("loot_overflow_count", 0)),
		int(perf.get("event_overflow_count", 0)),
	])
	quit(0)
