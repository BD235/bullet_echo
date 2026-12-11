extends Node

signal settings_changed

const BUS_NAMES: Array[String] = ["Master", "Music", "SFX", "UI"]


func _ready() -> void:
	apply_all(false)


func _get_autoload(node_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(node_name)


func get_settings() -> Dictionary:
	var save_svc := _get_autoload("SaveService")
	if save_svc == null or not save_svc.profile.has("settings"):
		return SaveCodec.create_default_profile()["settings"]
	return save_svc.profile["settings"]


func set_setting(key: String, value: Variant, save_debounced: bool = true) -> void:
	var s := get_settings()
	s[key] = value
	apply_all(false)
	settings_changed.emit()
	if save_debounced:
		var save_svc := _get_autoload("SaveService")
		if save_svc != null:
			save_svc.save_settings_debounced()


func apply_all(_emit_signal: bool = false) -> void:
	var s := get_settings()
	_set_bus_volume("Master", float(s.get("master_volume", 1.0)))
	_set_bus_volume("Music", float(s.get("music_volume", 0.7)))
	_set_bus_volume("SFX", float(s.get("sfx_volume", 1.0)))
	_set_bus_volume("UI", float(s.get("ui_volume", 1.0)))

	var target_fps := int(s.get("target_fps", 60))
	Engine.max_fps = 30 if target_fps == 30 else 60

	var lang := str(s.get("language", "en"))
	TranslationServer.set_locale("id" if lang == "id" else "en")


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var clamped := clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))
