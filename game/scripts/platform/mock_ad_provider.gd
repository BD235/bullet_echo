class_name MockAdProvider
extends AdProvider

var available: bool = true
var simulate_complete: bool = true
var consent_ok: bool = false


func initialize(consent_granted: bool) -> void:
	consent_ok = consent_granted
	initialized.emit(available and consent_granted)


func is_rewarded_available(_placement: String) -> bool:
	return available and consent_ok


func is_interstitial_available() -> bool:
	return available and consent_ok


func show_rewarded(placement: String, token: String) -> void:
	if not is_rewarded_available(placement):
		rewarded_closed.emit(false)
		return
	if simulate_complete:
		reward_earned.emit(placement, token)
		rewarded_closed.emit(true)
	else:
		rewarded_closed.emit(false)


func show_interstitial() -> void:
	interstitial_closed.emit()
