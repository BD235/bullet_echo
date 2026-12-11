class_name SaveCodec
extends RefCounted

const CURRENT_SCHEMA_VERSION: int = 1
const MAX_ARRAY_LEN: int = 256
const MAX_SAFE_INT: int = 999999999


static func create_default_profile(start_coins: int = 500) -> Dictionary:
	var now_iso := Time.get_datetime_string_from_system(true, true) + "Z"
	return {
		"schema_version": CURRENT_SCHEMA_VERSION,
		"save_id": "local_profile",
		"created_at_utc": now_iso,
		"updated_at_utc": now_iso,
		"wallet": {
			"coins": maxi(0, start_coins),
		},
		"selection": {
			"mode_id": "battle_royale",
			"hero_id": "hero_scout",
			"primary_weapon_id": "weapon_smg_01",
			"alternate_weapon_id": "weapon_rifle_01",
			"cosmetic_id": "",
		},
		"unlocks": {
			"hero_ids": ["hero_scout"],
			"weapon_ids": ["weapon_rifle_01", "weapon_smg_01"],
			"cosmetic_ids": [],
		},
		"hero_progress": {
			"hero_scout": {
				"level": 1,
				"upgrade_points": 0,
			},
		},
		"weapon_progress": {
			"weapon_rifle_01": {"level": 1},
			"weapon_smg_01": {"level": 1},
		},
		"statistics": {
			"matches_played": 0,
			"matches_won": 0,
			"eliminations": 0,
			"total_play_time_seconds": 0,
		},
		"missions": {
			"completed_ids": [],
		},
		"ads": {
			"consent_granted": false,
			"rewarded_day": "",
			"rewarded_count_today": 0,
			"claimed_match_tokens": [],
		},
		"settings": {
			"master_volume": 1.0,
			"music_volume": 0.7,
			"sfx_volume": 1.0,
			"ui_volume": 1.0,
			"vibration_enabled": true,
			"aim_sensitivity": 1.0,
			"joystick_scale": 1.0,
			"dead_zone": 0.15,
			"button_opacity": 0.85,
			"left_handed_layout": false,
			"aim_assist": true,
			"auto_fire": false,
			"target_fps": 60,
			"language": "en",
		},
	}


static func default_migrations() -> Dictionary:
	# Sequential v1 -> v2 -> ... registry. Empty for v1 baseline.
	return {}


static func validate_and_sanitize(
	raw: Variant,
	content: Node,
	economy: Dictionary,
	migrations: Dictionary = {}
) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {"ok": false, "status": "corrupt", "data": {}, "warnings": PackedStringArray(["Root is not Dictionary"])}

	var src: Dictionary = (raw as Dictionary).duplicate(true)
	if not src.has("schema_version") or typeof(src["schema_version"]) not in [TYPE_INT, TYPE_FLOAT]:
		return {"ok": false, "status": "corrupt", "data": {}, "warnings": PackedStringArray(["Missing schema_version"])}

	var version := int(src["schema_version"])
	if version < 1:
		return {"ok": false, "status": "corrupt", "data": {}, "warnings": PackedStringArray(["Invalid schema_version < 1"])}
	if version > CURRENT_SCHEMA_VERSION:
		return {"ok": false, "status": "future_version", "data": src, "warnings": PackedStringArray(["Future schema_version: %d" % version])}

	for req_key in ["wallet", "selection", "unlocks", "settings"]:
		if not src.has(req_key) or typeof(src[req_key]) != TYPE_DICTIONARY:
			return {"ok": false, "status": "corrupt", "data": {}, "warnings": PackedStringArray(["Missing required section: " + req_key])}

	var warnings := PackedStringArray()
	var migrated := false
	while version < CURRENT_SCHEMA_VERSION:
		if migrations.has(version):
			var fn: Callable = migrations[version]
			src = fn.call(src)
			version = int(src.get("schema_version", version + 1))
			migrated = true
		else:
			return {"ok": false, "status": "corrupt", "data": {}, "warnings": PackedStringArray(["Missing migration from v%d" % version])}

	var start_coins := int(economy.get("start_coins", 500))
	var defaults := create_default_profile(start_coins)
	var out := defaults.duplicate(true)

	# Preserve unknown optional top-level keys where feasible (DATA_SCHEMA 8)
	for k in src.keys():
		if not out.has(k):
			out[k] = src[k]

	out["schema_version"] = CURRENT_SCHEMA_VERSION
	out["save_id"] = str(src.get("save_id", defaults["save_id"]))
	out["created_at_utc"] = str(src.get("created_at_utc", defaults["created_at_utc"]))
	out["updated_at_utc"] = str(src.get("updated_at_utc", defaults["updated_at_utc"]))

	# Wallet
	var wallet_in: Dictionary = src.get("wallet", {})
	out["wallet"]["coins"] = clampi(int(wallet_in.get("coins", 0)), 0, MAX_SAFE_INT)

	# Valid ID sets from ContentDB if available
	var valid_heroes: Dictionary = {}
	var valid_weapons: Dictionary = {}
	var hero_caps: Dictionary = {}
	var weapon_caps: Dictionary = {}
	if content != null and "heroes" in content and "weapons" in content:
		for h in content.heroes:
			var hid := str(h.get("id", ""))
			valid_heroes[hid] = true
			hero_caps[hid] = int(h.get("upgrade_cap", 5))
		for w in content.weapons:
			var wid := str(w.get("id", ""))
			valid_weapons[wid] = true
			weapon_caps[wid] = int(w.get("upgrade_cap", 5))

	var valid_cosmetics: Dictionary = {}
	for c in economy.get("cosmetics", []):
		valid_cosmetics[str(c.get("id", ""))] = true

	# Unlocks
	var un_in: Dictionary = src.get("unlocks", {})
	var h_unlocks := _sanitize_id_array(un_in.get("hero_ids", []), valid_heroes, warnings)
	if h_unlocks.is_empty():
		h_unlocks.append("hero_scout")
	var w_unlocks := _sanitize_id_array(un_in.get("weapon_ids", []), valid_weapons, warnings)
	if w_unlocks.is_empty():
		w_unlocks.append("weapon_smg_01")
	var c_unlocks := _sanitize_id_array(un_in.get("cosmetic_ids", []), valid_cosmetics, warnings)
	out["unlocks"] = {
		"hero_ids": h_unlocks,
		"weapon_ids": w_unlocks,
		"cosmetic_ids": c_unlocks,
	}

	# Selection must reference unlocked valid IDs
	var sel_in: Dictionary = src.get("selection", {})
	var sel_mode := str(sel_in.get("mode_id", "battle_royale"))
	if sel_mode not in ["battle_royale", "survival", "mission"]:
		sel_mode = "battle_royale"
	var sel_hero := str(sel_in.get("hero_id", h_unlocks[0]))
	if sel_hero not in h_unlocks:
		sel_hero = h_unlocks[0]
		warnings.append("Reset invalid/locked hero selection")
	var sel_prim := str(sel_in.get("primary_weapon_id", w_unlocks[0]))
	if sel_prim not in w_unlocks:
		sel_prim = w_unlocks[0]
		warnings.append("Reset invalid/locked primary weapon selection")
	var sel_alt := str(sel_in.get("alternate_weapon_id", w_unlocks[0]))
	if sel_alt not in w_unlocks:
		sel_alt = w_unlocks[0]
	var sel_cos := str(sel_in.get("cosmetic_id", ""))
	if not sel_cos.is_empty() and sel_cos not in c_unlocks:
		sel_cos = ""
	out["selection"] = {
		"mode_id": sel_mode,
		"hero_id": sel_hero,
		"primary_weapon_id": sel_prim,
		"alternate_weapon_id": sel_alt,
		"cosmetic_id": sel_cos,
	}

	# Hero progress
	var hp_out: Dictionary = {}
	var hp_in: Dictionary = src.get("hero_progress", {}) if typeof(src.get("hero_progress", {})) == TYPE_DICTIONARY else {}
	for hid in h_unlocks:
		var entry: Dictionary = hp_in.get(hid, {}) if typeof(hp_in.get(hid, {})) == TYPE_DICTIONARY else {}
		var cap := int(hero_caps.get(hid, 5))
		hp_out[hid] = {
			"level": clampi(int(entry.get("level", 1)), 1, cap),
			"upgrade_points": clampi(int(entry.get("upgrade_points", 0)), 0, MAX_SAFE_INT),
		}
	out["hero_progress"] = hp_out

	# Weapon progress
	var wp_out: Dictionary = {}
	var wp_in: Dictionary = src.get("weapon_progress", {}) if typeof(src.get("weapon_progress", {})) == TYPE_DICTIONARY else {}
	for wid in w_unlocks:
		var entry: Dictionary = wp_in.get(wid, {}) if typeof(wp_in.get(wid, {})) == TYPE_DICTIONARY else {}
		var cap := int(weapon_caps.get(wid, 5))
		wp_out[wid] = {
			"level": clampi(int(entry.get("level", 1)), 1, cap),
		}
	out["weapon_progress"] = wp_out

	# Statistics
	var st_in: Dictionary = src.get("statistics", {}) if typeof(src.get("statistics", {})) == TYPE_DICTIONARY else {}
	out["statistics"] = {
		"matches_played": clampi(int(st_in.get("matches_played", 0)), 0, MAX_SAFE_INT),
		"matches_won": clampi(int(st_in.get("matches_won", 0)), 0, MAX_SAFE_INT),
		"eliminations": clampi(int(st_in.get("eliminations", 0)), 0, MAX_SAFE_INT),
		"total_play_time_seconds": clampi(int(st_in.get("total_play_time_seconds", 0)), 0, MAX_SAFE_INT),
	}

	# Missions
	var ms_in: Dictionary = src.get("missions", {}) if typeof(src.get("missions", {})) == TYPE_DICTIONARY else {}
	var comp_arr: Array = []
	if typeof(ms_in.get("completed_ids", [])) == TYPE_ARRAY:
		for mid in ms_in.get("completed_ids", []):
			if comp_arr.size() >= MAX_ARRAY_LEN:
				break
			var s_mid := str(mid)
			if not s_mid.is_empty() and s_mid not in comp_arr:
				comp_arr.append(s_mid)
	out["missions"] = {"completed_ids": comp_arr}

	# Ads state
	var ad_in: Dictionary = src.get("ads", {}) if typeof(src.get("ads", {})) == TYPE_DICTIONARY else {}
	var tokens_arr: Array = []
	if typeof(ad_in.get("claimed_match_tokens", [])) == TYPE_ARRAY:
		for tok in ad_in.get("claimed_match_tokens", []):
			if tokens_arr.size() >= 32:
				break
			tokens_arr.append(str(tok))
	out["ads"] = {
		"consent_granted": bool(ad_in.get("consent_granted", false)),
		"rewarded_day": str(ad_in.get("rewarded_day", "")),
		"rewarded_count_today": clampi(int(ad_in.get("rewarded_count_today", 0)), 0, 100),
		"claimed_match_tokens": tokens_arr,
	}

	# Settings
	var set_in: Dictionary = src.get("settings", {})
	var def_set: Dictionary = defaults["settings"]
	var lang := str(set_in.get("language", def_set["language"]))
	if lang not in ["en", "id"]:
		lang = "en"
	var fps := int(set_in.get("target_fps", def_set["target_fps"]))
	if fps != 30 and fps != 60:
		fps = 60
	out["settings"] = {
		"master_volume": clampf(float(set_in.get("master_volume", def_set["master_volume"])), 0.0, 1.0),
		"music_volume": clampf(float(set_in.get("music_volume", def_set["music_volume"])), 0.0, 1.0),
		"sfx_volume": clampf(float(set_in.get("sfx_volume", def_set["sfx_volume"])), 0.0, 1.0),
		"ui_volume": clampf(float(set_in.get("ui_volume", def_set["ui_volume"])), 0.0, 1.0),
		"vibration_enabled": bool(set_in.get("vibration_enabled", def_set["vibration_enabled"])),
		"aim_sensitivity": clampf(float(set_in.get("aim_sensitivity", def_set["aim_sensitivity"])), 0.5, 2.0),
		"joystick_scale": clampf(float(set_in.get("joystick_scale", def_set["joystick_scale"])), 0.8, 1.2),
		"dead_zone": clampf(float(set_in.get("dead_zone", def_set["dead_zone"])), 0.05, 0.4),
		"button_opacity": clampf(float(set_in.get("button_opacity", def_set["button_opacity"])), 0.3, 1.0),
		"left_handed_layout": bool(set_in.get("left_handed_layout", def_set["left_handed_layout"])),
		"aim_assist": bool(set_in.get("aim_assist", def_set["aim_assist"])),
		"auto_fire": bool(set_in.get("auto_fire", def_set["auto_fire"])),
		"target_fps": fps,
		"language": lang,
	}

	return {
		"ok": true,
		"status": "migrated" if migrated else "valid",
		"data": out,
		"warnings": warnings,
	}


static func _sanitize_id_array(raw: Variant, valid_set: Dictionary, warnings: PackedStringArray) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for item in raw:
		if out.size() >= MAX_ARRAY_LEN:
			warnings.append("Truncated array exceeding MAX_ARRAY_LEN")
			break
		var s := str(item)
		if s.is_empty():
			continue
		if not valid_set.is_empty() and not valid_set.has(s):
			warnings.append("Ignored unknown content id: " + s)
			continue
		if s not in out:
			out.append(s)
	return out


static func serialize(profile: Dictionary) -> String:
	return JSON.stringify(profile, "\t")


static func migrate_dictionary(raw: Dictionary, migrations: Dictionary) -> Dictionary:
	var cur := raw.duplicate(true)
	var v := int(cur.get("schema_version", 1))
	while migrations.has(v):
		var fn: Callable = migrations[v]
		cur = fn.call(cur)
		var next_v := int(cur.get("schema_version", v + 1))
		if next_v <= v:
			break
		v = next_v
	return cur
