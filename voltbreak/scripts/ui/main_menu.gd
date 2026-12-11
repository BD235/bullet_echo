extends Control


func _ready() -> void:
	theme = ThemeFactory.make()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.color = ThemeFactory.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	center.add_child(vb)

	var title: Label = Label.new()
	title.text = "VOLTBREAK"
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", ThemeFactory.CYAN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub: Label = Label.new()
	sub.text = "Bounce. Shock. Survive 50 waves."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color("#7f93aa"))
	vb.add_child(sub)

	var p: Dictionary = SaveService.profile
	var stats: Label = Label.new()
	stats.text = "Best wave: %d    Best score: %d\nCoins: %d    Runs: %d    Wins: %d" % [int(p["best_wave"]), int(p["best_score"]), int(p["coins"]), int(p["runs"]), int(p["wins"])]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats.add_theme_color_override("font_color", ThemeFactory.GOLD)
	vb.add_child(stats)

	var play: Button = _btn("PLAY", vb)
	play.pressed.connect(func() -> void:
		AudioService.play("click")
		SceneRouter.start_run())

	var sfx: CheckButton = CheckButton.new()
	sfx.text = "Sound"
	sfx.button_pressed = SettingsService.sfx_enabled
	sfx.toggled.connect(func(on: bool) -> void: SettingsService.set_sfx(on))
	vb.add_child(sfx)
	var vib: CheckButton = CheckButton.new()
	vib.text = "Vibration"
	vib.button_pressed = SettingsService.vibration_enabled
	vib.toggled.connect(func(on: bool) -> void: SettingsService.set_vibration(on))
	vb.add_child(vib)
	var vol: HSlider = HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = SettingsService.volume
	vol.custom_minimum_size = Vector2(300, 24)
	vol.value_changed.connect(func(v: float) -> void: SettingsService.set_volume(v))
	vb.add_child(vol)

	var quit: Button = _btn("QUIT", vb)
	quit.pressed.connect(func() -> void: get_tree().quit())


func _btn(text: String, parent: Control) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 56)
	parent.add_child(b)
	return b
