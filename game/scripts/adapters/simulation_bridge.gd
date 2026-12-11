class_name SimulationBridge
extends RefCounted

var sim: Object = null
var protocol: SimProtocol = SimProtocol.new()
var last_error: String = ""


func create_native() -> bool:
	if not ClassDB.class_exists("AshlineSimulation"):
		last_error = "Native GDExtension class AshlineSimulation is missing"
		return false
	sim = ClassDB.instantiate("AshlineSimulation")
	if sim == null:
		last_error = "Failed to instantiate AshlineSimulation"
		return false
	var proto: Dictionary = sim.call("get_protocol")
	protocol.load_from_dict(proto)
	return true


func setup_match(cfg: Dictionary) -> bool:
	if sim == null and not create_native():
		return false
	var ok: bool = bool(sim.call("setup", cfg))
	if not ok:
		last_error = str(sim.call("get_last_error"))
	return ok


func set_player_input(move: Vector2, aim: Vector2, aim_active: bool, buttons: int) -> void:
	sim.call("set_player_input", move, aim, aim_active, buttons)


func step(delta: float) -> int:
	return int(sim.call("step", delta))


func get_interpolation_alpha() -> float:
	return float(sim.call("get_interpolation_alpha"))


func get_actor_snapshot() -> PackedFloat32Array:
	return sim.call("get_actor_snapshot")


func get_projectile_snapshot() -> PackedFloat32Array:
	return sim.call("get_projectile_snapshot")


func get_loot_snapshot() -> PackedFloat32Array:
	return sim.call("get_loot_snapshot")


func get_player_fov_polygon() -> PackedVector2Array:
	return sim.call("get_player_fov_polygon")


func get_sound_clues() -> PackedFloat32Array:
	return sim.call("get_sound_clues")


func get_hud_state() -> PackedFloat32Array:
	return sim.call("get_hud_state")


func drain_events() -> PackedFloat32Array:
	return sim.call("drain_events")


func get_match_result() -> Dictionary:
	return sim.call("get_match_result")


func get_perf_counters() -> Dictionary:
	return sim.call("get_perf_counters")


func get_state_hash() -> int:
	return int(sim.call("get_state_hash"))


func get_debug_bot_states() -> Array:
	return sim.call("get_debug_bot_states")


func debug_force_spawn_projectile(pos: Vector2, vel: Vector2, damage: float, max_range: float) -> bool:
	return bool(sim.call("debug_force_spawn_projectile", pos, vel, damage, max_range))


func debug_set_ai_enabled(enabled: bool) -> void:
	sim.call("debug_set_ai_enabled", enabled)


func debug_refill_player() -> void:
	sim.call("debug_refill_player")


func debug_prepare_player_reload() -> void:
	sim.call("debug_prepare_player_reload")


func debug_set_player_loadout(primary_weapon_idx: int, alt_weapon_idx: int, cosmetic_idx: int) -> void:
	sim.call("debug_set_player_loadout", primary_weapon_idx, alt_weapon_idx, cosmetic_idx)


func debug_set_player_hero(hero_idx: int) -> void:
	if sim == null or not sim.has_method("debug_set_player_hero"):
		return
	sim.call("debug_set_player_hero", hero_idx)


func debug_apply_player_tuning(
	move_speed: float,
	fov_deg: float,
	vision_range: float,
	noise_mult: float,
	max_hp: float,
	max_armor: float,
	fire_rate_mult: float,
	reload_speed_mult: float,
	spread_mult: float,
	projectile_speed: float,
	aim_assist: bool,
	auto_fire: bool,
	god_mode: bool,
	infinite_ammo: bool,
	instant_ability: bool
) -> void:
	if sim == null or not sim.has_method("debug_apply_player_tuning"):
		return
	sim.call(
		"debug_apply_player_tuning",
		move_speed,
		fov_deg,
		vision_range,
		noise_mult,
		max_hp,
		max_armor,
		fire_rate_mult,
		reload_speed_mult,
		spread_mult,
		projectile_speed,
		aim_assist,
		auto_fire,
		god_mode,
		infinite_ammo,
		instant_ability
	)


func get_debug_actor_fov_polygon(slot_idx: int) -> PackedVector2Array:
	if sim == null or not sim.has_method("get_debug_actor_fov_polygon"):
		return PackedVector2Array()
	return sim.call("get_debug_actor_fov_polygon", slot_idx)


func get_debug_active_sounds() -> PackedFloat32Array:
	if sim == null or not sim.has_method("get_debug_active_sounds"):
		return PackedFloat32Array()
	return sim.call("get_debug_active_sounds")


func get_debug_player_metrics() -> Dictionary:
	if sim == null or not sim.has_method("get_debug_player_metrics"):
		return {}
	return sim.call("get_debug_player_metrics")
