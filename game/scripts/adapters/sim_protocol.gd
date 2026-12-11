class_name SimProtocol
extends RefCounted

var version: int = 1
var actor_stride: int = 20
var projectile_stride: int = 6
var loot_stride: int = 5
var sound_clue_stride: int = 4
var event_stride: int = 6

# Actor snapshot field indices
var af_id: int = 0
var af_kind: int = 1
var af_x: int = 2
var af_y: int = 3
var af_prev_x: int = 4
var af_prev_y: int = 5
var af_facing: int = 6
var af_move_angle: int = 7
var af_move_ratio: int = 8
var af_hp: int = 9
var af_max_hp: int = 10
var af_armor: int = 11
var af_flags: int = 12
var af_hero_index: int = 13
var af_weapon_index: int = 14
var af_ai_state: int = 15
var af_faction: int = 16
var af_reload_progress: int = 17
var af_cosmetic_index: int = 18

# HUD field indices
var hf_hp: int = 0
var hf_max_hp: int = 1
var hf_armor: int = 2
var hf_max_armor: int = 3
var hf_active_slot: int = 4
var hf_weapon_index: int = 5
var hf_alt_weapon_index: int = 6
var hf_mag_ammo: int = 7
var hf_reserve_ammo: int = 8
var hf_is_reloading: int = 9
var hf_reload_progress: int = 10
var hf_ability_ready: int = 11
var hf_ability_active: int = 12
var hf_ability_cd_remaining: int = 13
var hf_ability_cd_total: int = 14
var hf_alive_count: int = 15
var hf_eliminations: int = 16
var hf_zone_enabled: int = 17
var hf_zone_stage: int = 18
var hf_zone_phase: int = 19
var hf_zone_time_remaining: int = 20
var hf_zone_radius: int = 21
var hf_zone_center_x: int = 22
var hf_zone_center_y: int = 23
var hf_zone_next_radius: int = 24
var hf_zone_next_x: int = 25
var hf_zone_next_y: int = 26
var hf_outside_zone: int = 27
var hf_wave_current: int = 28
var hf_wave_total: int = 29
var hf_objective_index: int = 30
var hf_objective_total: int = 31
var hf_objective_progress: int = 32
var hf_interact_hint: int = 33
var hf_match_time_sec: int = 34
var hf_match_phase: int = 35
var hf_coins_picked: int = 36

# Event types
var ev_shot: int = 0
var ev_hit_actor: int = 1
var ev_hit_wall: int = 2
var ev_death: int = 3
var ev_reload_start: int = 4
var ev_reload_end: int = 5
var ev_empty: int = 6
var ev_pickup: int = 7
var ev_door: int = 8
var ev_ability: int = 9
var ev_zone_phase: int = 10
var ev_wave_start: int = 11
var ev_objective: int = 12
var ev_footstep: int = 13
var ev_lost_sight: int = 14
var ev_match_end: int = 15

# Flags
var flag_alive: int = 1
var flag_visible_to_player: int = 2
var flag_reloading: int = 4
var flag_in_bush: int = 8
var flag_ability_active: int = 16
var flag_is_player: int = 32

# Buttons
var btn_fire: int = 1
var btn_reload: int = 2
var btn_ability: int = 4
var btn_interact: int = 8
var btn_swap: int = 16


func load_from_dict(p: Dictionary) -> void:
	version = int(p.get("protocol_version", 1))
	actor_stride = int(p.get("actor_stride", 20))
	projectile_stride = int(p.get("projectile_stride", 6))
	loot_stride = int(p.get("loot_stride", 5))
	sound_clue_stride = int(p.get("sound_clue_stride", 4))
	event_stride = int(p.get("event_stride", 6))

	var af: Dictionary = p.get("actor_fields", {})
	af_id = int(af.get("id", 0))
	af_kind = int(af.get("kind", 1))
	af_x = int(af.get("x", 2))
	af_y = int(af.get("y", 3))
	af_prev_x = int(af.get("prev_x", 4))
	af_prev_y = int(af.get("prev_y", 5))
	af_facing = int(af.get("facing", 6))
	af_move_angle = int(af.get("move_angle", 7))
	af_move_ratio = int(af.get("move_ratio", 8))
	af_hp = int(af.get("hp", 9))
	af_max_hp = int(af.get("max_hp", 10))
	af_armor = int(af.get("armor", 11))
	af_flags = int(af.get("flags", 12))
	af_hero_index = int(af.get("hero_index", 13))
	af_weapon_index = int(af.get("weapon_index", 14))
	af_ai_state = int(af.get("ai_state", 15))
	af_faction = int(af.get("faction", 16))
	af_reload_progress = int(af.get("reload_progress", 17))
	af_cosmetic_index = int(af.get("cosmetic_index", 18))

	var hf: Dictionary = p.get("hud_fields", {})
	hf_hp = int(hf.get("hp", 0))
	hf_max_hp = int(hf.get("max_hp", 1))
	hf_armor = int(hf.get("armor", 2))
	hf_max_armor = int(hf.get("max_armor", 3))
	hf_active_slot = int(hf.get("active_slot", 4))
	hf_weapon_index = int(hf.get("weapon_index", 5))
	hf_alt_weapon_index = int(hf.get("alt_weapon_index", 6))
	hf_mag_ammo = int(hf.get("mag_ammo", 7))
	hf_reserve_ammo = int(hf.get("reserve_ammo", 8))
	hf_is_reloading = int(hf.get("is_reloading", 9))
	hf_reload_progress = int(hf.get("reload_progress", 10))
	hf_ability_ready = int(hf.get("ability_ready", 11))
	hf_ability_active = int(hf.get("ability_active", 12))
	hf_ability_cd_remaining = int(hf.get("ability_cd_remaining", 13))
	hf_ability_cd_total = int(hf.get("ability_cd_total", 14))
	hf_alive_count = int(hf.get("alive_count", 15))
	hf_eliminations = int(hf.get("eliminations", 16))
	hf_zone_enabled = int(hf.get("zone_enabled", 17))
	hf_zone_stage = int(hf.get("zone_stage", 18))
	hf_zone_phase = int(hf.get("zone_phase", 19))
	hf_zone_time_remaining = int(hf.get("zone_time_remaining", 20))
	hf_zone_radius = int(hf.get("zone_radius", 21))
	hf_zone_center_x = int(hf.get("zone_center_x", 22))
	hf_zone_center_y = int(hf.get("zone_center_y", 23))
	hf_zone_next_radius = int(hf.get("zone_next_radius", 24))
	hf_zone_next_x = int(hf.get("zone_next_x", 25))
	hf_zone_next_y = int(hf.get("zone_next_y", 26))
	hf_outside_zone = int(hf.get("outside_zone", 27))
	hf_wave_current = int(hf.get("wave_current", 28))
	hf_wave_total = int(hf.get("wave_total", 29))
	hf_objective_index = int(hf.get("objective_index", 30))
	hf_objective_total = int(hf.get("objective_total", 31))
	hf_objective_progress = int(hf.get("objective_progress", 32))
	hf_interact_hint = int(hf.get("interact_hint", 33))
	hf_match_time_sec = int(hf.get("match_time_sec", 34))
	hf_match_phase = int(hf.get("match_phase", 35))
	hf_coins_picked = int(hf.get("coins_picked", 36))

	var et: Dictionary = p.get("event_types", {})
	ev_shot = int(et.get("SHOT", 0))
	ev_hit_actor = int(et.get("HIT_ACTOR", 1))
	ev_hit_wall = int(et.get("HIT_WALL", 2))
	ev_death = int(et.get("DEATH", 3))
	ev_reload_start = int(et.get("RELOAD_START", 4))
	ev_reload_end = int(et.get("RELOAD_END", 5))
	ev_empty = int(et.get("EMPTY", 6))
	ev_pickup = int(et.get("PICKUP", 7))
	ev_door = int(et.get("DOOR", 8))
	ev_ability = int(et.get("ABILITY", 9))
	ev_zone_phase = int(et.get("ZONE_PHASE", 10))
	ev_wave_start = int(et.get("WAVE_START", 11))
	ev_objective = int(et.get("OBJECTIVE", 12))
	ev_footstep = int(et.get("FOOTSTEP", 13))
	ev_lost_sight = int(et.get("LOST_SIGHT", 14))
	ev_match_end = int(et.get("MATCH_END", 15))

	var fl: Dictionary = p.get("flags", {})
	flag_alive = int(fl.get("ALIVE", 1))
	flag_visible_to_player = int(fl.get("VISIBLE_TO_PLAYER", 2))
	flag_reloading = int(fl.get("RELOADING", 4))
	flag_in_bush = int(fl.get("IN_BUSH", 8))
	flag_ability_active = int(fl.get("ABILITY_ACTIVE", 16))
	flag_is_player = int(fl.get("IS_PLAYER", 32))

	var btns: Dictionary = p.get("buttons", {})
	btn_fire = int(btns.get("FIRE", 1))
	btn_reload = int(btns.get("RELOAD", 2))
	btn_ability = int(btns.get("ABILITY", 4))
	btn_interact = int(btns.get("INTERACT", 8))
	btn_swap = int(btns.get("SWAP", 16))
