extends Node

signal bonus_granted(amount: int)
signal ad_flow_finished(granted: bool)

var ad_provider: AdProvider = NullAdProvider.new()
var _pending_bonus: Dictionary = {}


func _ready() -> void:
	if OS.get_name() == "Android" and Engine.has_singleton("AshlineAds"):
		set_provider(AndroidAdProvider.new())
	else:
		set_provider(NullAdProvider.new())


func set_provider(provider: AdProvider) -> void:
	ad_provider = provider
	if not ad_provider.reward_earned.is_connected(_on_reward_earned):
		ad_provider.reward_earned.connect(_on_reward_earned)
	if not ad_provider.rewarded_closed.is_connected(_on_rewarded_closed):
		ad_provider.rewarded_closed.connect(_on_rewarded_closed)
	var consent := bool(SaveService.profile.get("ads", {}).get("consent_granted", false))
	ad_provider.initialize(consent)


func set_consent(granted: bool) -> void:
	if not SaveService.read_only_mode and SaveService.profile.has("ads"):
		SaveService.profile["ads"]["consent_granted"] = granted
		SaveService.save_now()
	ad_provider.initialize(granted)


func can_offer_double_coins(match_token: String) -> bool:
	return AdsPolicy.can_offer_rewarded(SaveService.profile, ContentDB.economy, ad_provider, match_token)


func request_double_coins(match_token: String, bonus_amount: int) -> void:
	if not can_offer_double_coins(match_token) or bonus_amount <= 0:
		ad_flow_finished.emit(false)
		return
	_pending_bonus[match_token] = bonus_amount
	ad_provider.show_rewarded("post_match_double", match_token)


func maybe_show_post_match_interstitial() -> void:
	if AdsPolicy.can_show_interstitial(SaveService.profile, ContentDB.economy, ad_provider):
		ad_provider.show_interstitial()


func _on_reward_earned(_placement: String, token: String) -> void:
	if not _pending_bonus.has(token):
		return
	var claimed: Array = SaveService.profile.get("ads", {}).get("claimed_match_tokens", [])
	if token in claimed:
		_pending_bonus.erase(token)
		return
	var amount := int(_pending_bonus[token])
	_pending_bonus.erase(token)
	AdsPolicy.record_rewarded_claim(SaveService.profile, token)
	ProgressionService.grant_bonus_coins(amount)
	bonus_granted.emit(amount)
	ad_flow_finished.emit(true)


func _on_rewarded_closed(completed: bool) -> void:
	if not completed:
		_pending_bonus.clear()
		ad_flow_finished.emit(false)
