extends Control

@onready var status_label: Label = $Center/VBox/StatusLabel
@onready var error_panel: PanelContainer = $ErrorDialog
@onready var error_label: Label = $ErrorDialog/VBox/ErrorLabel
@onready var error_btn: Button = $ErrorDialog/VBox/BtnContinue


func _ready() -> void:
	error_panel.visible = false
	error_btn.pressed.connect(_on_continue_pressed)
	call_deferred("_run_boot_checks")


func _run_boot_checks() -> void:
	if not SceneRouter.pending_error_message.is_empty():
		var msg := SceneRouter.pending_error_message
		SceneRouter.pending_error_message = ""
		_show_error(msg, false)
		return

	if not ClassDB.class_exists("AshlineSimulation"):
		_show_error("Native GDExtension library (AshlineSimulation) failed to load. Rebuild via tools/build_native.ps1.", false)
		return

	if not ContentDB.is_loaded:
		_show_error("Content validation error:\n" + "\n".join(ContentDB.validation_errors), false)
		return

	if not SaveService.last_notice_key.is_empty():
		_show_error(tr(SaveService.last_notice_key), true)
		return

	status_label.text = tr("HUD_INTRO_PREP")
	SceneRouter.goto_screen("main_menu")


func _show_error(msg: String, allow_continue: bool) -> void:
	error_label.text = msg
	error_btn.visible = allow_continue
	error_panel.visible = true


func _on_continue_pressed() -> void:
	AudioService.play_ui("res://assets/audio/sfx/ui_click.wav")
	SceneRouter.goto_screen("main_menu")
