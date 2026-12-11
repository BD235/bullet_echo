extends Control

@onready var coins_label: Label = $SafeMargin/Root/TopBar/CoinsBox/CoinsLabel
@onready var btn_play: Button = $SafeMargin/Root/NavRow/BtnPlay
@onready var btn_collection: Button = $SafeMargin/Root/NavRow/BtnCollection
@onready var btn_char_test: Button = $SafeMargin/Root/NavRow/BtnCharTest
@onready var btn_settings: Button = $SafeMargin/Root/NavRow/BtnSettings
@onready var btn_quit: Button = $SafeMargin/Root/NavRow/BtnQuit

@onready var deploy_panel: PanelContainer = $SafeMargin/Root/ContentArea/DeployPanel
@onready var collection_panel: PanelContainer = $SafeMargin/Root/ContentArea/CollectionPanel
@onready var settings_panel: Control = $SafeMargin/Root/ContentArea/SettingsPanel

# Deploy controls
@onready var mode_tabs: HBoxContainer = $SafeMargin/Root/ContentArea/DeployPanel/VBox/ModeRow
@onready var mode_desc_label: Label = $SafeMargin/Root/ContentArea/DeployPanel/VBox/ModeDescLabel
@onready var hero_list_box: HBoxContainer = $SafeMargin/Root/ContentArea/DeployPanel/VBox/HeroRow
@onready var hero_portrait: TextureRect = $SafeMargin/Root/ContentArea/DeployPanel/VBox/SelectedRow/Portrait
@onready var hero_stats_label: Label = $SafeMargin/Root/ContentArea/DeployPanel/VBox/SelectedRow/HeroStatsLabel
@onready var primary_opt: OptionButton = $SafeMargin/Root/ContentArea/DeployPanel/VBox/LoadoutRow/PrimaryOpt
@onready var alt_opt: OptionButton = $SafeMargin/Root/ContentArea/DeployPanel/VBox/LoadoutRow/AltOpt
@onready var btn_deploy: Button = $SafeMargin/Root/ContentArea/DeployPanel/VBox/BtnDeploy

# Collection controls
@onready var coll_heroes_box: VBoxContainer = $SafeMargin/Root/ContentArea/CollectionPanel/Scroll/VBox/HeroesList
@onready var coll_weapons_box: VBoxContainer = $SafeMargin/Root/ContentArea/CollectionPanel/Scroll/VBox/WeaponsList
@onready var coll_cosmetics_box: VBoxContainer = $SafeMargin/Root/ContentArea/CollectionPanel/Scroll/VBox/CosmeticsList

var _selected_mode: String = "battle_royale"
var _selected_hero: String = "hero_scout"
var _weapon_ids_in_opt: Array[String] = []


func _ready() -> void:
	AudioService.play_music("res://assets/audio/music/music_menu_loop.wav")
	ProgressionService.progression_updated.connect(_refresh_all)
	SettingsService.settings_changed.connect(_refresh_texts)

	btn_play.pressed.connect(func(): _show_tab("deploy"))
	btn_collection.pressed.connect(func(): _show_tab("collection"))
	btn_char_test.pressed.connect(_on_char_test_pressed)
	btn_settings.pressed.connect(func(): _show_tab("settings"))
	btn_quit.pressed.connect(func(): get_tree().quit())
	btn_deploy.pressed.connect(_on_deploy_pressed)
	primary_opt.item_selected.connect(_on_weapon_opt_changed)
	alt_opt.item_selected.connect(_on_weapon_opt_changed)

	if OS.get_name() in ["Android", "iOS", "Web"]:
		btn_quit.visible = false

	var sel := ProgressionService.get_selection()
	_selected_mode = str(sel.get("mode_id", "battle_royale"))
	_selected_hero = str(sel.get("hero_id", "hero_scout"))

	_refresh_texts()
	_refresh_all()
	_show_tab("deploy")


func _refresh_texts() -> void:
	btn_play.text = tr("BTN_PLAY")
	btn_collection.text = tr("BTN_COLLECTION")
	btn_char_test.text = tr("BTN_CHAR_TEST")
	btn_settings.text = tr("BTN_SETTINGS")
	btn_quit.text = tr("BTN_QUIT")
	btn_deploy.text = tr("BTN_START_MATCH")
	_refresh_all()


func _on_char_test_pressed() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
	SceneRouter.goto_screen("char_test")


func _show_tab(tab: String) -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	deploy_panel.visible = (tab == "deploy")
	collection_panel.visible = (tab == "collection")
	settings_panel.visible = (tab == "settings")


func _refresh_all() -> void:
	coins_label.text = str(ProgressionService.get_coins())
	_rebuild_mode_buttons()
	_rebuild_hero_buttons()
	_refresh_selected_hero_info()
	_rebuild_weapon_options()
	_rebuild_collection()


func _rebuild_mode_buttons() -> void:
	for c in mode_tabs.get_children():
		c.queue_free()
	for m in ContentDB.modes:
		var mid := str(m.get("id", ""))
		var b := Button.new()
		b.text = tr(str(m.get("title_key", mid)))
		b.toggle_mode = true
		b.button_pressed = (mid == _selected_mode)
		b.pressed.connect(func():
			AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
			_selected_mode = mid
			ProgressionService.select_mode(mid)
		)
		mode_tabs.add_child(b)
		if mid == _selected_mode:
			mode_desc_label.text = tr(str(m.get("desc_key", "")))


func _rebuild_hero_buttons() -> void:
	for c in hero_list_box.get_children():
		c.queue_free()
	for h in ContentDB.heroes:
		var hid := str(h.get("id", ""))
		var unlocked := ProgressionService.is_hero_unlocked(hid)
		var b := Button.new()
		var hname := str(h.get("display_name", hid))
		b.text = hname if unlocked else ("%s (%s)" % [hname, tr("BTN_UNLOCK")])
		b.toggle_mode = true
		b.button_pressed = (hid == _selected_hero)
		b.disabled = not unlocked
		b.pressed.connect(func():
			AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
			_selected_hero = hid
			var hdef := ContentDB.get_hero(hid)
			var p_id := str(hdef.get("primary_weapon_id", "weapon_smg_01"))
			var a_id := str(hdef.get("alternate_weapon_id", "weapon_rifle_01"))
			if not ProgressionService.is_weapon_unlocked(p_id):
				p_id = "weapon_smg_01"
			if not ProgressionService.is_weapon_unlocked(a_id):
				a_id = "weapon_rifle_01"
			ProgressionService.select_hero_and_weapons(hid, p_id, a_id)
		)
		hero_list_box.add_child(b)


func _refresh_selected_hero_info() -> void:
	var h := ContentDB.get_hero(_selected_hero)
	if h.is_empty():
		return
	var p_path := str(h.get("portrait", ""))
	if ResourceLoader.exists(p_path):
		hero_portrait.texture = load(p_path) as Texture2D
	var lvl := ProgressionService.get_hero_level(_selected_hero)
	var hp := float(h.get("base_hp", 100.0)) + float(ContentDB.sim_config.get("hero_hp_per_level", 3.0)) * float(lvl - 1)
	var ab := ContentDB.get_ability(str(h.get("ability_id", "")))
	hero_stats_label.text = "%s  [Lv.%d]  (%s)\nHP: %d  |  Armor: %d  |  Speed: %d  |  FoV: %d°\nAbility: %s — %s" % [
		str(h.get("display_name", "")),
		lvl,
		tr(str(h.get("role_key", ""))),
		int(round(hp)),
		int(round(float(h.get("armor_value", 0)))),
		int(round(float(h.get("movement_speed", 200)))),
		int(round(float(h.get("fov_degrees", 90)))),
		str(ab.get("display_name", "")),
		tr(str(ab.get("desc_key", ""))),
	]


func _rebuild_weapon_options() -> void:
	primary_opt.clear()
	alt_opt.clear()
	_weapon_ids_in_opt.clear()
	var sel := ProgressionService.get_selection()
	var sel_p := str(sel.get("primary_weapon_id", "weapon_smg_01"))
	var sel_a := str(sel.get("alternate_weapon_id", "weapon_rifle_01"))
	var p_idx := 0
	var a_idx := 0
	for w in ContentDB.weapons:
		var wid := str(w.get("id", ""))
		if not ProgressionService.is_weapon_unlocked(wid):
			continue
		var label := "%s (Lv.%d)" % [str(w.get("display_name", wid)), ProgressionService.get_weapon_level(wid)]
		var idx := _weapon_ids_in_opt.size()
		_weapon_ids_in_opt.append(wid)
		primary_opt.add_item(label, idx)
		alt_opt.add_item(label, idx)
		if wid == sel_p:
			p_idx = idx
		if wid == sel_a:
			a_idx = idx
	if not _weapon_ids_in_opt.is_empty():
		primary_opt.select(p_idx)
		alt_opt.select(a_idx)


func _on_weapon_opt_changed(_idx: int) -> void:
	if _weapon_ids_in_opt.is_empty():
		return
	var p_id := _weapon_ids_in_opt[primary_opt.selected]
	var a_id := _weapon_ids_in_opt[alt_opt.selected]
	ProgressionService.select_hero_and_weapons(_selected_hero, p_id, a_id)


func _on_deploy_pressed() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
	SceneRouter.start_match(_selected_mode, 0)


func _rebuild_collection() -> void:
	for box in [coll_heroes_box, coll_weapons_box, coll_cosmetics_box]:
		for c in box.get_children():
			c.queue_free()

	for h in ContentDB.heroes:
		var hid := str(h.get("id", ""))
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var unlocked := ProgressionService.is_hero_unlocked(hid)
		var lvl := ProgressionService.get_hero_level(hid)
		lbl.text = "%s (%s) — %s" % [
			str(h.get("display_name", hid)),
			tr(str(h.get("role_key", ""))),
			("Lv.%d" % lvl) if unlocked else ("%d coins" % int(h.get("unlock_cost", 0)))
		]
		row.add_child(lbl)
		var btn := Button.new()
		if not unlocked:
			var cost := int(h.get("unlock_cost", 0))
			btn.text = "%s (%d)" % [tr("BTN_UNLOCK"), cost]
			btn.disabled = ProgressionService.get_coins() < cost or SaveService.read_only_mode
			btn.pressed.connect(func():
				if ProgressionService.unlock_hero(hid):
					AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
				else:
					AudioService.play_ui("res://assets/audio/sfx/ui_error.wav")
			)
		else:
			var up_cost := ProgressionService.get_hero_upgrade_cost(hid)
			if up_cost < 0:
				btn.text = tr("BTN_MAXED")
				btn.disabled = true
			else:
				btn.text = "%s (+3 HP, %d)" % [tr("BTN_UPGRADE"), up_cost]
				btn.disabled = ProgressionService.get_coins() < up_cost or SaveService.read_only_mode
				btn.pressed.connect(func():
					if ProgressionService.upgrade_hero(hid):
						AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
				)
		row.add_child(btn)
		coll_heroes_box.add_child(row)

	for w in ContentDB.weapons:
		var wid := str(w.get("id", ""))
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var unlocked := ProgressionService.is_weapon_unlocked(wid)
		var lvl := ProgressionService.get_weapon_level(wid)
		lbl.text = "%s [%s] — %s" % [
			str(w.get("display_name", wid)),
			str(w.get("family", "")).to_upper(),
			("Lv.%d (+%d%% DMG)" % [lvl, (lvl - 1) * 2]) if unlocked else ("%d coins" % int(w.get("unlock_cost", 0)))
		]
		row.add_child(lbl)
		var btn := Button.new()
		if not unlocked:
			var cost := int(w.get("unlock_cost", 0))
			btn.text = "%s (%d)" % [tr("BTN_UNLOCK"), cost]
			btn.disabled = ProgressionService.get_coins() < cost or SaveService.read_only_mode
			btn.pressed.connect(func():
				if ProgressionService.unlock_weapon(wid):
					AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
			)
		else:
			var up_cost := ProgressionService.get_weapon_upgrade_cost(wid)
			if up_cost < 0:
				btn.text = tr("BTN_MAXED")
				btn.disabled = true
			else:
				btn.text = "%s (+2%% DMG, %d)" % [tr("BTN_UPGRADE"), up_cost]
				btn.disabled = ProgressionService.get_coins() < up_cost or SaveService.read_only_mode
				btn.pressed.connect(func():
					if ProgressionService.upgrade_weapon(wid):
						AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
				)
		row.add_child(btn)
		coll_weapons_box.add_child(row)

	var eq_cos := str(ProgressionService.get_selection().get("cosmetic_id", ""))
	for c in ContentDB.economy.get("cosmetics", []):
		var cid := str(c.get("id", ""))
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text = tr(str(c.get("name_key", cid)))
		row.add_child(lbl)
		var btn := Button.new()
		if not ProgressionService.is_cosmetic_unlocked(cid):
			var cost := int(c.get("cost", 400))
			btn.text = "%s (%d)" % [tr("BTN_UNLOCK"), cost]
			btn.disabled = ProgressionService.get_coins() < cost or SaveService.read_only_mode
			btn.pressed.connect(func():
				if ProgressionService.unlock_cosmetic(cid):
					ProgressionService.equip_cosmetic(cid)
					AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
			)
		elif eq_cos == cid:
			btn.text = tr("BTN_EQUIPPED")
			btn.disabled = true
		else:
			btn.text = tr("BTN_EQUIP")
			btn.pressed.connect(func():
				ProgressionService.equip_cosmetic(cid)
				AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
			)
		row.add_child(btn)
		coll_cosmetics_box.add_child(row)
