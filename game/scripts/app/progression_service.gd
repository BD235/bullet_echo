extends Node

signal progression_updated


func get_coins() -> int:
	return int(SaveService.profile.get("wallet", {}).get("coins", 0))


func get_selection() -> Dictionary:
	return SaveService.profile.get("selection", {})


func is_hero_unlocked(hero_id: String) -> bool:
	var list: Array = SaveService.profile.get("unlocks", {}).get("hero_ids", [])
	return hero_id in list


func is_weapon_unlocked(weapon_id: String) -> bool:
	var list: Array = SaveService.profile.get("unlocks", {}).get("weapon_ids", [])
	return weapon_id in list


func is_cosmetic_unlocked(cosmetic_id: String) -> bool:
	if cosmetic_id.is_empty():
		return true
	var list: Array = SaveService.profile.get("unlocks", {}).get("cosmetic_ids", [])
	return cosmetic_id in list


func get_hero_level(hero_id: String) -> int:
	var prog: Dictionary = SaveService.profile.get("hero_progress", {}).get(hero_id, {})
	return int(prog.get("level", 1))


func get_weapon_level(weapon_id: String) -> int:
	var prog: Dictionary = SaveService.profile.get("weapon_progress", {}).get(weapon_id, {})
	return int(prog.get("level", 1))


func get_hero_upgrade_cost(hero_id: String) -> int:
	var hero := ContentDB.get_hero(hero_id)
	if hero.is_empty():
		return -1
	var lvl := get_hero_level(hero_id)
	var cap := int(hero.get("upgrade_cap", 5))
	if lvl >= cap:
		return -1
	var costs: Array = ContentDB.economy.get("hero_upgrade_costs", [300, 600, 1000, 1500])
	var idx := lvl - 1
	if idx < 0 or idx >= costs.size():
		return -1
	return int(costs[idx])


func get_weapon_upgrade_cost(weapon_id: String) -> int:
	var weapon := ContentDB.get_weapon(weapon_id)
	if weapon.is_empty():
		return -1
	var lvl := get_weapon_level(weapon_id)
	var cap := int(weapon.get("upgrade_cap", 5))
	if lvl >= cap:
		return -1
	var costs: Array = ContentDB.economy.get("weapon_upgrade_costs", [200, 400, 700, 1100])
	var idx := lvl - 1
	if idx < 0 or idx >= costs.size():
		return -1
	return int(costs[idx])


func unlock_hero(hero_id: String) -> bool:
	if SaveService.read_only_mode or is_hero_unlocked(hero_id):
		return false
	var hero := ContentDB.get_hero(hero_id)
	if hero.is_empty():
		return false
	var cost := int(hero.get("unlock_cost", 0))
	if cost < 0 or get_coins() < cost:
		return false
	SaveService.profile["wallet"]["coins"] = get_coins() - cost
	SaveService.profile["unlocks"]["hero_ids"].append(hero_id)
	SaveService.profile["hero_progress"][hero_id] = {"level": 1, "upgrade_points": 0}
	SaveService.save_now()
	progression_updated.emit()
	return true


func unlock_weapon(weapon_id: String) -> bool:
	if SaveService.read_only_mode or is_weapon_unlocked(weapon_id):
		return false
	var w := ContentDB.get_weapon(weapon_id)
	if w.is_empty():
		return false
	var cost := int(w.get("unlock_cost", 0))
	if cost < 0 or get_coins() < cost:
		return false
	SaveService.profile["wallet"]["coins"] = get_coins() - cost
	SaveService.profile["unlocks"]["weapon_ids"].append(weapon_id)
	SaveService.profile["weapon_progress"][weapon_id] = {"level": 1}
	SaveService.save_now()
	progression_updated.emit()
	return true


func upgrade_hero(hero_id: String) -> bool:
	if SaveService.read_only_mode or not is_hero_unlocked(hero_id):
		return false
	var cost := get_hero_upgrade_cost(hero_id)
	if cost < 0 or get_coins() < cost:
		return false
	SaveService.profile["wallet"]["coins"] = get_coins() - cost
	var cur := get_hero_level(hero_id)
	SaveService.profile["hero_progress"][hero_id] = {"level": cur + 1, "upgrade_points": 0}
	SaveService.save_now()
	progression_updated.emit()
	return true


func upgrade_weapon(weapon_id: String) -> bool:
	if SaveService.read_only_mode or not is_weapon_unlocked(weapon_id):
		return false
	var cost := get_weapon_upgrade_cost(weapon_id)
	if cost < 0 or get_coins() < cost:
		return false
	SaveService.profile["wallet"]["coins"] = get_coins() - cost
	var cur := get_weapon_level(weapon_id)
	SaveService.profile["weapon_progress"][weapon_id] = {"level": cur + 1}
	SaveService.save_now()
	progression_updated.emit()
	return true


func unlock_cosmetic(cosmetic_id: String) -> bool:
	if SaveService.read_only_mode or is_cosmetic_unlocked(cosmetic_id):
		return false
	var cos_def := _find_cosmetic(cosmetic_id)
	if cos_def.is_empty():
		return false
	var cost := int(cos_def.get("cost", 400))
	if get_coins() < cost:
		return false
	SaveService.profile["wallet"]["coins"] = get_coins() - cost
	SaveService.profile["unlocks"]["cosmetic_ids"].append(cosmetic_id)
	SaveService.save_now()
	progression_updated.emit()
	return true


func equip_cosmetic(cosmetic_id: String) -> bool:
	if not is_cosmetic_unlocked(cosmetic_id):
		return false
	SaveService.profile["selection"]["cosmetic_id"] = cosmetic_id
	SaveService.save_now()
	progression_updated.emit()
	return true


func get_cosmetic_index(cosmetic_id: String) -> int:
	if cosmetic_id.is_empty():
		return 0
	var list: Array = ContentDB.economy.get("cosmetics", [])
	for i in range(list.size()):
		if str(list[i].get("id", "")) == cosmetic_id:
			return i + 1
	return 0


func select_mode(mode_id: String) -> void:
	if ContentDB.get_mode(mode_id).is_empty():
		return
	SaveService.profile["selection"]["mode_id"] = mode_id
	SaveService.save_now()
	progression_updated.emit()


func select_hero_and_weapons(hero_id: String, primary_id: String, alt_id: String) -> bool:
	if not is_hero_unlocked(hero_id) or not is_weapon_unlocked(primary_id) or not is_weapon_unlocked(alt_id):
		return false
	SaveService.profile["selection"]["hero_id"] = hero_id
	SaveService.profile["selection"]["primary_weapon_id"] = primary_id
	SaveService.profile["selection"]["alternate_weapon_id"] = alt_id
	SaveService.save_now()
	progression_updated.emit()
	return true


func apply_match_result(mode_id: String, result: Dictionary) -> Dictionary:
	var completed_missions: Array = SaveService.profile["missions"]["completed_ids"]
	var mission_id := "mission_relay_01"
	var first_clear := (mode_id == "mission" and str(result.get("outcome", "")) == "victory" and mission_id not in completed_missions)

	var breakdown := RewardCalculator.calculate_match_reward(mode_id, result, ContentDB.economy, first_clear)
	var earned := int(breakdown["total"])

	if not SaveService.read_only_mode:
		SaveService.profile["wallet"]["coins"] = get_coins() + earned
		var st: Dictionary = SaveService.profile["statistics"]
		st["matches_played"] = int(st.get("matches_played", 0)) + 1
		if str(result.get("outcome", "")) == "victory":
			st["matches_won"] = int(st.get("matches_won", 0)) + 1
		st["eliminations"] = int(st.get("eliminations", 0)) + maxi(0, int(result.get("eliminations", 0)))
		st["total_play_time_seconds"] = int(st.get("total_play_time_seconds", 0)) + int(round(float(result.get("survival_time_ms", 0)) / 1000.0))
		if first_clear:
			completed_missions.append(mission_id)
		SaveService.save_now()
		progression_updated.emit()

	return breakdown


func grant_bonus_coins(amount: int) -> void:
	if SaveService.read_only_mode or amount <= 0:
		return
	SaveService.profile["wallet"]["coins"] = get_coins() + amount
	SaveService.save_now()
	progression_updated.emit()


func _find_cosmetic(cosmetic_id: String) -> Dictionary:
	for c in ContentDB.economy.get("cosmetics", []):
		if str(c.get("id", "")) == cosmetic_id:
			return c
	return {}
