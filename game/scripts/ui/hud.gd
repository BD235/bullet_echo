extends Control

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var hp_bar: ProgressBar = $SafeMargin/Root/TopLeft/StatsBox/HPRow/HPBar
@onready var hp_label: Label = $SafeMargin/Root/TopLeft/StatsBox/HPRow/HPLabel
@onready var armor_bar: ProgressBar = $SafeMargin/Root/TopLeft/StatsBox/ArmorRow/ArmorBar
@onready var armor_label: Label = $SafeMargin/Root/TopLeft/StatsBox/ArmorRow/ArmorLabel
@onready var alive_label: Label = $SafeMargin/Root/TopRight/InfoBox/AliveLabel
@onready var zone_label: Label = $SafeMargin/Root/TopRight/InfoBox/ZoneLabel
@onready var mode_label: Label = $SafeMargin/Root/TopRight/InfoBox/ModeLabel
@onready var outside_banner: Label = $SafeMargin/Root/OutsideZoneBanner
@onready var intro_banner: Label = $SafeMargin/Root/IntroBanner
@onready var interact_prompt: Label = $SafeMargin/Root/InteractPrompt
@onready var weapon_name_label: Label = $SafeMargin/Root/BottomRight/WeaponPanel/VBox/WeaponName
@onready var ammo_label: Label = $SafeMargin/Root/BottomRight/WeaponPanel/VBox/AmmoLabel
@onready var reload_bar: ProgressBar = $SafeMargin/Root/BottomRight/WeaponPanel/VBox/ReloadBar
@onready var no_ammo_label: Label = $SafeMargin/Root/BottomRight/WeaponPanel/VBox/NoAmmoLabel
@onready var ability_cd_label: Label = $SafeMargin/Root/BottomRight/AbilityPanel/AbilityCDLabel
@onready var pause_btn: Button = $SafeMargin/Root/TopRight/PauseButton
@onready var sound_clue_layer: SoundClueLayer = $SoundClueLayer

@onready var touch_root: Control = $SafeMargin/Root/TouchLayer
@onready var left_joystick: AshlineVirtualJoystick = $SafeMargin/Root/TouchLayer/LeftJoystick
@onready var right_joystick: AshlineVirtualJoystick = $SafeMargin/Root/TouchLayer/RightJoystick
@onready var btn_fire: TouchActionButton = $SafeMargin/Root/TouchLayer/BtnFire
@onready var btn_reload: TouchActionButton = $SafeMargin/Root/TouchLayer/BtnReload
@onready var btn_ability: TouchActionButton = $SafeMargin/Root/TouchLayer/BtnAbility
@onready var btn_interact: TouchActionButton = $SafeMargin/Root/TouchLayer/BtnInteract
@onready var btn_swap: TouchActionButton = $SafeMargin/Root/TouchLayer/BtnSwap


func _ready() -> void:
	_apply_safe_area_and_settings()
	SettingsService.settings_changed.connect(_apply_safe_area_and_settings)
	pause_btn.pressed.connect(_on_pause_pressed)


func _apply_safe_area_and_settings() -> void:
	var safe := DisplayServer.get_display_safe_area()
	var win_size := Vector2i(get_viewport().get_visible_rect().size)
	if safe.size.x > 0 and safe.size.y > 0 and win_size.x > 0 and win_size.y > 0:
		var ml := maxi(12, safe.position.x)
		var mt := maxi(10, safe.position.y)
		var mr := maxi(12, win_size.x - (safe.position.x + safe.size.x))
		var mb := maxi(10, win_size.y - (safe.position.y + safe.size.y))
		safe_margin.add_theme_constant_override("margin_left", ml)
		safe_margin.add_theme_constant_override("margin_top", mt)
		safe_margin.add_theme_constant_override("margin_right", mr)
		safe_margin.add_theme_constant_override("margin_bottom", mb)

	var touch_avail := DisplayServer.is_touchscreen_available()
	touch_root.visible = touch_avail

	var s := SettingsService.get_settings()
	var jscale := float(s.get("joystick_scale", 1.0))
	var b_op := float(s.get("button_opacity", 0.85))
	var left_handed := bool(s.get("left_handed_layout", false))

	left_joystick.apply_control_settings(jscale, b_op)
	right_joystick.apply_control_settings(jscale, b_op)
	for b in [btn_fire, btn_reload, btn_ability, btn_interact, btn_swap]:
		b.modulate.a = b_op

	# Swap left/right joystick regions when left-handed preset is active
	if left_handed:
		left_joystick.anchor_left = 0.5; left_joystick.anchor_right = 1.0
		right_joystick.anchor_left = 0.0; right_joystick.anchor_right = 0.5
	else:
		left_joystick.anchor_left = 0.0; left_joystick.anchor_right = 0.5
		right_joystick.anchor_left = 0.5; right_joystick.anchor_right = 1.0


func update_sound_clues(clues: PackedFloat32Array, stride: int) -> void:
	if sound_clue_layer != null:
		sound_clue_layer.update_clues(clues, stride)


func update_hud_state(snap: PackedFloat32Array, proto: SimProtocol, mode_id: String) -> void:
	if not is_node_ready() or hp_bar == null:
		return
	if snap.size() <= proto.hf_coins_picked:
		return

	var hp := snap[proto.hf_hp]
	var max_hp := maxf(1.0, snap[proto.hf_max_hp])
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_label.text = "%d / %d" % [int(ceil(hp)), int(round(max_hp))]

	var armor := snap[proto.hf_armor]
	var max_armor := maxf(1.0, snap[proto.hf_max_armor])
	armor_bar.max_value = max_armor
	armor_bar.value = armor
	armor_label.text = "%d" % int(ceil(armor))

	var w_idx := int(snap[proto.hf_weapon_index])
	if w_idx >= 0 and w_idx < ContentDB.weapons.size():
		weapon_name_label.text = str(ContentDB.weapons[w_idx].get("display_name", "WEAPON"))

	var mag := int(snap[proto.hf_mag_ammo])
	var res := int(snap[proto.hf_reserve_ammo])
	ammo_label.text = "%d / %d" % [mag, res]

	var reloading := snap[proto.hf_is_reloading] > 0.5
	reload_bar.visible = reloading
	reload_bar.value = snap[proto.hf_reload_progress] * 100.0
	no_ammo_label.visible = (mag == 0 and res == 0)
	if no_ammo_label.visible:
		no_ammo_label.text = tr("HUD_NO_AMMO")

	var ab_ready := snap[proto.hf_ability_ready] > 0.5
	var ab_active := snap[proto.hf_ability_active] > 0.5
	var cd_rem := snap[proto.hf_ability_cd_remaining]
	var cd_tot := maxf(1.0, snap[proto.hf_ability_cd_total])
	if ab_active:
		ability_cd_label.text = "ACTIVE"
		btn_ability.set_cooldown_ratio(0.0)
	elif ab_ready:
		ability_cd_label.text = "[Q] READY"
		btn_ability.set_cooldown_ratio(0.0)
	else:
		ability_cd_label.text = "%.1fs" % cd_rem
		btn_ability.set_cooldown_ratio(cd_rem / cd_tot)

	var alive := int(snap[proto.hf_alive_count])
	var elims := int(snap[proto.hf_eliminations])
	alive_label.text = "%s: %d  |  %s: %d" % [tr("HUD_ALIVE"), alive, tr("HUD_ELIMS"), elims]

	var z_on := snap[proto.hf_zone_enabled] > 0.5
	zone_label.visible = z_on
	if z_on:
		var z_stage := int(snap[proto.hf_zone_stage])
		var z_time := int(ceil(snap[proto.hf_zone_time_remaining]))
		var z_key := "HUD_ZONE_SHRINK" if z_stage == 2 else "HUD_ZONE_WAIT"
		zone_label.text = "%s: %ds" % [tr(z_key), z_time]
	outside_banner.visible = snap[proto.hf_outside_zone] > 0.5
	if outside_banner.visible:
		outside_banner.text = tr("HUD_OUTSIDE_ZONE")

	if mode_id == "survival":
		mode_label.visible = true
		mode_label.text = "%s %d / %d" % [tr("HUD_WAVE"), int(snap[proto.hf_wave_current]), int(snap[proto.hf_wave_total])]
	elif mode_id == "mission":
		mode_label.visible = true
		var o_idx := int(snap[proto.hf_objective_index])
		var o_prog := int(round(snap[proto.hf_objective_progress] * 100.0))
		var obj_key := "HUD_OBJ_RELAY" if o_idx == 0 else ("HUD_OBJ_CACHE" if o_idx == 1 else "HUD_OBJ_EXTRACT")
		mode_label.text = "%s (%d%%)" % [tr(obj_key), o_prog]
	else:
		mode_label.visible = false

	var phase := int(snap[proto.hf_match_phase])
	intro_banner.visible = (phase == 0)
	if intro_banner.visible:
		intro_banner.text = tr("HUD_INTRO_PREP")

	var hint := int(snap[proto.hf_interact_hint])
	interact_prompt.visible = hint > 0
	if hint == 1:
		interact_prompt.text = tr("HUD_INTERACT_RELAY")
	elif hint == 2:
		interact_prompt.text = tr("HUD_INTERACT_DOOR")
	elif hint == 3:
		interact_prompt.text = tr("HUD_INTERACT_LOOT")
	elif hint == 4:
		interact_prompt.text = tr("HUD_INTERACT_WEAPON")
	elif hint == 5:
		interact_prompt.text = tr("HUD_INTERACT_CACHE")


func _on_pause_pressed() -> void:
	var root := get_tree().current_scene
	var mc := root.get_node_or_null("MatchController") if root != null else null
	if mc != null and mc.has_method("set_paused"):
		mc.call("set_paused", true)
