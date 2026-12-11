extends Node
## Thin wrapper over the profile's settings block.

signal changed

var volume: float = 0.8
var sfx_enabled: bool = true
var vibration_enabled: bool = true


func _ready() -> void:
	reload()


func reload() -> void:
	var s: Dictionary = SaveService.profile.get("settings", {})
	volume = float(s.get("volume", 0.8))
	sfx_enabled = bool(s.get("sfx", true))
	vibration_enabled = bool(s.get("vibration", true))
	changed.emit()


func set_volume(v: float) -> void:
	volume = clampf(v, 0.0, 1.0)
	_commit()


func set_sfx(on: bool) -> void:
	sfx_enabled = on
	_commit()


func set_vibration(on: bool) -> void:
	vibration_enabled = on
	_commit()


func _commit() -> void:
	SaveService.profile["settings"] = {"volume": volume, "sfx": sfx_enabled, "vibration": vibration_enabled}
	SaveService.save_now()
	changed.emit()


func vibrate(ms: int) -> void:
	if vibration_enabled:
		Input.vibrate_handheld(ms)
