class_name RewardCalculator
extends RefCounted


static func compute(result: Dictionary, economy: Dictionary) -> Dictionary:
	var collected: int = int(result.get("coins", 0))
	var wave_bonus: int = maxi(0, int(result.get("wave", 1)) - 1) * int(economy.get("wave_bonus_per_wave", 0))
	var boss_bonus: int = int(result.get("bosses_killed", 0)) * int(economy.get("boss_clear_bonus", 0))
	var win_bonus: int = int(economy.get("win_bonus", 0)) if bool(result.get("won", false)) else 0
	return {
		"collected": collected,
		"wave_bonus": wave_bonus,
		"boss_bonus": boss_bonus,
		"win_bonus": win_bonus,
		"total": collected + wave_bonus + boss_bonus + win_bonus,
	}
