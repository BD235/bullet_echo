extends Control

var _status: Label
var _error_panel: PanelContainer
var _error_label: Label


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
	var title: Label = Label.new()
	title.text = "VOLTBREAK"
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", ThemeFactory.CYAN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	_status = Label.new()
	_status.text = "Initializing..."
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_status)
	_error_panel = PanelContainer.new()
	_error_panel.visible = false
	_error_label = Label.new()
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.custom_minimum_size = Vector2(400, 0)
	_error_panel.add_child(_error_label)
	vb.add_child(_error_panel)
	await get_tree().process_frame
	_run()


func _run() -> void:
	if not ContentDB.is_loaded:
		_error_label.text = "Content validation error:\n" + "\n".join(ContentDB.validation_errors)
		_error_panel.visible = true
		return
	SceneRouter.goto_screen("main_menu")
