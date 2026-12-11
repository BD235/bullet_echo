extends Node

const SFX_POOL_SIZE: int = 16
const REQUIRED_BUSES: Array[String] = ["Master", "Music", "SFX", "UI"]

var _sfx_pool: Array[AudioStreamPlayer2D] = []
var _sfx_cursor: int = 0
var _music_player: AudioStreamPlayer
var _amb_player: AudioStreamPlayer
var _ui_player: AudioStreamPlayer
var _cache: Dictionary = {}
var _current_music_path: String = ""


func _ready() -> void:
	_ensure_buses()
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer2D.new()
		p.bus = "SFX"
		p.max_distance = 1400.0
		p.attenuation = 1.4
		add_child(p)
		_sfx_pool.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Music"
	add_child(_music_player)

	_amb_player = AudioStreamPlayer.new()
	_amb_player.bus = "SFX"
	_amb_player.volume_db = -14.0
	add_child(_amb_player)

	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = "UI"
	add_child(_ui_player)


func _ensure_buses() -> void:
	for bus_name in REQUIRED_BUSES:
		if AudioServer.get_bus_index(bus_name) < 0:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _load_stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var st := load(path) as AudioStream
	if st != null:
		_cache[path] = st
	return st


func play_sfx_2d(path: String, world_pos: Vector2, pitch_jitter: float = 0.05, volume_db: float = 0.0) -> void:
	var stream := _load_stream(path)
	if stream == null:
		return
	var player := _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % SFX_POOL_SIZE
	player.global_position = world_pos
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter) if pitch_jitter > 0.0 else 1.0
	player.play()


func play_ui(path: String) -> void:
	var stream := _load_stream(path)
	if stream == null:
		return
	_ui_player.stream = stream
	_ui_player.play()


func play_music(path: String) -> void:
	if _current_music_path == path and _music_player.playing:
		return
	var stream := _load_stream(path)
	if stream == null:
		return
	_current_music_path = path
	_music_player.stream = stream
	_music_player.play()


func stop_music() -> void:
	_current_music_path = ""
	_music_player.stop()


func play_ambience(path: String) -> void:
	var stream := _load_stream(path)
	if stream == null:
		return
	if _amb_player.stream == stream and _amb_player.playing:
		return
	_amb_player.stream = stream
	_amb_player.play()


func stop_ambience() -> void:
	_amb_player.stop()
