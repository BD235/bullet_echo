class_name NullAdProvider
extends AdProvider


func initialize(_consent_granted: bool) -> void:
	initialized.emit(false)


func is_rewarded_available(_placement: String) -> bool:
	return false


func is_interstitial_available() -> bool:
	return false


func show_rewarded(_placement: String, _token: String) -> void:
	rewarded_closed.emit(false)


func show_interstitial() -> void:
	interstitial_closed.emit()
