extends Control

@onready var btn_resume: Button = $Panel/VBox/BtnResume
@onready var btn_restart: Button = $Panel/VBox/BtnRestart
@onready var btn_menu: Button = $Panel/VBox/BtnMenu


func _ready() -> void:
	btn_resume.text = tr("BTN_RESUME")
	btn_restart.text = tr("BTN_RESTART")
	btn_menu.text = tr("BTN_MAIN_MENU")
	btn_resume.pressed.connect(_on_resume)
	btn_restart.pressed.connect(_on_restart)
	btn_menu.pressed.connect(_on_menu)


func _get_mc() -> Node:
	var root := get_tree().current_scene
	return root.get_node_or_null("MatchController") if root != null else null


func _on_resume() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	var mc := _get_mc()
	if mc != null:
		mc.call("set_paused", false)


func _on_restart() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_confirm.wav")
	var mc := _get_mc()
	if mc != null:
		mc.call("restart_match")


func _on_menu() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	var mc := _get_mc()
	if mc != null:
		mc.call("quit_to_menu")
