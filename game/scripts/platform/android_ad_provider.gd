class_name AndroidAdProvider
extends AdProvider

var _singleton: Object = null


func _init() -> void:
	if Engine.has_singleton("AshlineAds"):
		_singleton = Engine.get_singleton("AshlineAds")
		if _singleton.has_signal("reward_earned"):
			_singleton.connect("reward_earned", Callable(self, "_on_reward"))
		if _singleton.has_signal("rewarded_closed"):
			_singleton.connect("rewarded_closed", Callable(self, "_on_rewarded_closed"))
		if _singleton.has_signal("interstitial_closed"):
			_singleton.connect("interstitial_closed", Callable(self, "_on_interstitial_closed"))


func initialize(consent_granted: bool) -> void:
	if _singleton == null or not consent_granted:
		initialized.emit(false)
		return
	_singleton.call("initialize", consent_granted)
	initialized.emit(true)


func is_rewarded_available(placement: String) -> bool:
	if _singleton == null:
		return false
	return bool(_singleton.call("is_rewarded_available", placement))


func is_interstitial_available() -> bool:
	if _singleton == null:
		return false
	return bool(_singleton.call("is_interstitial_available"))


func show_rewarded(placement: String, token: String) -> void:
	if not is_rewarded_available(placement):
		rewarded_closed.emit(false)
		return
	_singleton.call("show_rewarded", placement, token)


func show_interstitial() -> void:
	if not is_interstitial_available():
		interstitial_closed.emit()
		return
	_singleton.call("show_interstitial")


func _on_reward(placement: String, token: String) -> void:
	reward_earned.emit(placement, token)


func _on_rewarded_closed(completed: bool) -> void:
	rewarded_closed.emit(completed)


func _on_interstitial_closed() -> void:
	interstitial_closed.emit()
