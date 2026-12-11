extends Node2D

const MAX_SANDBOX_ACTORS: int = 10

@onready var _map_renderer: MapRenderer = $World/MapRoot
@onready var _loot_renderer: LootRenderer = $World/LootRoot
@onready var _actor_root: Node2D = $World/ActorPresentation
@onready var _proj_renderer: ProjectileRenderer = $World/ProjectileRenderer
@onready var _fx_pool: EffectPool = $World/EffectRenderer
@onready var _fov_renderer: FovRenderer = $World/FoVRenderer
@onready var _visual_overlay: SandboxVisualOverlay = $World/VisualOverlay
@onready var _camera: CameraRig = $World/Camera2D

@onready var _sound_clue_layer: Control = $UILayer/HUDRoot/SoundClueLayer
@onready var _touch_layer: Control = $UILayer/HUDRoot/TouchLayer
@onready var _left_joy: Control = $UILayer/HUDRoot/TouchLayer/LeftJoystick
@onready var _right_joy: Control = $UILayer/HUDRoot/TouchLayer/RightJoystick
@onready var _tbtn_fire: Control = $UILayer/HUDRoot/TouchLayer/BtnFire
@onready var _tbtn_reload: Control = $UILayer/HUDRoot/TouchLayer/BtnReload
@onready var _tbtn_ability: Control = $UILayer/HUDRoot/TouchLayer/BtnAbility
@onready var _tbtn_swap: Control = $UILayer/HUDRoot/TouchLayer/BtnSwap

@onready var _top_bar: PanelContainer = $UILayer/HUDRoot/TopBarPanel
@onready var _title_label: Label = $UILayer/HUDRoot/TopBarPanel/TopBarRow/TitleLabel
@onready var _btn_toggle_panel: Button = $UILayer/HUDRoot/TopBarPanel/TopBarRow/BtnTogglePanel
@onready var _btn_all_visuals: Button = $UILayer/HUDRoot/TopBarPanel/TopBarRow/BtnAllVisuals
@onready var _btn_back: Button = $UILayer/HUDRoot/TopBarPanel/TopBarRow/BtnBack

@onready var _sandbox_panel: PanelContainer = $UILayer/HUDRoot/SandboxPanel
@onready var _tabs: TabContainer = $UILayer/HUDRoot/SandboxPanel/MainVBox/Tabs
@onready var _btn_shot: Button = $UILayer/HUDRoot/SandboxPanel/MainVBox/QuickActionRow/BtnShot
@onready var _btn_reload: Button = $UILayer/HUDRoot/SandboxPanel/MainVBox/QuickActionRow/BtnReload
@onready var _btn_ability: Button = $UILayer/HUDRoot/SandboxPanel/MainVBox/QuickActionRow/BtnAbility
@onready var _btn_hit: Button = $UILayer/HUDRoot/SandboxPanel/MainVBox/QuickActionRow/BtnHit
@onready var _telemetry_label: Label = $UILayer/HUDRoot/SandboxPanel/MainVBox/TelemetryLabel
@onready var _hints_label: Label = $UILayer/HUDRoot/HintsPanel/HintsLabel

var bridge: SimulationBridge = SimulationBridge.new()
var input_collector: InputCollector = InputCollector.new()

var _actor_views: Array[ActorView] = []
var _actor_visible_by_id: Dictionary = {}
var _player_entity_id: int = 0
var _player_world_pos: Vector2 = Vector2.ZERO

# Visual state ("Vusnya")
var _zoom_level: float = 2.0
var _fov_darkness: float = 0.0
var _reveal_all_bots: bool = true
var _show_sound_clues: bool = true
var _show_touch_hud: bool = false

# Hero & Weapon tuning state
var _selected_hero_idx: int = 0
var _selected_cosmetic_idx: int = 0
var _selected_weapon_idx: int = 1
var _selected_alt_weapon_idx: int = 0
var _move_speed: float = 230.0
var _fov_deg: float = 110.0
var _vision_range: float = 600.0
var _noise_mult: float = 1.0
var _max_hp: float = 100.0
var _max_armor: float = 50.0
var _god_mode: bool = true
var _instant_ability: bool = true

var _infinite_ammo: bool = true
var _aim_assist: bool = true
var _auto_fire: bool = false
var _fire_rate_mult: float = 1.0
var _reload_speed_mult: float = 1.0
var _spread_mult: float = 1.0
var _proj_speed: float = 1600.0

# Animation & Bot Arena state
var _demo_mode: int = 0
var _demo_time: float = 0.0
var _demo_reload_cooldown: float = 0.0
var _time_scale: float = 1.0
var _rig_scale_mult: float = 1.0
var _max_twist_deg: float = 53.0
var _stride_mult: float = 1.0
var _recoil_mult: float = 1.0
var _ai_enabled: bool = false
var _bot_count: int = 3
var _ai_profile_id: String = "normal"

var _pulse_fire_timer: float = 0.0
var _pulse_reload: bool = false
var _pulse_ability: bool = false
var _suppress_callbacks: bool = false

# UI widget refs for programmatic sync
var _chk_player_fov: CheckBox
var _chk_bot_fov: CheckBox
var _chk_xray: CheckBox
var _chk_aim_spread: CheckBox
var _chk_sound_waves: CheckBox
var _chk_colliders_ik: CheckBox
var _chk_grid: CheckBox
var _chk_touch: CheckBox
var _sl_darkness: HSlider
var _sl_zoom: HSlider

var _opt_hero: OptionButton
var _opt_skin: OptionButton
var _sl_speed: HSlider
var _sl_fov_deg: HSlider
var _sl_vision: HSlider
var _sl_noise: HSlider
var _sl_hp: HSlider
var _sl_armor: HSlider
var _chk_god: CheckBox
var _chk_instant_ab: CheckBox

var _opt_weapon: OptionButton
var _opt_alt_weapon: OptionButton
var _chk_inf_ammo: CheckBox
var _chk_aim_assist: CheckBox
var _chk_auto_fire: CheckBox
var _sl_fire_rate: HSlider
var _sl_reload_spd: HSlider
var _sl_spread: HSlider
var _sl_proj_spd: HSlider

var _opt_demo: OptionButton
var _sl_time_scale: HSlider
var _sl_rig_scale: HSlider
var _sl_max_twist: HSlider
var _sl_stride: HSlider
var _sl_recoil: HSlider
var _chk_ai: CheckBox
var _sl_bot_count: HSlider
var _opt_ai_prof: OptionButton


func _ready() -> void:
	_btn_toggle_panel.pressed.connect(func():
		_sandbox_panel.visible = not _sandbox_panel.visible
		AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	)
	_btn_all_visuals.pressed.connect(enable_all_visuals)
	_btn_back.pressed.connect(_on_back_pressed)

	_btn_shot.pressed.connect(trigger_test_fire_burst)
	_btn_reload.pressed.connect(trigger_test_reload)
	_btn_ability.pressed.connect(trigger_test_ability)
	_btn_hit.pressed.connect(trigger_test_hit)

	_build_tabs()
	_load_defaults_for_hero(0, false)
	_sync_ui_from_state()
	_reset_sandbox()
	_refresh_static_labels()


func _build_tabs() -> void:
	for ch in _tabs.get_children():
		ch.queue_free()

	# === TAB 1: VISUAL / FoV ("Vusnya") ===
	var vb_vis: VBoxContainer = _make_tab_vbox("Visual")
	var row_presets: HBoxContainer = HBoxContainer.new()
	row_presets.add_theme_constant_override("separation", 6)
	var b_all: Button = Button.new()
	b_all.text = "Tampilkan Semua Visual"
	b_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_all.pressed.connect(enable_all_visuals)
	var b_clean: Button = Button.new()
	b_clean.text = "Mode Bersih"
	b_clean.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_clean.pressed.connect(enable_clean_view)
	row_presets.add_child(b_all)
	row_presets.add_child(b_clean)
	vb_vis.add_child(row_presets)

	var zoom_row: HBoxContainer = HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 6)
	for zp in [1.15, 2.2, 3.4]:
		var z_val: float = float(zp)
		var zb: Button = Button.new()
		zb.text = "%.2fx" % z_val
		zb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zb.pressed.connect(func(): set_sandbox_zoom(z_val))
		zoom_row.add_child(zb)
	vb_vis.add_child(zoom_row)

	_sl_zoom = _add_slider_row(vb_vis, "Zoom Kamera", 0.85, 4.0, 0.05, _zoom_level, "%.2fx", func(v: float):
		set_sandbox_zoom(v)
	)
	_sl_darkness = _add_slider_row(vb_vis, "Gelap FoV (Darkness)", 0.0, 0.90, 0.05, _fov_darkness, "%.0f%%", func(v: float):
		_fov_darkness = v
		if _fov_renderer != null:
			_fov_renderer.visible = v > 0.005
			_fov_renderer.set_darkness_alpha(v)
	, 100.0)

	_chk_player_fov = _add_check_row(vb_vis, "Kerucut FoV Pemain (Player FoV)", true, func(on: bool):
		if _visual_overlay != null:
			_visual_overlay.show_player_fov = on
	)
	_chk_bot_fov = _add_check_row(vb_vis, "FoV & Status AI Semua Bot", true, func(on: bool):
		if _visual_overlay != null:
			_visual_overlay.show_bot_fov = on
	)
	_chk_xray = _add_check_row(vb_vis, "X-Ray Musuh (Perlihatkan Semua)", true, func(on: bool):
		_reveal_all_bots = on
	)
	_chk_aim_spread = _add_check_row(vb_vis, "Laser Bidik, Spread & Range", true, func(on: bool):
		if _visual_overlay != null:
			_visual_overlay.show_aim_and_spread = on
	)
	_chk_sound_waves = _add_check_row(vb_vis, "Gelombang Suara & Indikator", true, func(on: bool):
		if _visual_overlay != null:
			_visual_overlay.show_sound_waves = on
		_show_sound_clues = on
		if _sound_clue_layer != null:
			_sound_clue_layer.visible = on
	)
	_chk_colliders_ik = _add_check_row(vb_vis, "Collider, Radius & Tulang 2-Bone IK", false, func(on: bool):
		if _visual_overlay != null:
			_visual_overlay.show_colliders_and_ik = on
	)
	_chk_grid = _add_check_row(vb_vis, "Grid Peta (32px Tile)", false, func(on: bool):
		if _visual_overlay != null:
			_visual_overlay.show_grid = on
	)
	_chk_touch = _add_check_row(vb_vis, "Kontrol Layar Sentuh (Touch HUD)", false, func(on: bool):
		_show_touch_hud = on
		if _touch_layer != null:
			_touch_layer.visible = on
	)

	# === TAB 2: KARAKTER ===
	var vb_char: VBoxContainer = _make_tab_vbox("Karakter")
	_opt_hero = _add_option_row(vb_char, "Hero")
	for i in range(ContentDB.heroes.size()):
		var h: Dictionary = ContentDB.heroes[i]
		var suffix: String = " [Rig 1:1]" if i == 0 else ""
		_opt_hero.add_item(str(h.get("display_name", "Hero")) + suffix, i)
	_opt_hero.item_selected.connect(func(idx: int):
		if _suppress_callbacks:
			return
		_selected_hero_idx = idx
		_load_defaults_for_hero(idx, true)
		_sync_ui_from_state()
		if bridge.sim != null:
			bridge.debug_set_player_hero(idx)
			_apply_all_tuning()
	)

	_opt_skin = _add_option_row(vb_char, "Skin / Warna")
	_opt_skin.add_item("Default", 0)
	var cosmetics: Array = ContentDB.economy.get("cosmetics", [])
	for i in range(cosmetics.size()):
		var c: Dictionary = cosmetics[i] as Dictionary
		_opt_skin.add_item(tr(str(c.get("name_key", c.get("id", "Skin")))), i + 1)
	_opt_skin.item_selected.connect(func(idx: int):
		if _suppress_callbacks:
			return
		_selected_cosmetic_idx = idx
		if bridge.sim != null:
			bridge.debug_set_player_loadout(_selected_weapon_idx, _selected_alt_weapon_idx, _selected_cosmetic_idx)
			_apply_all_tuning()
	)

	_sl_speed = _add_slider_row(vb_char, "Kecepatan Gerak", 80.0, 450.0, 5.0, _move_speed, "%.0f px/s", func(v: float):
		_move_speed = v
		_apply_all_tuning()
	)
	_sl_fov_deg = _add_slider_row(vb_char, "Sudut FoV", 30.0, 355.0, 5.0, _fov_deg, "%.0f°", func(v: float):
		_fov_deg = v
		_apply_all_tuning()
	)
	_sl_vision = _add_slider_row(vb_char, "Jarak Pandang", 150.0, 1100.0, 10.0, _vision_range, "%.0f px", func(v: float):
		_vision_range = v
		_apply_all_tuning()
	)
	_sl_noise = _add_slider_row(vb_char, "Kebisingan Langkah", 0.0, 2.5, 0.05, _noise_mult, "%.2fx", func(v: float):
		_noise_mult = v
		_apply_all_tuning()
	)
	_sl_hp = _add_slider_row(vb_char, "Max HP", 50.0, 500.0, 10.0, _max_hp, "%.0f", func(v: float):
		_max_hp = v
		_apply_all_tuning()
		if bridge.sim != null:
			bridge.debug_refill_player()
	)
	_sl_armor = _add_slider_row(vb_char, "Max Armor", 0.0, 150.0, 5.0, _max_armor, "%.0f", func(v: float):
		_max_armor = v
		_apply_all_tuning()
		if bridge.sim != null:
			bridge.debug_refill_player()
	)
	_chk_god = _add_check_row(vb_char, "Kebal / God Mode", _god_mode, func(on: bool):
		_god_mode = on
		_apply_all_tuning()
	)
	_chk_instant_ab = _add_check_row(vb_char, "Cooldown Skill Instan", _instant_ability, func(on: bool):
		_instant_ability = on
		_apply_all_tuning()
	)

	# === TAB 3: SENJATA ===
	var vb_weap: VBoxContainer = _make_tab_vbox("Senjata")
	_opt_weapon = _add_option_row(vb_weap, "Senjata Utama")
	_opt_alt_weapon = _add_option_row(vb_weap, "Senjata Cadangan")
	for i in range(ContentDB.weapons.size()):
		var w: Dictionary = ContentDB.weapons[i]
		var wname: String = str(w.get("display_name", "Weapon"))
		_opt_weapon.add_item(wname, i)
		_opt_alt_weapon.add_item(wname, i)
	_opt_weapon.item_selected.connect(func(idx: int):
		if _suppress_callbacks:
			return
		_selected_weapon_idx = idx
		if idx >= 0 and idx < ContentDB.weapons.size():
			_proj_speed = float(ContentDB.weapons[idx].get("projectile_speed", 1600.0))
			if _sl_proj_spd != null:
				_suppress_callbacks = true
				_sl_proj_spd.value = _proj_speed
				_suppress_callbacks = false
		if bridge.sim != null:
			bridge.debug_set_player_loadout(_selected_weapon_idx, _selected_alt_weapon_idx, _selected_cosmetic_idx)
			_apply_all_tuning()
	)
	_opt_alt_weapon.item_selected.connect(func(idx: int):
		if _suppress_callbacks:
			return
		_selected_alt_weapon_idx = idx
		if bridge.sim != null:
			bridge.debug_set_player_loadout(_selected_weapon_idx, _selected_alt_weapon_idx, _selected_cosmetic_idx)
			_apply_all_tuning()
	)

	_chk_inf_ammo = _add_check_row(vb_weap, "Amunisi Tak Terbatas", _infinite_ammo, func(on: bool):
		_infinite_ammo = on
		_apply_all_tuning()
	)
	_chk_aim_assist = _add_check_row(vb_weap, "Aim Assist", _aim_assist, func(on: bool):
		_aim_assist = on
		_apply_all_tuning()
	)
	_chk_auto_fire = _add_check_row(vb_weap, "Auto-Fire Assist", _auto_fire, func(on: bool):
		_auto_fire = on
		_apply_all_tuning()
	)
	_sl_fire_rate = _add_slider_row(vb_weap, "Fire Rate", 0.25, 3.0, 0.05, _fire_rate_mult, "%.2fx", func(v: float):
		_fire_rate_mult = v
		_apply_all_tuning()
	)
	_sl_reload_spd = _add_slider_row(vb_weap, "Kecepatan Reload", 0.25, 3.0, 0.05, _reload_speed_mult, "%.2fx", func(v: float):
		_reload_speed_mult = v
		_apply_all_tuning()
	)
	_sl_spread = _add_slider_row(vb_weap, "Sebaran & Recoil", 0.0, 2.5, 0.05, _spread_mult, "%.2fx", func(v: float):
		_spread_mult = v
		_apply_all_tuning()
	)
	_sl_proj_spd = _add_slider_row(vb_weap, "Kecepatan Peluru", 400.0, 3600.0, 50.0, _proj_speed, "%.0f px/s", func(v: float):
		_proj_speed = v
		_apply_all_tuning()
	)

	var b_refill: Button = Button.new()
	b_refill.text = tr("SANDBOX_BTN_REFILL")
	b_refill.pressed.connect(func():
		if bridge.sim != null:
			bridge.debug_refill_player()
			AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	)
	vb_weap.add_child(b_refill)

	# === TAB 4: ANIMASI & BOT ===
	var vb_anim: VBoxContainer = _make_tab_vbox("Anim & Bot")
	_opt_demo = _add_option_row(vb_anim, "Mode Demo")
	_opt_demo.add_item(tr("SANDBOX_DEMO_MANUAL"), 0)
	_opt_demo.add_item(tr("SANDBOX_DEMO_WALK360"), 1)
	_opt_demo.add_item(tr("SANDBOX_DEMO_SNEAK"), 2)
	_opt_demo.add_item(tr("SANDBOX_DEMO_COMBAT"), 3)
	_opt_demo.item_selected.connect(func(idx: int):
		if _suppress_callbacks:
			return
		set_demo_mode(idx)
	)

	_sl_time_scale = _add_slider_row(vb_anim, "Time Scale (Slow-Mo)", 0.10, 2.00, 0.05, _time_scale, "%.2fx", func(v: float):
		_time_scale = v
	)
	_sl_rig_scale = _add_slider_row(vb_anim, "Ukuran Karakter (Scale)", 0.70, 1.60, 0.05, _rig_scale_mult, "%.2fx", func(v: float):
		_rig_scale_mult = v
		_apply_rig_params_to_all()
	)
	_sl_max_twist = _add_slider_row(vb_anim, "Batas Puntiran Pinggul", 0.0, 75.0, 1.0, _max_twist_deg, "%.0f°", func(v: float):
		_max_twist_deg = v
		_apply_rig_params_to_all()
	)
	_sl_stride = _add_slider_row(vb_anim, "Panjang Langkah", 0.40, 1.60, 0.05, _stride_mult, "%.2fx", func(v: float):
		_stride_mult = v
		_apply_rig_params_to_all()
	)
	_sl_recoil = _add_slider_row(vb_anim, "Ayunan Recoil Tangan", 0.0, 2.5, 0.05, _recoil_mult, "%.2fx", func(v: float):
		_recoil_mult = v
		_apply_rig_params_to_all()
	)

	_chk_ai = _add_check_row(vb_anim, "Bot AI Aktif (Tempur)", _ai_enabled, func(on: bool):
		_ai_enabled = on
		if bridge.sim != null:
			bridge.debug_set_ai_enabled(on)
	)
	_sl_bot_count = _add_slider_row(vb_anim, "Jumlah Bot", 0.0, 8.0, 1.0, float(_bot_count), "%.0f bot", func(v: float):
		var new_cnt: int = int(round(v))
		if new_cnt != _bot_count:
			_bot_count = new_cnt
			_reset_sandbox()
	)
	_opt_ai_prof = _add_option_row(vb_anim, "Kesulitan AI")
	for i in range(ContentDB.ai_profiles.size()):
		var prof: Dictionary = ContentDB.ai_profiles[i]
		_opt_ai_prof.add_item(str(prof.get("id", "normal")).to_upper(), i)
	_opt_ai_prof.item_selected.connect(func(idx: int):
		if _suppress_callbacks or idx < 0 or idx >= ContentDB.ai_profiles.size():
			return
		_ai_profile_id = str(ContentDB.ai_profiles[idx].get("id", "normal"))
		_reset_sandbox()
	)

	var util_row: HBoxContainer = HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 6)
	var b_def: Button = Button.new()
	b_def.text = "Reset Setting"
	b_def.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_def.pressed.connect(reset_all_settings)
	var b_res: Button = Button.new()
	b_res.text = tr("SANDBOX_BTN_RESET")
	b_res.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_res.pressed.connect(func():
		AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
		_reset_sandbox()
	)
	util_row.add_child(b_def)
	util_row.add_child(b_res)
	vb_anim.add_child(util_row)


func _make_tab_vbox(tab_name: String) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = tab_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 7)
	scroll.add_child(vb)
	_tabs.add_child(scroll)
	return vb


func _add_slider_row(
	parent: VBoxContainer,
	title: String,
	min_v: float,
	max_v: float,
	step_v: float,
	init_v: float,
	fmt: String,
	on_changed: Callable,
	display_mult: float = 1.0
) -> HSlider:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var hdr: HBoxContainer = HBoxContainer.new()
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	var val_lbl: Label = Label.new()
	val_lbl.text = fmt % (init_v * display_mult)
	val_lbl.add_theme_color_override("font_color", Color(0.941, 0.627, 0.188, 1))
	val_lbl.add_theme_font_size_override("font_size", 12)
	hdr.add_child(lbl)
	hdr.add_child(val_lbl)

	var sl: HSlider = HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = init_v
	sl.value_changed.connect(func(v: float):
		val_lbl.text = fmt % (v * display_mult)
		if not _suppress_callbacks:
			on_changed.call(v)
	)
	box.add_child(hdr)
	box.add_child(sl)
	parent.add_child(box)
	return sl


func _add_check_row(parent: VBoxContainer, title: String, init_on: bool, on_toggled: Callable) -> CheckBox:
	var cb: CheckBox = CheckBox.new()
	cb.text = title
	cb.button_pressed = init_on
	cb.add_theme_font_size_override("font_size", 12)
	cb.toggled.connect(func(on: bool):
		if not _suppress_callbacks:
			on_toggled.call(on)
	)
	parent.add_child(cb)
	return cb


func _add_option_row(parent: VBoxContainer, title: String) -> OptionButton:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.custom_minimum_size = Vector2(96.0, 0.0)
	lbl.add_theme_font_size_override("font_size", 12)
	var opt: OptionButton = OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	row.add_child(opt)
	parent.add_child(row)
	return opt


func _load_defaults_for_hero(h_idx: int, update_weapon: bool) -> void:
	if h_idx < 0 or h_idx >= ContentDB.heroes.size():
		return
	var h: Dictionary = ContentDB.heroes[h_idx]
	_move_speed = float(h.get("movement_speed", 210.0))
	_fov_deg = float(h.get("fov_degrees", 90.0))
	_vision_range = float(h.get("vision_range", 600.0))
	_noise_mult = float(h.get("noise_multiplier", 1.0))
	_max_hp = float(h.get("base_hp", 100.0))
	_max_armor = maxf(50.0, float(h.get("armor_value", 0.0)))
	if update_weapon:
		var pw: String = str(h.get("primary_weapon_id", "weapon_smg_01"))
		var aw: String = str(h.get("alternate_weapon_id", "weapon_rifle_01"))
		_selected_weapon_idx = int(ContentDB.weapon_index_by_id.get(pw, 1))
		_selected_alt_weapon_idx = int(ContentDB.weapon_index_by_id.get(aw, 0))
		if bridge.sim != null:
			bridge.debug_set_player_loadout(_selected_weapon_idx, _selected_alt_weapon_idx, _selected_cosmetic_idx)
	if _selected_weapon_idx >= 0 and _selected_weapon_idx < ContentDB.weapons.size():
		_proj_speed = float(ContentDB.weapons[_selected_weapon_idx].get("projectile_speed", 1600.0))


func _sync_ui_from_state() -> void:
	_suppress_callbacks = true
	if _sl_zoom != null: _sl_zoom.value = _zoom_level
	if _sl_darkness != null: _sl_darkness.value = _fov_darkness
	if _visual_overlay != null:
		if _chk_player_fov != null: _chk_player_fov.button_pressed = _visual_overlay.show_player_fov
		if _chk_bot_fov != null: _chk_bot_fov.button_pressed = _visual_overlay.show_bot_fov
		if _chk_aim_spread != null: _chk_aim_spread.button_pressed = _visual_overlay.show_aim_and_spread
		if _chk_sound_waves != null: _chk_sound_waves.button_pressed = _visual_overlay.show_sound_waves
		if _chk_colliders_ik != null: _chk_colliders_ik.button_pressed = _visual_overlay.show_colliders_and_ik
		if _chk_grid != null: _chk_grid.button_pressed = _visual_overlay.show_grid
	if _chk_xray != null: _chk_xray.button_pressed = _reveal_all_bots
	if _chk_touch != null: _chk_touch.button_pressed = _show_touch_hud

	if _opt_hero != null: _opt_hero.select(_selected_hero_idx)
	if _opt_skin != null: _opt_skin.select(_selected_cosmetic_idx)
	if _sl_speed != null: _sl_speed.value = _move_speed
	if _sl_fov_deg != null: _sl_fov_deg.value = _fov_deg
	if _sl_vision != null: _sl_vision.value = _vision_range
	if _sl_noise != null: _sl_noise.value = _noise_mult
	if _sl_hp != null: _sl_hp.value = _max_hp
	if _sl_armor != null: _sl_armor.value = _max_armor
	if _chk_god != null: _chk_god.button_pressed = _god_mode
	if _chk_instant_ab != null: _chk_instant_ab.button_pressed = _instant_ability

	if _opt_weapon != null: _opt_weapon.select(_selected_weapon_idx)
	if _opt_alt_weapon != null: _opt_alt_weapon.select(_selected_alt_weapon_idx)
	if _chk_inf_ammo != null: _chk_inf_ammo.button_pressed = _infinite_ammo
	if _chk_aim_assist != null: _chk_aim_assist.button_pressed = _aim_assist
	if _chk_auto_fire != null: _chk_auto_fire.button_pressed = _auto_fire
	if _sl_fire_rate != null: _sl_fire_rate.value = _fire_rate_mult
	if _sl_reload_spd != null: _sl_reload_spd.value = _reload_speed_mult
	if _sl_spread != null: _sl_spread.value = _spread_mult
	if _sl_proj_spd != null: _sl_proj_spd.value = _proj_speed

	if _opt_demo != null: _opt_demo.select(_demo_mode)
	if _sl_time_scale != null: _sl_time_scale.value = _time_scale
	if _sl_rig_scale != null: _sl_rig_scale.value = _rig_scale_mult
	if _sl_max_twist != null: _sl_max_twist.value = _max_twist_deg
	if _sl_stride != null: _sl_stride.value = _stride_mult
	if _sl_recoil != null: _sl_recoil.value = _recoil_mult
	if _chk_ai != null: _chk_ai.button_pressed = _ai_enabled
	if _sl_bot_count != null: _sl_bot_count.value = float(_bot_count)
	if _opt_ai_prof != null:
		var p_idx: int = int(ContentDB.ai_profile_index_by_id.get(_ai_profile_id, 1))
		_opt_ai_prof.select(p_idx)
	_suppress_callbacks = false


func _refresh_static_labels() -> void:
	_title_label.text = "LAB KARAKTER"
	_btn_back.text = tr("BTN_BACK")
	_btn_shot.text = tr("SANDBOX_BTN_SHOT")
	_btn_reload.text = tr("SANDBOX_BTN_RELOAD")
	_btn_ability.text = tr("SANDBOX_BTN_ABILITY")
	_btn_hit.text = tr("SANDBOX_BTN_HIT")
	_hints_label.text = tr("SANDBOX_HINTS")


func _reset_sandbox() -> void:
	if not ContentDB.is_loaded:
		return
	if not bridge.create_native():
		push_error("[Sandbox] " + bridge.last_error)
		return

	var h_id: String = "hero_scout"
	if _selected_hero_idx >= 0 and _selected_hero_idx < ContentDB.heroes.size():
		h_id = str(ContentDB.heroes[_selected_hero_idx].get("id", "hero_scout"))
	var w_id: String = "weapon_smg_01"
	if _selected_weapon_idx >= 0 and _selected_weapon_idx < ContentDB.weapons.size():
		w_id = str(ContentDB.weapons[_selected_weapon_idx].get("id", "weapon_smg_01"))
	var alt_id: String = "weapon_rifle_01"
	if _selected_alt_weapon_idx >= 0 and _selected_alt_weapon_idx < ContentDB.weapons.size():
		alt_id = str(ContentDB.weapons[_selected_alt_weapon_idx].get("id", "weapon_rifle_01"))

	var cfg: Dictionary = ContentDB.build_sandbox_setup_cfg(
		h_id,
		w_id,
		alt_id,
		_selected_cosmetic_idx,
		SettingsService.get_settings()
	)
	cfg["bot_count"] = clampi(_bot_count, 0, 8)
	cfg["default_ai_profile"] = int(ContentDB.ai_profile_index_by_id.get(_ai_profile_id, 1))

	if not bridge.setup_match(cfg):
		push_error("[Sandbox] Setup failed: " + bridge.last_error)
		return

	bridge.debug_set_ai_enabled(_ai_enabled)
	_apply_all_tuning()

	var map_def: Dictionary = ContentDB.maps.get("map_proving_ground", {})
	if _map_renderer != null and not map_def.is_empty():
		_map_renderer.build_from_map(map_def, 101)

	var map_w: float = float(int(map_def.get("width", 36)) * int(map_def.get("cell_size", 32)))
	var map_h: float = float(int(map_def.get("height", 26)) * int(map_def.get("cell_size", 32)))
	if _camera != null:
		_camera.set_map_bounds(map_w, map_h)
		_camera.set_zoom_target(_zoom_level, true)

	if _fov_renderer != null:
		_fov_renderer.visible = _fov_darkness > 0.005
		_fov_renderer.set_darkness_alpha(_fov_darkness)

	if _fx_pool != null:
		_fx_pool.set_last_known_lifetime(2.0)

	_init_actor_pool()
	_sync_presentation(0.016)
	AudioService.play_music("res://assets/audio/music/music_menu_loop.wav")


func _init_actor_pool() -> void:
	if _actor_root == null:
		return
	for ch in _actor_root.get_children():
		ch.queue_free()
	_actor_views.clear()

	var hero_tex: Array[Texture2D] = []
	for h in ContentDB.heroes:
		hero_tex.append(load(str(h.get("body_sprite", ""))) as Texture2D)
	var weapon_tex: Array[Texture2D] = []
	for w in ContentDB.weapons:
		var view_d: Dictionary = w.get("view", {})
		weapon_tex.append(load(str(view_d.get("sprite", ""))) as Texture2D)
	var cos_tints: Array[Color] = []
	for c in ContentDB.economy.get("cosmetics", []):
		cos_tints.append(Color(str(c.get("tint", "#ffffff"))))

	var ring_p: Texture2D = load("res://assets/sprites/heroes/actor_ring_player.svg") as Texture2D
	var ring_e: Texture2D = load("res://assets/sprites/heroes/actor_ring_enemy.svg") as Texture2D
	var legs_t: Texture2D = load("res://assets/sprites/heroes/actor_legs_walk.svg") as Texture2D
	var down_t: Texture2D = load("res://assets/sprites/heroes/actor_downed.svg") as Texture2D

	for _i in range(MAX_SANDBOX_ACTORS):
		var av := ActorView.new()
		av.setup_textures(hero_tex, weapon_tex, cos_tints, ring_p, ring_e, legs_t, down_t)
		av.visible = false
		_actor_root.add_child(av)
		_actor_views.append(av)
	_apply_rig_params_to_all()


func _apply_all_tuning() -> void:
	if bridge.sim == null:
		return
	bridge.debug_apply_player_tuning(
		_move_speed,
		_fov_deg,
		_vision_range,
		_noise_mult,
		_max_hp,
		_max_armor,
		_fire_rate_mult,
		_reload_speed_mult,
		_spread_mult,
		_proj_speed,
		_aim_assist,
		_auto_fire,
		_god_mode,
		_infinite_ammo,
		_instant_ability
	)


func _apply_rig_params_to_all() -> void:
	for av in _actor_views:
		var rig: CharacterRig2D = av.get_rig()
		if rig != null:
			rig.custom_scale_mult = _rig_scale_mult
			rig.max_twist_rad = deg_to_rad(_max_twist_deg)
			rig.stride_reach_mult = _stride_mult
			rig.recoil_mult = _recoil_mult


func enable_all_visuals() -> void:
	if _visual_overlay != null:
		_visual_overlay.show_player_fov = true
		_visual_overlay.show_bot_fov = true
		_visual_overlay.show_aim_and_spread = true
		_visual_overlay.show_sound_waves = true
		_visual_overlay.show_colliders_and_ik = true
		_visual_overlay.show_grid = true
	_reveal_all_bots = true
	_show_sound_clues = true
	if _sound_clue_layer != null:
		_sound_clue_layer.visible = true
	_sync_ui_from_state()


func enable_clean_view() -> void:
	if _visual_overlay != null:
		_visual_overlay.show_player_fov = false
		_visual_overlay.show_bot_fov = false
		_visual_overlay.show_aim_and_spread = false
		_visual_overlay.show_sound_waves = false
		_visual_overlay.show_colliders_and_ik = false
		_visual_overlay.show_grid = false
	_fov_darkness = 0.0
	if _fov_renderer != null:
		_fov_renderer.visible = false
		_fov_renderer.set_darkness_alpha(0.0)
	_sync_ui_from_state()


func reset_all_settings() -> void:
	_selected_hero_idx = 0
	_selected_cosmetic_idx = 0
	_selected_weapon_idx = 1
	_selected_alt_weapon_idx = 0
	_load_defaults_for_hero(0, false)
	_god_mode = true
	_instant_ability = true
	_infinite_ammo = true
	_aim_assist = true
	_auto_fire = false
	_fire_rate_mult = 1.0
	_reload_speed_mult = 1.0
	_spread_mult = 1.0
	_demo_mode = 0
	_time_scale = 1.0
	_rig_scale_mult = 1.0
	_max_twist_deg = 53.0
	_stride_mult = 1.0
	_recoil_mult = 1.0
	_ai_enabled = false
	_bot_count = 3
	_ai_profile_id = "normal"
	_fov_darkness = 0.0
	_zoom_level = 2.0
	_reveal_all_bots = true
	_show_sound_clues = true
	_show_touch_hud = false
	if _touch_layer != null:
		_touch_layer.visible = false
	if _visual_overlay != null:
		_visual_overlay.show_player_fov = true
		_visual_overlay.show_bot_fov = true
		_visual_overlay.show_aim_and_spread = true
		_visual_overlay.show_sound_waves = true
		_visual_overlay.show_colliders_and_ik = false
		_visual_overlay.show_grid = false
	_sync_ui_from_state()
	_reset_sandbox()


func set_sandbox_zoom(z: float) -> void:
	_zoom_level = clampf(z, 0.85, 4.0)
	if _camera != null:
		_camera.set_zoom_target(_zoom_level, false)
	if _sl_zoom != null and absf(_sl_zoom.value - _zoom_level) > 0.01:
		_suppress_callbacks = true
		_sl_zoom.value = _zoom_level
		_suppress_callbacks = false


func set_demo_mode(idx: int) -> void:
	_demo_mode = clampi(idx, 0, 3)
	_demo_time = 0.0
	_demo_reload_cooldown = 0.0
	if _opt_demo != null and _opt_demo.selected != _demo_mode:
		_suppress_callbacks = true
		_opt_demo.select(_demo_mode)
		_suppress_callbacks = false


func set_fov_enabled(enabled: bool) -> void:
	_fov_darkness = 0.80 if enabled else 0.0
	if _fov_renderer != null:
		_fov_renderer.visible = enabled
		_fov_renderer.set_darkness_alpha(_fov_darkness)
	if _sl_darkness != null:
		_suppress_callbacks = true
		_sl_darkness.value = _fov_darkness
		_suppress_callbacks = false


func trigger_test_fire_burst() -> void:
	_pulse_fire_timer = 0.32


func trigger_test_reload() -> void:
	if bridge.sim == null:
		return
	bridge.debug_prepare_player_reload()
	_pulse_reload = true


func trigger_test_ability() -> void:
	if bridge.sim == null:
		return
	var hud_snap: PackedFloat32Array = bridge.get_hud_state()
	if hud_snap.size() > bridge.protocol.hf_ability_ready and hud_snap[bridge.protocol.hf_ability_ready] < 0.5:
		bridge.debug_refill_player()
	_pulse_ability = true


func trigger_test_hit() -> void:
	if bridge.sim == null:
		return
	var dir: Vector2 = Vector2.LEFT
	var pos: Vector2 = _player_world_pos - dir * 18.0
	bridge.debug_force_spawn_projectile(pos, dir * 1400.0, 6.0, 80.0)


func _on_back_pressed() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	SceneRouter.goto_screen("main_menu")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_on_back_pressed()
	elif event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_F1:
			_sandbox_panel.visible = not _sandbox_panel.visible
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_sandbox_zoom(_zoom_level + 0.25)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_sandbox_zoom(_zoom_level - 0.25)


func _process(delta: float) -> void:
	if bridge.sim == null:
		return

	var proto: SimProtocol = bridge.protocol
	var settings: Dictionary = SettingsService.get_settings()
	input_collector.collect(
		get_viewport(),
		_player_world_pos,
		_camera,
		_left_joy if _show_touch_hud else null,
		_right_joy if _show_touch_hud else null,
		_tbtn_fire if _show_touch_hud else null,
		_tbtn_reload if _show_touch_hud else null,
		_tbtn_ability if _show_touch_hud else null,
		null,
		_tbtn_swap if _show_touch_hud else null,
		proto,
		settings
	)

	var mv: Vector2 = input_collector.move_vec
	var av: Vector2 = input_collector.aim_vec
	var aim_active: bool = input_collector.aim_active
	var btns: int = input_collector.buttons

	# Guard UI panels so clicking buttons or dragging sliders never shoots
	var mouse_pos: Vector2 = get_viewport().get_mouse_position()
	var over_ui: bool = (_sandbox_panel != null and _sandbox_panel.visible and _sandbox_panel.get_global_rect().has_point(mouse_pos))
	over_ui = over_ui or (_top_bar != null and _top_bar.get_global_rect().has_point(mouse_pos))
	if over_ui:
		btns &= ~proto.btn_fire

	var eff_delta: float = delta * _time_scale
	if _demo_mode > 0:
		_demo_time += eff_delta
		match _demo_mode:
			1:
				var walk_ang: float = _demo_time * 1.45
				var aim_ang: float = _demo_time * 2.25
				mv = Vector2(cos(walk_ang), sin(walk_ang)) * 0.92
				av = Vector2(cos(aim_ang), sin(aim_ang))
				aim_active = true
			2:
				var sneak_ang: float = _demo_time * 1.1
				mv = Vector2(cos(sneak_ang), sin(sneak_ang)) * 0.40
				av = Vector2(cos(sneak_ang + 0.55), sin(sneak_ang + 0.55))
				aim_active = true
			3:
				var combat_aim: float = sin(_demo_time * 1.4) * 0.65
				mv = Vector2(cos(_demo_time * 1.6) * 0.55, sin(_demo_time * 1.6) * 0.35)
				av = Vector2(cos(combat_aim), sin(combat_aim))
				aim_active = true
				_demo_reload_cooldown += eff_delta
				if _demo_reload_cooldown < 1.2:
					btns |= proto.btn_fire
				elif _demo_reload_cooldown < 1.35:
					bridge.debug_prepare_player_reload()
					btns |= proto.btn_reload
				elif _demo_reload_cooldown > 3.5:
					_demo_reload_cooldown = 0.0

	if _pulse_fire_timer > 0.0:
		_pulse_fire_timer -= delta
		btns |= proto.btn_fire
	if _pulse_reload:
		btns |= proto.btn_reload
		_pulse_reload = false
	if _pulse_ability:
		btns |= proto.btn_ability
		_pulse_ability = false

	bridge.set_player_input(mv, av, aim_active, btns)
	bridge.step(eff_delta)
	_sync_presentation(eff_delta)


func _sync_presentation(delta: float) -> void:
	var proto: SimProtocol = bridge.protocol
	var alpha: float = bridge.get_interpolation_alpha()
	var actors: PackedFloat32Array = bridge.get_actor_snapshot()
	var count: int = mini(actors.size() / proto.actor_stride, MAX_SANDBOX_ACTORS)
	_actor_visible_by_id.clear()

	var player_view: ActorView = null
	var p_facing: float = 0.0
	var p_move_angle: float = 0.0
	var p_move_ratio: float = 0.0
	var p_reloading: bool = false
	var p_ability: bool = false
	var p_alive: bool = true

	for i in range(count):
		var base: int = i * proto.actor_stride
		var eid: int = int(actors[base + proto.af_id])
		var flags: int = int(actors[base + proto.af_flags])
		var alive: bool = (flags & proto.flag_alive) != 0
		var is_p: bool = (flags & proto.flag_is_player) != 0

		if _reveal_all_bots and alive:
			_actor_visible_by_id[eid] = true
			actors[base + proto.af_flags] = float(flags | proto.flag_visible_to_player)
		else:
			var vis: bool = (flags & proto.flag_visible_to_player) != 0
			_actor_visible_by_id[eid] = (vis or is_p)

		if is_p:
			_player_entity_id = eid
			p_alive = alive
			p_facing = actors[base + proto.af_facing]
			p_move_angle = actors[base + proto.af_move_angle]
			p_move_ratio = actors[base + proto.af_move_ratio]
			p_reloading = (flags & proto.flag_reloading) != 0
			p_ability = (flags & proto.flag_ability_active) != 0
			_player_world_pos = Vector2(
				lerpf(actors[base + proto.af_prev_x], actors[base + proto.af_x], alpha),
				lerpf(actors[base + proto.af_prev_y], actors[base + proto.af_y], alpha)
			)

		if i < _actor_views.size():
			_actor_views[i].update_from_snapshot(actors, base, proto, alpha, delta)
			if is_p:
				player_view = _actor_views[i]

	for i in range(count, _actor_views.size()):
		_actor_views[i].visible = false

	if not p_alive:
		_reset_sandbox()
		return

	if _camera != null:
		_camera.update_target(_player_world_pos, maxf(delta, 0.001))

	if _proj_renderer != null:
		_proj_renderer.update_from_snapshot(bridge.get_projectile_snapshot(), proto.projectile_stride, alpha)
	if _loot_renderer != null:
		_loot_renderer.update_from_snapshot(bridge.get_loot_snapshot(), proto.loot_stride)
	if _fov_renderer != null and _fov_darkness > 0.005:
		_fov_renderer.visible = true
		_fov_renderer.update_polygon(bridge.get_player_fov_polygon())
	elif _fov_renderer != null:
		_fov_renderer.visible = false

	if _visual_overlay != null:
		var rig: CharacterRig2D = player_view.get_rig() if player_view != null else null
		_visual_overlay.update_overlay(bridge, proto, actors, _player_world_pos, p_facing, p_move_angle, p_move_ratio, rig)

	if _sound_clue_layer != null and _show_sound_clues:
		_sound_clue_layer.call("update_clues", bridge.get_sound_clues(), proto.sound_clue_stride)

	_process_events(bridge.drain_events(), proto)
	_update_telemetry(player_view, p_move_ratio, p_reloading, p_ability, proto)


func _process_events(evs: PackedFloat32Array, proto: SimProtocol) -> void:
	if evs.is_empty():
		return
	var count: int = evs.size() / proto.event_stride
	for i in range(count):
		var b: int = i * proto.event_stride
		var et: int = int(evs[b + 0])
		var pos: Vector2 = Vector2(evs[b + 1], evs[b + 2])
		var a: float = evs[b + 3]
		var bv: float = evs[b + 4]
		var c: float = evs[b + 5]

		if et == proto.ev_shot:
			var shooter_id: int = int(bv)
			var fam: int = int(c)
			for av in _actor_views:
				if av.entity_id == shooter_id:
					av.trigger_shot(fam)
					break
			if _fx_pool != null:
				_fx_pool.spawn_muzzle(pos, a)
			if shooter_id == _player_entity_id and _camera != null:
				_camera.add_shake(1.1)
			AudioService.play_sfx_2d(_weapon_fire_sfx(fam), pos, 0.06)
		elif et == proto.ev_hit_actor:
			var victim_id: int = int(a)
			for av in _actor_views:
				if av.entity_id == victim_id:
					av.trigger_hit_flash()
					break
			if _fx_pool != null:
				_fx_pool.spawn_hit_puff(pos)
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_hit_flesh.wav", pos, 0.08)
		elif et == proto.ev_hit_wall:
			if _fx_pool != null:
				_fx_pool.spawn_spark(pos, a)
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_hit_wall.wav", pos, 0.08, -6.0)
		elif et == proto.ev_death:
			var victim_id: int = int(a)
			for av in _actor_views:
				if av.entity_id == victim_id:
					av.trigger_death()
					break
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_death.wav", pos, 0.05)
		elif et == proto.ev_reload_start and int(a) == _player_entity_id:
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_reload_start.wav", pos, 0.03)
		elif et == proto.ev_reload_end and int(a) == _player_entity_id:
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_reload_end.wav", pos, 0.03)
		elif et == proto.ev_door:
			if _map_renderer != null:
				_map_renderer.update_door_at_world(pos, bv > 0.5)
			AudioService.play_sfx_2d("res://assets/audio/sfx/sfx_door.wav", pos, 0.04)
		elif et == proto.ev_ability and int(a) == _player_entity_id:
			var sfx: String = "res://assets/audio/sfx/sfx_ability_activate.wav" if bv > 0.5 else "res://assets/audio/sfx/sfx_ability_end.wav"
			AudioService.play_ui(sfx)
		elif et == proto.ev_footstep:
			var mat: int = int(bv)
			AudioService.play_sfx_2d(_footstep_sfx(mat), pos, 0.08, -10.0)
			if _fx_pool != null and c >= 0.80:
				_fx_pool.spawn_dust(pos)


func _update_telemetry(
	player_view: ActorView,
	move_ratio: float,
	reloading: bool,
	ability_active: bool,
	proto: SimProtocol
) -> void:
	var hud_snap: PackedFloat32Array = bridge.get_hud_state()
	var w_idx: int = int(hud_snap[proto.hf_weapon_index]) if hud_snap.size() > proto.hf_weapon_index else 0
	var mag: int = int(hud_snap[proto.hf_mag_ammo]) if hud_snap.size() > proto.hf_mag_ammo else 0
	var res: int = int(hud_snap[proto.hf_reserve_ammo]) if hud_snap.size() > proto.hf_reserve_ammo else 0
	var hp: int = int(round(hud_snap[proto.hf_hp])) if hud_snap.size() > proto.hf_hp else 100
	var armor: int = int(round(hud_snap[proto.hf_armor])) if hud_snap.size() > proto.hf_armor else 0

	var w_name: String = "Weapon"
	if w_idx >= 0 and w_idx < ContentDB.weapons.size():
		w_name = str(ContentDB.weapons[w_idx].get("display_name", "Weapon"))
	if _opt_weapon != null and w_idx >= 0 and w_idx < _opt_weapon.item_count and _opt_weapon.selected != w_idx:
		_suppress_callbacks = true
		_opt_weapon.select(w_idx)
		_suppress_callbacks = false

	var state_str: String = "IDLE"
	if move_ratio > 0.7:
		state_str = "RUN / SPRINT"
	elif move_ratio > 0.05:
		state_str = "SNEAK" if move_ratio < 0.55 else "WALK"
	if reloading:
		state_str += " + RELOAD"
	if ability_active:
		state_str += " + ECHO"

	var f_deg: float = 0.0
	var m_deg: float = 0.0
	var t_deg: float = 0.0
	if player_view != null and player_view.get_rig() != null:
		var rig: CharacterRig2D = player_view.get_rig()
		f_deg = rig.last_facing_deg
		m_deg = rig.last_move_deg
		t_deg = rig.last_twist_deg

	_telemetry_label.text = "%s | Zoom %.2fx | FPS %d | HP %d AR %d\n%s [%d/%d] | Face %.0f° Move %.0f° Twist %+.1f°" % [
		state_str,
		_zoom_level,
		Engine.get_frames_per_second(),
		hp,
		armor,
		w_name,
		mag,
		res,
		f_deg,
		m_deg,
		t_deg,
	]


static func _weapon_fire_sfx(family: int) -> String:
	match family:
		1: return "res://assets/audio/sfx/sfx_fire_smg.wav"
		2: return "res://assets/audio/sfx/sfx_fire_shotgun.wav"
		3: return "res://assets/audio/sfx/sfx_fire_sniper.wav"
		4: return "res://assets/audio/sfx/sfx_fire_lmg.wav"
		_: return "res://assets/audio/sfx/sfx_fire_rifle.wav"


static func _footstep_sfx(mat: int) -> String:
	var v: String = "01" if (randi() & 1) == 0 else "02"
	match mat:
		1: return "res://assets/audio/sfx/sfx_footstep_dirt_%s.wav" % v
		3: return "res://assets/audio/sfx/sfx_footstep_metal_%s.wav" % v
		_: return "res://assets/audio/sfx/sfx_footstep_concrete_%s.wav" % v
