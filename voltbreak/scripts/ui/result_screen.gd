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
	vb.add_theme_constant_override("separation", 14)
	center.add_child(vb)

	var r: Dictionary = SceneRouter.last_result
	var bd: Dictionary = SceneRouter.last_breakdown
	var fl: Dictionary = SceneRouter.last_flags
	var won: bool = bool(r.get("won", false))

	var title: Label = Label.new()
	title.text = "VICTORY!" if won else "GAME OVER"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", ThemeFactory.GOLD if won else Color("#ff5a6a"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var body: Label = Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.text = "Wave reached: %d\nScore: %s%s\nBlocks destroyed: %d\nBosses defeated: %d" % [
		int(r.get("wave", 0)), Hud._fmt(int(r.get("score", 0))),
		"  (NEW BEST!)" if bool(fl.get("new_best_score", false)) else "",
		int(r.get("blocks_destroyed", 0)), int(r.get("bosses_killed", 0))]
	vb.add_child(body)

	var rewards: Label = Label.new()
	rewards.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rewards.add_theme_color_override("font_color", ThemeFactory.GOLD)
	rewards.text = "Coins collected: %d\nWave bonus: %d\nBoss bonus: %d\nWin bonus: %d\nTOTAL: +%d coins" % [
		int(bd.get("collected", 0)), int(bd.get("wave_bonus", 0)), int(bd.get("boss_bonus", 0)),
		int(bd.get("win_bonus", 0)), int(bd.get("total", 0))]
	vb.add_child(rewards)

	var again: Button = Button.new()
	again.text = "PLAY AGAIN"
	again.custom_minimum_size = Vector2(300, 56)
	again.pressed.connect(func() -> void: SceneRouter.start_run())
	vb.add_child(again)
	var menu: Button = Button.new()
	menu.text = "MAIN MENU"
	menu.custom_minimum_size = Vector2(300, 56)
	menu.pressed.connect(func() -> void: SceneRouter.goto_screen("main_menu"))
	vb.add_child(menu)
