class_name AdsPolicy
extends RefCounted


static func today_key() -> String:
	var d := Time.get_date_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])]


static func can_offer_rewarded(profile: Dictionary, economy: Dictionary, provider: AdProvider, match_token: String) -> bool:
	if provider == null or not provider.is_rewarded_available("post_match_double"):
		return false
	var ads: Dictionary = profile.get("ads", {})
	if not bool(ads.get("consent_granted", false)):
		return false
	var claimed: Array = ads.get("claimed_match_tokens", [])
	if match_token in claimed:
		return false
	var cap := int(economy.get("ads", {}).get("rewarded_ad_daily_cap", 5))
	var day := str(ads.get("rewarded_day", ""))
	var count := int(ads.get("rewarded_count_today", 0)) if day == today_key() else 0
	return count < cap


static func can_show_interstitial(profile: Dictionary, economy: Dictionary, provider: AdProvider) -> bool:
	if provider == null or not provider.is_interstitial_available():
		return false
	var ads: Dictionary = profile.get("ads", {})
	if not bool(ads.get("consent_granted", false)):
		return false
	var stats: Dictionary = profile.get("statistics", {})
	var matches_played := int(stats.get("matches_played", 0))
	var ads_cfg: Dictionary = economy.get("ads", {})
	if bool(ads_cfg.get("never_on_first_launch", true)) and matches_played <= 1:
		return false
	var every_n := maxi(1, int(ads_cfg.get("interstitial_every_n_matches", 3)))
	return matches_played > 0 and (matches_played % every_n) == 0


static func record_rewarded_claim(profile: Dictionary, match_token: String) -> void:
	var ads: Dictionary = profile.get("ads", {})
	var today := today_key()
	if str(ads.get("rewarded_day", "")) != today:
		ads["rewarded_day"] = today
		ads["rewarded_count_today"] = 0
	ads["rewarded_count_today"] = int(ads.get("rewarded_count_today", 0)) + 1
	var claimed: Array = ads.get("claimed_match_tokens", [])
	if match_token not in claimed:
		claimed.append(match_token)
		if claimed.size() > 32:
			claimed.pop_front()
	ads["claimed_match_tokens"] = claimed
