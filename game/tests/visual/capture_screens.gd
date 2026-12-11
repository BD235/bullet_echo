extends SceneTree

# Run windowed (not headless) with --rendering-driver opengl3 to capture visual verification PNGs.
var _out_dir: String = "user://visual_captures"


func _init() -> void:
	call_deferred("_capture_sequence")


func _capture_sequence() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))

	# 1. Main Menu
	var menu_ps := load("res://scenes/menus/main_menu.tscn") as PackedScene
	var menu := menu_ps.instantiate()
	root.add_child(menu)
	await _wait_frames(8)
	_save_shot("01_main_menu.png")

	# 2. Collection tab
	menu.call("_show_tab", "collection")
	await _wait_frames(5)
	_save_shot("02_collection.png")
	menu.queue_free()
	await _wait_frames(3)

	# 3. Active Match at t ~ 3.2s (past 3s intro)
	var sr := root.get_node_or_null("SceneRouter")
	sr.last_match_mode = "battle_royale"
	sr.last_match_seed = 4242
	var match_ps := load("res://scenes/match/match.tscn") as PackedScene
	var match_node := match_ps.instantiate()
	root.add_child(match_node)
	var mc := match_node.get_node("MatchController")
	# Step simulation 3.2s manually toward map center (1152, 864) so FoV cone is wide and unobstructed
	var proto: SimProtocol = mc.bridge.protocol
	for i in range(195):
		var snap: PackedFloat32Array = mc.bridge.get_actor_snapshot()
		var p_pos := Vector2(snap[proto.af_x], snap[proto.af_y]) if snap.size() >= proto.actor_stride else Vector2(1152.0, 864.0)
		var dir := (Vector2(1152.0, 864.0) - p_pos).normalized()
		if dir.length_squared() < 0.01:
			dir = Vector2.RIGHT
		mc.bridge.set_player_input(dir, dir, true, proto.btn_fire if (i == 190) else 0)
		mc.bridge.step(1.0 / 60.0)
	mc.call("_sync_presentation", 0.016)
	await _wait_frames(8)
	_save_shot("03_match_hud.png")

	# 4. Pause menu overlay
	mc.call("set_paused", true)
	await _wait_frames(5)
	_save_shot("04_pause_menu.png")

	match_node.queue_free()
	await _wait_frames(3)

	# 5. Character Sandbox ("Uji Coba Karakter") Overview (1.55x) with All Visuals (FoV cones, Bot FoV, Aim/Spread, Sound Waves)
	var sb_ps := load("res://scenes/menus/character_sandbox.tscn") as PackedScene
	var sb_node := sb_ps.instantiate()
	root.add_child(sb_node)
	sb_node.set_process(false)  # Drive deterministically for exact stride/reload framing
	sb_node.call("set_sandbox_zoom", 1.55)
	if sb_node._camera != null:
		sb_node._camera.set_zoom_target(1.55, true)
	var sb_proto: SimProtocol = sb_node.bridge.protocol
	for i in range(25):
		var a: float = float(i) * 0.08
		sb_node.bridge.set_player_input(Vector2(cos(a), sin(a)), Vector2(cos(a + 0.5), sin(a + 0.5)), true, sb_proto.btn_fire if (i == 16) else 0)
		sb_node.bridge.step(1.0 / 60.0)
	sb_node.call("_sync_presentation", 0.016)
	await _wait_frames(6)
	_save_shot("05_sandbox_overview.png")

	# 6. Close-up 3.2x HD Stride + Colliders + 2-Bone IK Skeleton + Grid + Sound Waves enabled!
	sb_node.call("enable_all_visuals")
	sb_node.call("set_sandbox_zoom", 3.2)
	if sb_node._camera != null:
		sb_node._camera.set_zoom_target(3.2, true)
	for i in range(18):
		sb_node.bridge.set_player_input(Vector2(0.95, 0.25).normalized(), Vector2(0.65, -0.75).normalized(), true, sb_proto.btn_fire if i == 17 else 0)
		sb_node.bridge.step(1.0 / 60.0)
		sb_node.call("_sync_presentation", 0.016)
	await _wait_frames(4)
	_save_shot("06_sandbox_closeup_stride.png")

	# 7. Clean Close-up 3.4x HD Tactical Reload + Tab 3 (Senjata) open
	sb_node.call("enable_clean_view")
	sb_node._tabs.current_tab = 2
	sb_node.call("set_sandbox_zoom", 3.4)
	if sb_node._camera != null:
		sb_node._camera.set_zoom_target(3.4, true)
	sb_node.bridge.debug_set_player_loadout(0, 1, 0)  # Rook AR + Default skin
	sb_node.bridge.debug_prepare_player_reload()
	sb_node.bridge.set_player_input(Vector2.ZERO, Vector2(0.85, -0.45).normalized(), true, sb_proto.btn_reload)
	sb_node.bridge.step(1.0 / 60.0)
	for _r in range(42):
		sb_node.bridge.set_player_input(Vector2.ZERO, Vector2(0.85, -0.45).normalized(), true, 0)
		sb_node.bridge.step(1.0 / 60.0)
		sb_node.call("_sync_presentation", 0.016)
	await _wait_frames(4)
	_save_shot("07_sandbox_closeup_reload.png")

	sb_node.queue_free()
	await _wait_frames(3)
	print("Visual captures saved under: ", ProjectSettings.globalize_path(_out_dir))
	quit(0)


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _save_shot(filename: String) -> void:
	var img := root.get_texture().get_image()
	if img != null:
		var path := _out_dir.path_join(filename)
		img.save_png(ProjectSettings.globalize_path(path))
		print("Captured ", path)
