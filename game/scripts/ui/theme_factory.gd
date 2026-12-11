@tool
extends SceneTree

# Run once via:
# godot --headless --path game -s res://scripts/ui/theme_factory.gd


func _init() -> void:
	var dir := DirAccess.open("res://")
	if dir != null and not dir.dir_exists("assets/ui"):
		dir.make_dir_recursive("assets/ui")

	var theme := Theme.new()
	var font_reg := load("res://assets/fonts/ChakraPetch-Regular.ttf") as Font
	var font_semi := load("res://assets/fonts/ChakraPetch-SemiBold.ttf") as Font
	var font_bold := load("res://assets/fonts/ChakraPetch-Bold.ttf") as Font

	if font_reg != null:
		theme.default_font = font_reg
	theme.default_font_size = 18

	var col_text := Color("#e8e2d0")
	var col_muted := Color("#a8a395")
	var col_panel := Color("#14171acc")
	var col_panel_solid := Color("#1a1e22")
	var col_border := Color("#3a4046")
	var col_amber := Color("#f0a030")
	var col_amber_dark := Color("#9e6416")

	var panel_sb := _make_box(col_panel, col_border, 2, 6)
	panel_sb.content_margin_left = 14
	panel_sb.content_margin_right = 14
	panel_sb.content_margin_top = 10
	panel_sb.content_margin_bottom = 10
	theme.set_stylebox("panel", "PanelContainer", panel_sb)
	theme.set_stylebox("panel", "Panel", panel_sb)

	var btn_norm := _make_box(Color("#1f2429"), col_border, 2, 4)
	btn_norm.content_margin_left = 14
	btn_norm.content_margin_right = 14
	btn_norm.content_margin_top = 8
	btn_norm.content_margin_bottom = 8

	var btn_hover := _make_box(Color("#2a3138"), col_amber, 2, 4)
	btn_hover.content_margin_left = 14
	btn_hover.content_margin_right = 14
	btn_hover.content_margin_top = 8
	btn_hover.content_margin_bottom = 8

	var btn_press := _make_box(col_amber_dark, col_amber, 2, 4)
	btn_press.content_margin_left = 14
	btn_press.content_margin_right = 14
	btn_press.content_margin_top = 8
	btn_press.content_margin_bottom = 8

	var btn_dis := _make_box(Color("#15181b"), Color("#262a2e"), 1, 4)
	btn_dis.content_margin_left = 14
	btn_dis.content_margin_right = 14
	btn_dis.content_margin_top = 8
	btn_dis.content_margin_bottom = 8

	theme.set_stylebox("normal", "Button", btn_norm)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_press)
	theme.set_stylebox("focus", "Button", btn_hover)
	theme.set_stylebox("disabled", "Button", btn_dis)

	if font_semi != null:
		theme.set_font("font", "Button", font_semi)
	theme.set_color("font_color", "Button", col_text)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", col_muted)
	theme.set_font_size("font_size", "Button", 18)

	theme.set_color("font_color", "Label", col_text)
	if font_bold != null:
		theme.set_font("font", "HeaderLarge", font_bold)

	var pb_bg := _make_box(col_panel_solid, col_border, 1, 3)
	var pb_fg := _make_box(col_amber, col_amber, 0, 3)
	theme.set_stylebox("background", "ProgressBar", pb_bg)
	theme.set_stylebox("fill", "ProgressBar", pb_fg)

	var err := ResourceSaver.save(theme, "res://assets/ui/theme_ashline.tres")
	print("Saved theme_ashline.tres: ", err)

	# Also generate default_bus_layout.tres cleanly via AudioServer
	while AudioServer.bus_count > 1:
		AudioServer.remove_bus(AudioServer.bus_count - 1)
	var bus_names := ["Music", "SFX", "UI"]
	for bname in bus_names:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bname)
		AudioServer.set_bus_send(idx, "Master")
	var layout := AudioServer.generate_bus_layout()
	var bus_err := ResourceSaver.save(layout, "res://default_bus_layout.tres")
	print("Saved default_bus_layout.tres: ", bus_err)
	quit(0 if (err == OK and bus_err == OK) else 1)


static func _make_box(bg: Color, border: Color, border_w: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	return sb
