class_name ThemeFactory
extends RefCounted

static var _cache: Theme = null

const BG := Color("#0a1424")
const PANEL := Color("#0f2036")
const CYAN := Color("#2fd4ff")
const GOLD := Color("#ffc23a")


static func box(bg: Color, border: Color, bw: int = 2, radius: int = 10) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


static func make() -> Theme:
	if _cache != null:
		return _cache
	var t: Theme = Theme.new()
	t.default_font_size = 18
	t.set_stylebox("normal", "Button", box(Color("#12304a"), CYAN))
	t.set_stylebox("hover", "Button", box(Color("#1a4468"), CYAN.lightened(0.3)))
	t.set_stylebox("pressed", "Button", box(Color("#0c2236"), GOLD))
	t.set_stylebox("disabled", "Button", box(Color("#101b2a"), Color("#33465c")))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color("#6f8197"))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, Color("#25507a"), 2, 14))
	t.set_stylebox("panel", "Panel", box(PANEL, Color("#1b3a5c"), 0, 0))
	t.set_stylebox("background", "ProgressBar", box(Color("#0b1626"), Color("#25507a"), 1, 6))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, GOLD, 0, 6))
	_cache = t
	return t
