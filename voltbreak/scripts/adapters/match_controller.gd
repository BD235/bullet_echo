extends Control
## Match adapter: owns the BoardSim, steps it at a fixed rate, routes input/events.

const STEP: float = 1.0 / 120.0
const MAX_STEPS_PER_FRAME: int = 40
const BOARD_OFFSET: Vector2 = Vector2(0, 140)

var sim: BoardSim = BoardSim.new()
var view: BoardView
var input: InputCollector
var hud: Hud

var _accum: float = 0.0
var _speed: int = 1
var _paused: bool = false
var _end_timer: float = -1.0
var _finished: bool = false
var _last_phase: String = ""


func _ready() -> void:
	theme = ThemeFactory.make()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.color = ThemeFactory.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	sim.setup(SceneRouter.last_seed, ContentDB.sim_content())

	view = BoardView.new()
	view.position = BOARD_OFFSET
	view.bind(sim)
	add_child(view)

	input = InputCollector.new()
	input.position = BOARD_OFFSET
	input.size = Vector2(sim.width, sim.height)
	input.launch_local = sim.launch_pos
	input.aim_changed.connect(func(d: Vector2) -> void: view.set_aim(d))
	input.fire_requested.connect(_on_fire)
	add_child(input)

	hud = Hud.new()
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: _set_paused(true))
	hud.resume_pressed.connect(func() -> void: _set_paused(false))
	hud.quit_pressed.connect(func() -> void: SceneRouter.goto_screen("main_menu"))
	hud.special_pressed.connect(func() -> void: sim.arm_special())
	hud.speed_pressed.connect(func() -> void: _speed = _speed % 3 + 1)
	hud.perk_chosen.connect(func(id: String) -> void: sim.choose_perk(id))
	_sync_ui()


func _set_paused(p: bool) -> void:
	_paused = p
	hud.pause_overlay.visible = p


func _on_fire(dir: Vector2) -> void:
	if not _paused:
		sim.fire(dir)


func _process(delta: float) -> void:
	if _paused or _finished:
		return
	_accum += minf(delta, 0.1) * _speed
	var steps: int = 0
	while _accum >= STEP and steps < MAX_STEPS_PER_FRAME:
		sim.step(STEP)
		_accum -= STEP
		steps += 1
	if steps >= MAX_STEPS_PER_FRAME:
		_accum = 0.0
	_dispatch_events(sim.drain_events())
	_sync_ui()
	if (sim.phase == BoardSim.PHASE_WON or sim.phase == BoardSim.PHASE_LOST) and _end_timer < 0.0:
		_end_timer = 1.4
	if _end_timer >= 0.0:
		_end_timer -= delta
		if _end_timer < 0.0:
			_finish()


func _sync_ui() -> void:
	input.enabled = sim.phase == BoardSim.PHASE_AIMING and not _paused
	if sim.phase != BoardSim.PHASE_AIMING:
		view.set_aim(Vector2.ZERO)
	if sim.phase != _last_phase:
		_last_phase = sim.phase
		if sim.phase == BoardSim.PHASE_PERK:
			hud.show_perks(sim)
		else:
			hud.hide_perks()
	hud.update_from(sim, _speed)


func _dispatch_events(evts: Array) -> void:
	if evts.is_empty():
		return
	view.handle_events(evts)
	for e: Dictionary in evts:
		match str(e["t"]):
			"hit":
				AudioService.play("hit", randf_range(0.9, 1.3))
			"peg":
				AudioService.play("peg", randf_range(0.9, 1.4))
			"break":
				AudioService.play("break")
			"shock":
				AudioService.play("shock")
			"explode":
				AudioService.play("explode")
				SettingsService.vibrate(40)
			"launch":
				AudioService.play("launch", 1.0 + randf() * 0.2)
			"win":
				AudioService.play("win")
			"lose":
				AudioService.play("lose")
				SettingsService.vibrate(120)


func _finish() -> void:
	if _finished:
		return
	_finished = true
	var result: Dictionary = sim.result()
	var breakdown: Dictionary = RewardCalculator.compute(result, ContentDB.economy)
	var flags: Dictionary = SaveService.apply_run_result(result, int(breakdown["total"]))
	SceneRouter.finish_run(result, breakdown, flags)
