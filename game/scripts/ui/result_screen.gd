extends Control

@onready var title_label: Label = $Center/Panel/VBox/TitleLabel
@onready var stats_label: Label = $Center/Panel/VBox/StatsLabel
@onready var reward_label: Label = $Center/Panel/VBox/RewardLabel
@onready var btn_double: Button = $Center/Panel/VBox/BtnRow/BtnDouble
@onready var btn_continue: Button = $Center/Panel/VBox/BtnRow/BtnContinue

var _match_token: String = ""
var _base_total: int = 0


func _ready() -> void:
	var res := SceneRouter.last_match_result
	var brk := SceneRouter.last_reward_breakdown
	var won := (str(res.get("outcome", "defeat")) == "victory")
	title_label.text = tr("RESULT_VICTORY") if won else tr("RESULT_DEFEAT")
	title_label.modulate = Color("#5fd36a") if won else Color("#ff5a3c")

	var time_sec := int(round(float(res.get("survival_time_ms", 0)) / 1000.0))
	stats_label.text = "%s: #%d   |   %s: %d   |   DMG: %d   |   Time: %ds" % [
		tr("RESULT_RANK"),
		int(res.get("rank", 1)),
		tr("HUD_ELIMS"),
		int(res.get("eliminations", 0)),
		int(round(float(res.get("damage_dealt", 0.0)))),
		time_sec,
	]

	_base_total = int(brk.get("total", 0))
	reward_label.text = "%s: +%d  (Match: %d, Win: %d, Elims: %d, Survival: %d, Picked: %d)" % [
		tr("RESULT_COINS_EARNED"),
		_base_total,
		int(brk.get("base_completion", 0)),
		int(brk.get("win_bonus", 0)),
		int(brk.get("elim_bonus", 0)),
		int(brk.get("survival_bonus", 0)),
		int(brk.get("coins_picked", 0)),
	]

	_match_token = "match_%d_%d" % [int(res.get("seed", 0)), int(res.get("survival_time_ms", 0))]
	btn_double.text = tr("BTN_DOUBLE_COINS")
	btn_double.visible = PlatformServices.can_offer_double_coins(_match_token) and _base_total > 0
	btn_double.pressed.connect(_on_double_pressed)

	btn_continue.text = tr("BTN_CONTINUE")
	btn_continue.pressed.connect(_on_continue_pressed)

	PlatformServices.ad_flow_finished.connect(_on_ad_finished)
	PlatformServices.maybe_show_post_match_interstitial()


func _on_double_pressed() -> void:
	btn_double.disabled = true
	PlatformServices.request_double_coins(_match_token, _base_total)


func _on_ad_finished(granted: bool) -> void:
	if granted:
		btn_double.visible = false
		reward_label.text += "\n+%d BONUS!" % _base_total
		AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")


func _on_continue_pressed() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	SceneRouter.goto_screen("main_menu")
