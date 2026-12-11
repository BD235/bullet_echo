class_name MatchController
extends Node

const MAX_ACTOR_VIEWS: int = 17

@export var map_renderer_path: NodePath
@export var actor_presentation_path: NodePath
@export var projectile_renderer_path: NodePath
@export var effect_pool_path: NodePath
@export var loot_renderer_path: NodePath
@export var fov_renderer_path: NodePath
@export var zone_renderer_path: NodePath
@export var camera_rig_path: NodePath
@export var hud_path: NodePath
@export var pause_menu_path: NodePath
@export var debug_overlay_path: NodePath

var bridge: SimulationBridge = SimulationBridge.new()
var input_collector: InputCollector = InputCollector.new()

var _map_renderer: MapRenderer
var _actor_root: Node2D
var _proj_renderer: ProjectileRenderer
var _fx_pool: EffectPool
var _loot_renderer: LootRenderer
var _fov_renderer: FovRenderer
var _zone_renderer: ZoneRenderer
var _camera: CameraRig
var _hud: Control
var _pause_menu: Control
var _debug_overlay: Control

var _actor_views: Array[ActorView] = []
var _actor_visible_by_id: Dictionary = {}
var _player_entity_id: int = 0
var _player_world_pos: Vector2 = Vector2.ZERO
var _paused: bool = false
var _match_ended: bool = false
var _end_delay_timer: float = -1.0
var _hud_refresh_timer: float = 0.0
var _mode_id: String = "battle_royale"
var _seed: int = 1


func _ready() -> void:
	_map_renderer = get_node_or_null(map_renderer_path) as MapRenderer
	_actor_root = get_node_or_null(actor_presentation_path) as Node2D
	_proj_renderer = get_node_or_null(projectile_renderer_path) as ProjectileRenderer
	_fx_pool = get_node_or_null(effect_pool_path) as EffectPool
	_loot_renderer = get_node_or_null(loot_renderer_path) as LootRenderer
	_fov_renderer = get_node_or_null(fov_renderer_path) as FovRenderer
	_zone_renderer = get_node_or_null(zone_renderer_path) as ZoneRenderer
	_camera = get_node_or_null(camera_rig_path) as CameraRig
	_hud = get_node_or_null(hud_path) as Control
	_pause_menu = get_node_or_null(pause_menu_path) as Control
	_debug_overlay = get_node_or_null(debug_overlay_path) as Control

	_start_match_from_router()


func _start_match_from_router() -> void:
	if not ContentDB.is_loaded:
		SceneRouter.pending_error_message = "Content data failed to load."
		SceneRouter.goto_screen("boot")
		return

	if not bridge.create_native():
		SceneRouter.pending_error_message = bridge.last_error
		SceneRouter.goto_screen("boot")
		return

	_mode_id = SceneRouter.last_match_mode
	_seed = SceneRouter.last_match_seed
	Diagnostics.current_seed = _seed

	var sel := ProgressionService.get_selection()
	var hero_id := str(sel.get("hero_id", "hero_scout"))
	var prim_id := str(sel.get("primary_weapon_id", "weapon_smg_01"))
	var alt_id := str(sel.get("alternate_weapon_id", "weapon_rifle_01"))
	var cos_id := str(sel.get("cosmetic_id", ""))
	var settings := SettingsService.get_settings()

	var cfg := ContentDB.build_match_setup_cfg(
		_mode_id,
		hero_id,
		prim_id,
		alt_id,
		_seed,
		ProgressionService.get_hero_level(hero_id),
		ProgressionService.get_weapon_level(prim_id),
		ProgressionService.get_weapon_level(alt_id),
		ProgressionService.get_cosmetic_index(cos_id),
		settings
	)

	if not bridge.setup_match(cfg):
		SceneRouter.pending_error_message = bridge.last_error
		SceneRouter.goto_screen("boot")
		return

	var mode_def := ContentDB.get_mode(_mode_id)
	var map_id := str(mode_def.get("map_id", "map_ashline_yard"))
	var map_def: Dictionary = ContentDB.maps.get(map_id, {})
	if _map_renderer != null:
		_map_renderer.build_from_map(map_def, _seed)

	var map_w := float(int(map_def.get("width", 72)) * int(map_def.get("cell_size", 32)))
	var map_h := float(int(map_def.get("height", 54)) * int(map_def.get("cell_size", 32)))
	if _camera != null:
		_camera.set_map_bounds(map_w, map_h)

	if _fx_pool != null:
		var lkp_ms := float(ContentDB.sim_config.get("last_known_marker_ms", 2000))
		_fx_pool.set_last_known_lifetime(lkp_ms / 1000.0)

	_init_actor_view_pool()
	_sync_presentation(0.0)

	AudioService.play_music("res://assets/audio/music/music_match_loop.wav")
	AudioService.play_ambience("res://assets/audio/music/amb_wind_loop.wav")

	if _pause_menu != null:
		_pause_menu.visible = false
	if _debug_overlay != null:
		_debug_overlay.visible = false


func _init_actor_view_pool() -> void:
	if _actor_root == null:
		return
	for ch in _actor_root.get_children():
		ch.queue_free()
	_actor_views.clear()

	var hero_tex: Array[Texture2D] = []
	for h in ContentDB.heroes:
		hero_tex.append(load(str(h.get("body_sprite", ""))) as Texture2D)
	var weapon_tex: Array[Texture2D] = []
	for w in ContentDB.weapons:
		var view_d: Dictionary = w.get("view", {})
		weapon_tex.append(load(str(view_d.get("sprite", ""))) as Texture2D)
	var cos_tints: Array[Color] = []
	for c in ContentDB.economy.get("cosmetics", []):
		cos_tints.append(Color(str(c.get("tint", "#ffffff"))))

	var ring_p := load("res://assets/sprites/heroes/actor_ring_player.svg") as Texture2D
	var ring_e := load("res://assets/sprites/heroes/actor_ring_enemy.svg") as Texture2D
	var legs_t := load("res://assets/sprites/heroes/actor_legs_walk.svg") as Texture2D
	var down_t := load("res://assets/sprites/heroes/actor_downed.svg") as Texture2D

	for i in range(MAX_ACTOR_VIEWS):
		var av := ActorView.new()
		av.setup_textures(hero_tex, weapon_tex, cos_tints, ring_p, ring_e, legs_t, down_t)
		av.visible = false
		_actor_root.add_child(av)
		_actor_views.append(av)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if not _match_ended and not _paused:
			set_paused(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and not _match_ended:
		set_paused(not _paused)
	elif event.is_action_pressed("toggle_debug") and _debug_overlay != null:
		if OS.is_debug_build():
			_debug_overlay.visible = not _debug_overlay.visible


func set_paused(p: bool) -> void:
	_paused = p
	if _pause_menu != null:
		_pause_menu.visible = p


func restart_match() -> void:
	SceneRouter.start_match(_mode_id, 0)


func quit_to_menu() -> void:
	AudioService.stop_ambience()
	SceneRouter.goto_screen("main_menu")


func _process(delta: float) -> void:
	if bridge.sim == null:
		return

	if _paused:
		return

	if _match_ended:
		_end_delay_timer -= delta
		if _end_delay_timer <= 0.0:
			var result := bridge.get_match_result()
			var breakdown := ProgressionService.apply_match_result(_mode_id, result)
			AudioService.stop_ambience()
			SceneRouter.finish_match(_mode_id, result, breakdown)
			set_process(false)
		return

	var settings := SettingsService.get_settings()
	var left_joy: Control = (_hud.get("left_joystick") as Control) if _hud != null else null
	var right_joy: Control = (_hud.get("right_joystick") as Control) if _hud != null else null
	var b_fire: Control = (_hud.get("btn_fire") as Control) if _hud != null else null
	var b_rel: Control = (_hud.get("btn_reload") as Control) if _hud != null else null
	var b_ab: Control = (_hud.get("btn_ability") as Control) if _hud != null else null
	var b_int: Control = (_hud.get("btn_interact") as Control) if _hud != null else null
	var b_sw: Control = (_hud.get("btn_swap") as Control) if _hud != null else null

	input_collector.collect(
		get_viewport(),
		_player_world_pos,
		_camera,
		left_joy,
		right_joy,
		b_fire,
		b_rel,
		b_ab,
		b_int,
		b_sw,
		bridge.protocol,
		settings
	)
	bridge.set_player_input(input_collector.move_vec, input_collector.aim_vec, input_collector.aim_active, input_collector.buttons)
	bridge.step(delta)
	_sync_presentation(delta)


func _sync_presentation(delta: float) -> void:
	var proto := bridge.protocol
	var alpha := bridge.get_interpolation_alpha()

	# 1. Actors
	var actors := bridge.get_actor_snapshot()
	var count := mini(actors.size() / proto.actor_stride, MAX_ACTOR_VIEWS)
	_actor_visible_by_id.clear()

	for i in range(count):
		var base := i * proto.actor_stride
		var eid := int(actors[base + proto.af_id])
		var flags := int(actors[base + proto.af_flags])
		var alive := (flags & proto.flag_alive) != 0
		var vis := (flags & proto.flag_visible_to_player) != 0
		var is_p := (flags & proto.flag_is_player) != 0
		var was_vis := (i < _actor_views.size()) and _actor_views[i].was_visible_alive
		_actor_visible_by_id[eid] = (vis or is_p) if alive else (is_p or was_vis)
		if is_p:
			_player_entity_id = eid
			_player_world_pos = Vector2(
				lerpf(actors[base + proto.af_prev_x], actors[base + proto.af_x], alpha),
				lerpf(actors[base + proto.af_prev_y], actors[base + proto.af_y], alpha)
			)
		if i < _actor_views.size():
			_actor_views[i].update_from_snapshot(actors, base, proto, alpha, delta)

	for i in range(count, _actor_views.size()):
		_actor_views[i].visible = false

	# 2. Camera
	if _camera != null:
		_camera.update_target(_player_world_pos, maxf(delta, 0.001))

	# 3. Projectiles & Loot
	if _proj_renderer != null:
		_proj_renderer.update_from_snapshot(bridge.get_projectile_snapshot(), proto.projectile_stride, alpha)
	if _loot_renderer != null:
		_loot_renderer.update_from_snapshot(bridge.get_loot_snapshot(), proto.loot_stride)

	# 4. FoV darkness polygon
	if _fov_renderer != null:
		_fov_renderer.update_polygon(bridge.get_player_fov_polygon())

	# 5. HUD & Zone & Sound Clues
	var hud_snap := bridge.get_hud_state()
	if _zone_renderer != null and hud_snap.size() > proto.hf_zone_next_y:
		_zone_renderer.update_zone(
			hud_snap[proto.hf_zone_enabled] > 0.5,
			Vector2(hud_snap[proto.hf_zone_center_x], hud_snap[proto.hf_zone_center_y]),
			hud_snap[proto.hf_zone_radius],
			Vector2(hud_snap[proto.hf_zone_next_x], hud_snap[proto.hf_zone_next_y]),
			hud_snap[proto.hf_zone_next_radius]
		)

	_hud_refresh_timer += delta
	if _hud != null:
		if _hud.has_method("update_sound_clues"):
			_hud.call("update_sound_clues", bridge.get_sound_clues(), proto.sound_clue_stride)
		if _hud_refresh_timer >= 0.1 or delta == 0.0:
			_hud_refresh_timer = 0.0
			if _hud.has_method("update_hud_state"):
				_hud.call("update_hud_state", hud_snap, proto, _mode_id)

	# 6. Events (FX, audio, doors, match end)
	_process_events(bridge.drain_events(), proto)

	# 7. Debug overlay (debug builds only)
	if _debug_overlay != null and _debug_overlay.visible:
		var perf := bridge.get_perf_counters()
		Diagnostics.last_perf = perf
		if _debug_overlay.has_method("update_debug"):
			_debug_overlay.call("update_debug", perf, _seed, _player_world_pos, bridge.get_debug_bot_states())


func _process_events(evs: PackedFloat32Array, proto: SimProtocol) -> void:
	if evs.is_empty():
		return
	var vib := bool(SettingsService.get_settings().get("vibration_enabled", true))
	var count := evs.size() / proto.event_stride
	for i in range(count):
		var b := i * proto.event_stride
		var et := int(evs[b + 0])
		var pos := Vector2(evs[b + 1], evs[b + 2])
		var a := evs[b + 3]
		var bv := evs[b + 4]
		var c := evs[b + 5]

		if et == proto.ev_shot:
			var shooter_id := int(bv)
			var fam := int(c)
			for av in _actor_views:
				if av.entity_id == shooter_id:
					av.trigger_shot(fam)
					break
			if bool(_actor_visible_by_id.get(shooter_id, false)) and _fx_pool != null:
				_fx_pool.spawn_muzzle(pos, a)
			if shooter_id == _player_entity_id and _camera != null:
				_camera.add_shake(1.8)
				if vib:
					Input.vibrate_handheld(15)
			AudioService.play_sfx_2d(_weapon_fire_sfx(fam), pos, 0.06)
		elif et == proto.ev_hit_actor:
			var victim_id := int(a)
			for av in _actor_views:
				if av.entity_id == victim_id:
					av.trigger_hit_flash()
					break
			if bool(_actor_visible_by_id.get(victim_id, false)) and _fx_pool != null:
				_fx_pool.spawn_hit_puff(pos)
			if victim_id == _player_entity_id and _camera != null:
				_camera.add_shake(4.0)
				if vib:
					Input.vibrate_handheld(35)
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_hit_flesh.wav", pos, 0.08)
		elif et == proto.ev_hit_wall:
			if _fx_pool != null:
				_fx_pool.spawn_spark(pos, a)
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_hit_wall.wav", pos, 0.08, -6.0)
		elif et == proto.ev_death:
			var victim_id := int(a)
			for av in _actor_views:
				if av.entity_id == victim_id:
					av.trigger_death()
					break
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_death.wav", pos, 0.05)
		elif et == proto.ev_reload_start:
			if int(a) == _player_entity_id:
				AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_reload_start.wav", pos, 0.03)
		elif et == proto.ev_reload_end:
			if int(a) == _player_entity_id:
				AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_reload_end.wav", pos, 0.03)
		elif et == proto.ev_empty:
			if int(a) == _player_entity_id:
				AudioService.play_ui("res://assets/audio/sfx/sfx_empty_click.wav")
		elif et == proto.ev_pickup:
			if int(a) == _player_entity_id:
				AudioService.play_ui("res://assets/audio/sfx/sfx_pickup.wav")
			if int(bv) == 99 and _map_renderer != null:
				_map_renderer.mark_container_opened_at_world(pos)
		elif et == proto.ev_door:
			if _map_renderer != null:
				_map_renderer.update_door_at_world(pos, bv > 0.5)
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_door.wav", pos, 0.04)
		elif et == proto.ev_ability:
			if int(a) == _player_entity_id:
				var sfx := "res://assets/audio/sfx/sfx_ability_activate.wav" if bv > 0.5 else "res://assets/audio/sfx/sfx_ability_end.wav"
				AudioService.play_ui(sfx)
		elif et == proto.ev_zone_phase:
			AudioService.play_ui("res://assets/audio/sfx/sfx_zone_warning.wav")
		elif et == proto.ev_footstep:
			var eid := int(a)
			if eid == _player_entity_id or pos.distance_squared_to(_player_world_pos) < 550.0 * 550.0:
				var mat := int(bv)
				AudioService.play_sfx_2d(_footstep_sfx(mat), pos, 0.08, -10.0)
				if bool(_actor_visible_by_id.get(eid, false)) and _fx_pool != null and c >= 0.85:
					_fx_pool.spawn_dust(pos)
		elif et == proto.ev_lost_sight:
			if _fx_pool != null:
				_fx_pool.spawn_last_known(pos)
		elif et == proto.ev_match_end:
			if not _match_ended:
				_match_ended = true
				_end_delay_timer = 1.1


func _weapon_fire_sfx(family: int) -> String:
	match family:
		1: return "res://assets/audio/sfx/sfx_fire_smg.wav"
		2: return "res://assets/audio/sfx/sfx_fire_shotgun.wav"
		3: return "res://assets/audio/sfx/sfx_fire_sniper.wav"
		4: return "res://assets/audio/sfx/sfx_fire_lmg.wav"
		_: return "res://assets/audio/sfx/sfx_fire_rifle.wav"


func _footstep_sfx(mat: int) -> String:
	var v := "01" if (randi() & 1) == 0 else "02"
	match mat:
		1: return "res://assets/audio/sfx/sfx_footstep_dirt_%s.wav" % v
		3: return "res://assets/audio/sfx/sfx_footstep_metal_%s.wav" % v
		_: return "res://assets/audio/sfx/sfx_footstep_concrete_%s.wav" % v
