extends Control

@onready var list_box: VBoxContainer = $Scroll/VBox


func _ready() -> void:
	_build_controls()
	SettingsService.settings_changed.connect(_rebuild_labels)


func _rebuild_labels() -> void:
	for c in list_box.get_children():
		c.queue_free()
	_build_controls()


func _build_controls() -> void:
	var s := SettingsService.get_settings()
	_add_slider("SET_MASTER_VOL", "master_volume", 0.0, 1.0, 0.05, float(s.get("master_volume", 1.0)))
	_add_slider("SET_MUSIC_VOL", "music_volume", 0.0, 1.0, 0.05, float(s.get("music_volume", 0.7)))
	_add_slider("SET_SFX_VOL", "sfx_volume", 0.0, 1.0, 0.05, float(s.get("sfx_volume", 1.0)))
	_add_slider("SET_UI_VOL", "ui_volume", 0.0, 1.0, 0.05, float(s.get("ui_volume", 1.0)))
	_add_slider("SET_AIM_SENS", "aim_sensitivity", 0.5, 2.0, 0.1, float(s.get("aim_sensitivity", 1.0)))
	_add_slider("SET_DEAD_ZONE", "dead_zone", 0.05, 0.35, 0.05, float(s.get("dead_zone", 0.15)))
	_add_slider("SET_BTN_OPACITY", "button_opacity", 0.3, 1.0, 0.05, float(s.get("button_opacity", 0.85)))

	_add_choice("SET_JOY_SCALE", "joystick_scale", [0.8, 1.0, 1.2], ["80%", "100%", "120%"], float(s.get("joystick_scale", 1.0)))
	_add_choice("SET_TARGET_FPS", "target_fps", [60, 30], ["60 FPS", "30 FPS"], int(s.get("target_fps", 60)))
	_add_choice("SET_LANGUAGE", "language", ["en", "id"], ["English", "Bahasa Indonesia"], str(s.get("language", "en")))

	_add_toggle("SET_VIBRATION", "vibration_enabled", bool(s.get("vibration_enabled", true)))
	_add_toggle("SET_LEFT_HANDED", "left_handed_layout", bool(s.get("left_handed_layout", false)))
	_add_toggle("SET_AIM_ASSIST", "aim_assist", bool(s.get("aim_assist", true)))
	_add_toggle("SET_AUTO_FIRE", "auto_fire", bool(s.get("auto_fire", false)))


func _add_slider(title_key: String, key: String, min_v: float, max_v: float, step_v: float, val: float) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = tr(title_key)
	lbl.custom_minimum_size = Vector2(220, 0)
	row.add_child(lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = val
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sl)

	var val_lbl := Label.new()
	val_lbl.text = "%.2f" % val
	val_lbl.custom_minimum_size = Vector2(56, 0)
	row.add_child(val_lbl)

	sl.value_changed.connect(func(nv: float):
		val_lbl.text = "%.2f" % nv
		SettingsService.set_setting(key, nv)
	)
	list_box.add_child(row)


func _add_toggle(title_key: String, key: String, val: bool) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = tr(title_key)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var cb := CheckButton.new()
	cb.button_pressed = val
	cb.toggled.connect(func(nv: bool):
		AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
		SettingsService.set_setting(key, nv)
	)
	row.add_child(cb)
	list_box.add_child(row)


func _add_choice(title_key: String, key: String, values: Array, labels: Array, cur: Variant) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = tr(title_key)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var opt := OptionButton.new()
	var sel_idx := 0
	for i in range(values.size()):
		opt.add_item(str(labels[i]), i)
		if str(values[i]) == str(cur):
			sel_idx = i
	opt.select(sel_idx)
	opt.item_selected.connect(func(idx: int):
		AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
		SettingsService.set_setting(key, values[idx])
	)
	row.add_child(opt)
	list_box.add_child(row)
