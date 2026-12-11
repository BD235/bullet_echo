class_name RewardCalculator
extends RefCounted


static func calculate_match_reward(
	mode_id: String,
	result: Dictionary,
	economy: Dictionary,
	is_first_mission_clear: bool = false
) -> Dictionary:
	var r: Dictionary = economy.get("rewards", {})
	var outcome := str(result.get("outcome", "defeat"))
	var won := (outcome == "victory")

	var base_comp := int(r.get("base_completion", 50))
	var win_bonus := int(r.get("win_bonus", 100)) if won else 0

	var elims := maxi(0, int(result.get("eliminations", 0)))
	var elim_cap := maxi(0, int(r.get("elimination_cap", 10)))
	var elim_bonus := mini(elims, elim_cap) * int(r.get("per_elimination", 10))

	var surv_ms := maxi(0, int(result.get("survival_time_ms", 0)))
	var surv_minutes := int(floor(float(surv_ms) / 60000.0))
	var surv_bonus := mini(surv_minutes * int(r.get("per_survival_minute", 5)), int(r.get("survival_minute_cap", 25)))

	var waves := maxi(0, int(result.get("waves_cleared", 0))) if mode_id == "survival" else 0
	var wave_bonus := waves * int(r.get("per_wave_cleared", 15))

	var objs := maxi(0, int(result.get("objectives_completed", 0))) if mode_id == "mission" else 0
	var obj_bonus := objs * int(r.get("per_objective_completed", 30))
	var first_mission := int(r.get("first_mission_bonus", 100)) if (mode_id == "mission" and won and is_first_mission_clear) else 0

	var picked := clampi(int(result.get("coins_picked", 0)), 0, int(r.get("match_coin_pickup_cap", 50)))

	var total := base_comp + win_bonus + elim_bonus + surv_bonus + wave_bonus + obj_bonus + first_mission + picked
	return {
		"base_completion": base_comp,
		"win_bonus": win_bonus,
		"elim_bonus": elim_bonus,
		"survival_bonus": surv_bonus,
		"wave_bonus": wave_bonus,
		"objective_bonus": obj_bonus,
		"first_mission_bonus": first_mission,
		"coins_picked": picked,
		"total": total,
	}
