extends Node

var sim_config: Dictionary = {}
var weapons: Array[Dictionary] = []
var heroes: Array[Dictionary] = []
var abilities: Array[Dictionary] = []
var ai_profiles: Array[Dictionary] = []
var zone_config: Dictionary = {}
var loot_table: Array[Dictionary] = []
var waves: Array[Dictionary] = []
var missions: Array[Dictionary] = []
var modes: Array[Dictionary] = []
var economy: Dictionary = {}
var maps: Dictionary = {}

var weapon_index_by_id: Dictionary = {}
var hero_index_by_id: Dictionary = {}
var ability_index_by_id: Dictionary = {}
var ai_profile_index_by_id: Dictionary = {}

var validation_errors: PackedStringArray = PackedStringArray()
var is_loaded: bool = false

const FAMILY_TO_INDEX: Dictionary = {
	"assault": 0,
	"smg": 1,
	"shotgun": 2,
	"sniper": 3,
	"lmg": 4,
}


func _ready() -> void:
	load_all()


func load_all() -> bool:
	validation_errors.clear()
	is_loaded = false

	sim_config = _read_json_dict("res://data/sim_config.json")
	var w_doc: Dictionary = _read_json_dict("res://data/weapons.json")
	var h_doc: Dictionary = _read_json_dict("res://data/heroes.json")
	var a_doc: Dictionary = _read_json_dict("res://data/abilities.json")
	var ai_doc: Dictionary = _read_json_dict("res://data/ai_profiles.json")
	zone_config = _read_json_dict("res://data/zone_phases.json")
	var loot_doc: Dictionary = _read_json_dict("res://data/loot_tables.json")
	var wave_doc: Dictionary = _read_json_dict("res://data/waves.json")
	var mis_doc: Dictionary = _read_json_dict("res://data/missions.json")
	var mode_doc: Dictionary = _read_json_dict("res://data/modes.json")
	economy = _read_json_dict("res://data/economy.json")
	var yard_map: Dictionary = _read_json_dict("res://data/maps/map_ashline_yard.json")
	var sandbox_map: Dictionary = _read_json_dict("res://data/maps/map_proving_ground.json")

	weapons = _to_dict_array(w_doc.get("weapons", []))
	heroes = _to_dict_array(h_doc.get("heroes", []))
	abilities = _to_dict_array(a_doc.get("abilities", []))
	ai_profiles = _to_dict_array(ai_doc.get("ai_profiles", []))
	loot_table = _to_dict_array(loot_doc.get("entries", []))
	waves = _to_dict_array(wave_doc.get("waves", []))
	missions = _to_dict_array(mis_doc.get("missions", []))
	modes = _to_dict_array(mode_doc.get("modes", []))

	maps.clear()
	if not yard_map.is_empty():
		maps[str(yard_map.get("id", "map_ashline_yard"))] = yard_map
	if not sandbox_map.is_empty():
		maps[str(sandbox_map.get("id", "map_proving_ground"))] = sandbox_map

	_rebuild_indices()
	var errs := validate_loaded_data()
	validation_errors.append_array(errs)
	is_loaded = validation_errors.is_empty()
	if not is_loaded:
		for e in validation_errors:
			push_error("[ContentDB] " + e)
	return is_loaded


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		validation_errors.append("Missing data file: " + path)
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		validation_errors.append("Invalid JSON root dictionary in: " + path)
		return {}
	return parsed as Dictionary


func _to_dict_array(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY:
			out.append(item as Dictionary)
	return out


func _rebuild_indices() -> void:
	weapon_index_by_id.clear()
	for i in range(weapons.size()):
		weapon_index_by_id[str(weapons[i].get("id", ""))] = i

	ability_index_by_id.clear()
	for i in range(abilities.size()):
		ability_index_by_id[str(abilities[i].get("id", ""))] = i

	hero_index_by_id.clear()
	for i in range(heroes.size()):
		hero_index_by_id[str(heroes[i].get("id", ""))] = i

	ai_profile_index_by_id.clear()
	for i in range(ai_profiles.size()):
		ai_profile_index_by_id[str(ai_profiles[i].get("id", ""))] = i


func validate_loaded_data() -> PackedStringArray:
	return validate_content_bundle({
		"sim_config": sim_config,
		"weapons": weapons,
		"heroes": heroes,
		"abilities": abilities,
		"ai_profiles": ai_profiles,
		"zone_config": zone_config,
		"loot_table": loot_table,
		"waves": waves,
		"missions": missions,
		"modes": modes,
		"economy": economy,
		"maps": maps,
	})


static func validate_content_bundle(bundle: Dictionary) -> PackedStringArray:
	var errs := PackedStringArray()
	var w_list: Array = bundle.get("weapons", [])
	var h_list: Array = bundle.get("heroes", [])
	var ab_list: Array = bundle.get("abilities", [])
	var ai_list: Array = bundle.get("ai_profiles", [])
	var m_dict: Dictionary = bundle.get("maps", {})

	if w_list.is_empty():
		errs.append("weapons list is empty")
	if h_list.is_empty():
		errs.append("heroes list is empty")
	if ab_list.is_empty():
		errs.append("abilities list is empty")
	if ai_list.is_empty():
		errs.append("ai_profiles list is empty")

	var w_ids: Dictionary = {}
	for w in w_list:
		var wid := str(w.get("id", ""))
		if wid.is_empty():
			errs.append("Weapon missing id")
		w_ids[wid] = true
		for req in ["display_name", "family", "base_damage", "fire_interval_ms", "magazine_size", "reserve_capacity", "reload_ms", "projectile_speed", "effective_range", "spread_min", "spread_max", "recoil", "sound_intensity", "penetration_policy", "pickup_ammo"]:
			if not w.has(req):
				errs.append("Weapon %s missing field %s" % [wid, req])
		var pellets := int(w.get("pellets", 1))
		if pellets < 1 or pellets > 12:
			errs.append("Weapon %s pellets out of range 1..12: %d" % [wid, pellets])
		if float(w.get("projectile_speed", 0.0)) <= 0.0 or float(w.get("effective_range", 0.0)) <= 0.0:
			errs.append("Weapon %s speed/range must be > 0" % wid)

	var ab_ids: Dictionary = {}
	for ab in ab_list:
		var aid := str(ab.get("id", ""))
		if aid.is_empty():
			errs.append("Ability missing id")
		ab_ids[aid] = true
		for req in ["duration_ms", "cooldown_ms", "effect_type", "effect_magnitude", "sound_intensity", "visibility_effect", "cancel_policy"]:
			if not ab.has(req):
				errs.append("Ability %s missing field %s" % [aid, req])

	for h in h_list:
		var hid := str(h.get("id", ""))
		if hid.is_empty():
			errs.append("Hero missing id")
		for req in ["display_name", "base_hp", "movement_speed", "fov_degrees", "vision_range", "noise_multiplier", "armor_value", "primary_weapon_id", "alternate_weapon_id", "ability_id", "unlock_cost", "upgrade_cap"]:
			if not h.has(req):
				errs.append("Hero %s missing field %s" % [hid, req])
		if not w_ids.has(str(h.get("primary_weapon_id", ""))):
			errs.append("Hero %s unknown primary_weapon_id" % hid)
		if not w_ids.has(str(h.get("alternate_weapon_id", ""))):
			errs.append("Hero %s unknown alternate_weapon_id" % hid)
		if not ab_ids.has(str(h.get("ability_id", ""))):
			errs.append("Hero %s unknown ability_id" % hid)

	for m_id in m_dict.keys():
		var m: Dictionary = m_dict[m_id]
		var rows: Array = m.get("rows", [])
		var w := int(m.get("width", 0))
		var h := int(m.get("height", 0))
		if rows.size() != h or h <= 0 or h > 128 or w <= 0 or w > 128:
			errs.append("Map %s invalid dimensions %dx%d" % [m_id, w, h])
			continue
		for y in range(h):
			if str(rows[y]).length() != w:
				errs.append("Map %s row %d width mismatch" % [m_id, y])
				break

	return errs


func get_hero(hero_id: String) -> Dictionary:
	var idx := int(hero_index_by_id.get(hero_id, -1))
	return heroes[idx] if idx >= 0 else {}


func get_weapon(weapon_id: String) -> Dictionary:
	var idx := int(weapon_index_by_id.get(weapon_id, -1))
	return weapons[idx] if idx >= 0 else {}


func get_ability(ability_id: String) -> Dictionary:
	var idx := int(ability_index_by_id.get(ability_id, -1))
	return abilities[idx] if idx >= 0 else {}


func get_mode(mode_id: String) -> Dictionary:
	for m in modes:
		if str(m.get("id", "")) == mode_id:
			return m
	return {}


func build_match_setup_cfg(
	mode_id: String,
	hero_id: String,
	primary_weapon_id: String,
	alt_weapon_id: String,
	seed: int,
	hero_level: int,
	primary_level: int,
	alt_level: int,
	cosmetic_index: int,
	settings: Dictionary
) -> Dictionary:
	var mode_def := get_mode(mode_id)
	var map_id := str(mode_def.get("map_id", "map_ashline_yard"))
	var map_def: Dictionary = maps.get(map_id, {})

	var converted_weapons: Array = []
	for w in weapons:
		var cw := w.duplicate(true)
		var view_dict: Dictionary = cw.get("view", {})
		cw["muzzle_offset"] = float(view_dict.get("muzzle_offset", 18.0))
		converted_weapons.append(cw)

	var converted_heroes: Array = []
	for h in heroes:
		var ch := h.duplicate(true)
		ch["primary_weapon_index"] = int(weapon_index_by_id.get(str(h.get("primary_weapon_id", "")), 0))
		ch["alternate_weapon_index"] = int(weapon_index_by_id.get(str(h.get("alternate_weapon_id", "")), 0))
		ch["ability_index"] = int(ability_index_by_id.get(str(h.get("ability_id", "")), 0))
		converted_heroes.append(ch)

	var converted_loot: Array = []
	for entry in loot_table:
		var ce := entry.duplicate(true)
		var kind := str(entry.get("kind", "ammo"))
		if kind == "ammo":
			ce["def_index"] = int(FAMILY_TO_INDEX.get(str(entry.get("family", "assault")), 0))
		elif kind == "weapon":
			ce["def_index"] = int(weapon_index_by_id.get(str(entry.get("weapon_id", "")), 0))
		else:
			ce["def_index"] = 0
		converted_loot.append(ce)

	var converted_waves: Array = []
	for wv in waves:
		var cw := wv.duplicate(true)
		cw["ai_profile_index"] = int(ai_profile_index_by_id.get(str(wv.get("ai_profile", "normal")), 1))
		converted_waves.append(cw)

	var mission_bots := 6
	var mission_prof := 1
	if mode_id == "mission" and not missions.is_empty():
		mission_bots = int(missions[0].get("bot_count", 6))
		mission_prof = int(ai_profile_index_by_id.get(str(missions[0].get("ai_profile", "normal")), 1))

	return {
		"seed": seed,
		"mode": mode_id,
		"player_hero_index": int(hero_index_by_id.get(hero_id, 0)),
		"player_primary_weapon": int(weapon_index_by_id.get(primary_weapon_id, 0)),
		"player_alt_weapon": int(weapon_index_by_id.get(alt_weapon_id, 1)),
		"player_hero_level": hero_level,
		"player_primary_level": primary_level,
		"player_alt_level": alt_level,
		"player_cosmetic_index": cosmetic_index,
		"bot_count": int(mode_def.get("bot_count", 15)),
		"default_ai_profile": int(ai_profile_index_by_id.get(str(mode_def.get("default_ai_profile", "normal")), 1)),
		"mission_bot_count": mission_bots,
		"mission_ai_profile": mission_prof,
		"aim_sensitivity": float(settings.get("aim_sensitivity", 1.0)),
		"aim_assist": bool(settings.get("aim_assist", true)),
		"auto_fire": bool(settings.get("auto_fire", false)),
		"zone_enabled": bool(mode_def.get("zone_enabled", mode_id == "battle_royale")),
		"zone_start_radius": float(zone_config.get("start_radius", 1500.0)),
		"sim_config": sim_config,
		"weapons": converted_weapons,
		"abilities": abilities,
		"heroes": converted_heroes,
		"ai_profiles": ai_profiles,
		"zone_phases": zone_config.get("phases", []),
		"loot_table": converted_loot,
		"waves": converted_waves,
		"map_rows": map_def.get("rows", []),
	}


func build_sandbox_setup_cfg(
	hero_id: String,
	primary_weapon_id: String,
	alt_weapon_id: String,
	cosmetic_index: int,
	settings: Dictionary
) -> Dictionary:
	var cfg: Dictionary = build_match_setup_cfg(
		"battle_royale",
		hero_id,
		primary_weapon_id,
		alt_weapon_id,
		101,
		1,
		1,
		1,
		cosmetic_index,
		settings
	)
	var sc: Dictionary = (cfg["sim_config"] as Dictionary).duplicate(true)
	sc["intro_duration_ms"] = 0
	cfg["sim_config"] = sc
	cfg["bot_count"] = 3
	cfg["zone_enabled"] = false
	var sandbox_map: Dictionary = maps.get("map_proving_ground", {})
	if not sandbox_map.is_empty():
		cfg["map_rows"] = sandbox_map.get("rows", [])
	return cfg
