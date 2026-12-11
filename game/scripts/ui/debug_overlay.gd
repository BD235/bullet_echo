extends Control

@onready var info_label: Label = $Panel/Label


func update_debug(perf: Dictionary, seed_val: int, player_pos: Vector2, bots: Array) -> void:
	if not OS.is_debug_build():
		visible = false
		return
	var fps := Engine.get_frames_per_second()
	var lines: PackedStringArray = PackedStringArray([
		"FPS: %d  |  Seed: %d" % [fps, seed_val],
		"Pos: (%.1f, %.1f)" % [player_pos.x, player_pos.y],
		"Sim tick: %.3f ms (max %.3f ms) | AI %.3f | Path %.3f | FoV %.3f" % [
			float(perf.get("last_tick_ms", 0.0)),
			float(perf.get("max_tick_ms", 0.0)),
			float(perf.get("last_ai_ms", 0.0)),
			float(perf.get("last_path_ms", 0.0)),
			float(perf.get("last_fov_ms", 0.0)),
		],
		"Actors: %d | Proj: %d | Loot: %d | Sounds: %d | FoV rays: %d | Bots tracked: %d" % [
			int(perf.get("active_actors", 0)),
			int(perf.get("active_projectiles", 0)),
			int(perf.get("active_loot", 0)),
			int(perf.get("active_sounds", 0)),
			int(perf.get("fov_ray_count", 0)),
			bots.size(),
		],
		"Overflows (proj/loot/ev/drop): %d / %d / %d / %d" % [
			int(perf.get("projectile_overflow_count", 0)),
			int(perf.get("loot_overflow_count", 0)),
			int(perf.get("event_overflow_count", 0)),
			int(perf.get("dropped_time_events", 0)),
		],
	])
	info_label.text = "\n".join(lines)
