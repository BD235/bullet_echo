class_name Hud
extends Control
## In-run HUD, built in code. Reads BoardSim, emits intent signals.

signal pause_pressed
signal special_pressed
signal speed_pressed
signal perk_chosen(id: String)
signal resume_pressed
signal quit_pressed

var wave_label: Label
var score_label: Label
var coin_label: Label
var boss_bar: ProgressBar
var perk_box: VBoxContainer
var balls_label: Label
var special_btn: Button
var speed_btn: Button
var perk_overlay: Control
var perk_row: VBoxContainer
var pause_overlay: Control

var _perk_sig: String = ""


func _ready() -> void:
	theme = ThemeFactory.make()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()


func _label(text: String, size: int, col: Color, pos: Vector2, sz: Vector2, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l: Label = Label.new()
	l.text = text
	l.position = pos
	l.size = sz
	l.horizontal_alignment = align as HorizontalAlignment
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _button(text: String, pos: Vector2, sz: Vector2, size: int = 18) -> Button:
	var b: Button = Button.new()
	b.text = text
	b.position = pos
	b.size = sz
	b.add_theme_font_size_override("font_size", size)
	add_child(b)
	b.pressed.connect(func() -> void: AudioService.play("click"))
	return b


func _build() -> void:
	var top: Panel = Panel.new()
	top.position = Vector2(0, 0)
	top.size = Vector2(540, 134)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var bottom: Panel = Panel.new()
	bottom.position = Vector2(0, 806)
	bottom.size = Vector2(540, 154)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)

	var pause_btn: Button = _button("II", Vector2(12, 12), Vector2(46, 46), 20)
	pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	wave_label = _label("WAVE 1/50", 26, Color.WHITE, Vector2(120, 8), Vector2(300, 34))
	score_label = _label("SCORE: 0", 19, ThemeFactory.GOLD, Vector2(120, 42), Vector2(300, 26))
	coin_label = _label("0", 20, ThemeFactory.GOLD, Vector2(420, 14), Vector2(104, 34), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("COINS", 12, Color("#7f93aa"), Vector2(430, 2), Vector2(94, 14), HORIZONTAL_ALIGNMENT_RIGHT)
	boss_bar = ProgressBar.new()
	boss_bar.position = Vector2(60, 92)
	boss_bar.size = Vector2(380, 12)
	boss_bar.show_percentage = false
	boss_bar.max_value = 1.0
	add_child(boss_bar)
	_label("BOSS", 14, Color("#ff6a7a"), Vector2(446, 84), Vector2(70, 28))
	perk_box = VBoxContainer.new()
	perk_box.position = Vector2(12, 146)
	perk_box.add_theme_constant_override("separation", 4)
	perk_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(perk_box)

	balls_label = _label("BALLS x5", 26, Color.WHITE, Vector2(150, 812), Vector2(240, 40))
	special_btn = _button("FIRE BLAST", Vector2(60, 862), Vector2(420, 46), 17)
	special_btn.pressed.connect(func() -> void: special_pressed.emit())
	speed_btn = _button("x1", Vector2(444, 814), Vector2(84, 36), 16)
	speed_btn.pressed.connect(func() -> void: speed_pressed.emit())
	_label("Drag to aim, release to fire", 13, Color("#6f8197"), Vector2(60, 918), Vector2(420, 24))

	perk_overlay = _make_overlay("CHOOSE AN UPGRADE")
	perk_row = perk_overlay.get_meta("box")
	pause_overlay = _make_overlay("PAUSED")
	var pbox: VBoxContainer = pause_overlay.get_meta("box")
	var resume: Button = Button.new()
	resume.text = "RESUME"
	resume.custom_minimum_size = Vector2(300, 52)
	resume.pressed.connect(func() -> void: resume_pressed.emit())
	pbox.add_child(resume)
	var quit: Button = Button.new()
	quit.text = "QUIT TO MENU"
	quit.custom_minimum_size = Vector2(300, 52)
	quit.pressed.connect(func() -> void: quit_pressed.emit())
	pbox.add_child(quit)


func _make_overlay(title: String) -> Control:
	var o: Control = Control.new()
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.visible = false
	add_child(o)
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.add_child(center)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var t: Label = Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	o.set_meta("box", box)
	return o


func show_perks(sim: BoardSim) -> void:
	for c in perk_row.get_children():
		if c is Button:
			c.queue_free()
	for id: String in sim.offered_perks:
		var d: Dictionary = sim.perk_def(id)
		var lvl: int = sim.perk_level(id)
		var b: Button = Button.new()
		b.text = "%s  (Lv %d -> %d)\n%s" % [str(d["name"]), lvl, lvl + 1, str(d["desc"])]
		b.custom_minimum_size = Vector2(400, 78)
		b.add_theme_stylebox_override("normal", ThemeFactory.box(Color("#12304a"), Color(str(d["color"])), 3, 12))
		b.pressed.connect(func() -> void:
			AudioService.play("click")
			perk_chosen.emit(id))
		perk_row.add_child(b)
	perk_overlay.visible = true


func hide_perks() -> void:
	perk_overlay.visible = false


func update_from(sim: BoardSim, speed: int) -> void:
	wave_label.text = "WAVE %d/%d" % [mini(sim.wave, sim.max_waves), sim.max_waves]
	score_label.text = "SCORE: %s" % _fmt(sim.score)
	coin_label.text = "%s  (o)" % _fmt(sim.coins)
	boss_bar.value = float((sim.wave - 1) % sim.boss_every) / float(sim.boss_every)
	var in_flight: int = sim.balls_to_fire + sim.balls.size()
	balls_label.text = "BALLS x%d" % (in_flight if sim.phase == BoardSim.PHASE_FIRING else sim.balls_total)
	speed_btn.text = "x%d" % speed
	if sim.special_armed:
		special_btn.text = "SPECIAL: FIRE BLAST [ARMED]"
		special_btn.disabled = true
	elif sim.special_ready():
		special_btn.text = "SPECIAL: FIRE BLAST [READY]"
		special_btn.disabled = sim.phase != BoardSim.PHASE_AIMING
	else:
		special_btn.text = "FIRE BLAST  %d%%" % int(sim.special_ratio() * 100.0)
		special_btn.disabled = true
	_refresh_perks(sim)


func _refresh_perks(sim: BoardSim) -> void:
	var sig: String = str(sim.perks)
	if sig == _perk_sig:
		return
	_perk_sig = sig
	for c in perk_box.get_children():
		c.queue_free()
	for id: String in sim.perks.keys():
		var d: Dictionary = sim.perk_def(id)
		var lvl: int = int(sim.perks[id])
		var l: Label = Label.new()
		l.text = ("+%d Ball" % lvl) if id == "extra_ball" else ("%s x%d" % [str(d["name"]), lvl] if lvl > 1 else str(d["name"]))
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", Color(str(d["color"])))
		perk_box.add_child(l)


static func _fmt(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	var cnt: int = 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out
