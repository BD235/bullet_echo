extends Node
## Procedurally synthesised SFX (no audio assets required).

const RATE: int = 22050
const POOL: int = 8

var _sounds: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _last_play: Dictionary = {}
var _next: int = 0


func _ready() -> void:
	for i in range(POOL):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_sounds["hit"] = _tone(520.0, 0.05, 0.0, 0.35)
	_sounds["peg"] = _tone(880.0, 0.07, 0.0, 0.3)
	_sounds["break"] = _tone(180.0, 0.18, 0.5, 0.5)
	_sounds["shock"] = _tone(1200.0, 0.1, 0.6, 0.3)
	_sounds["explode"] = _tone(90.0, 0.35, 0.7, 0.6)
	_sounds["launch"] = _tone(300.0, 0.04, 0.0, 0.2)
	_sounds["click"] = _tone(660.0, 0.05, 0.0, 0.3)
	_sounds["win"] = _tone(740.0, 0.4, 0.0, 0.4)
	_sounds["lose"] = _tone(120.0, 0.5, 0.2, 0.5)


func play(id: String, pitch: float = 1.0) -> void:
	if not SettingsService.sfx_enabled or not _sounds.has(id):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(_last_play.get(id, -1.0)) < 0.035:
		return
	_last_play[id] = now
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % POOL
	p.stream = _sounds[id]
	p.pitch_scale = pitch
	p.volume_db = linear_to_db(maxf(0.0001, SettingsService.volume))
	p.play()


func _tone(freq: float, dur: float, noise: float, amp: float) -> AudioStreamWAV:
	var n: int = int(RATE * dur)
	var data: PackedByteArray = PackedByteArray()
	data.resize(n * 2)
	var rg: RandomNumberGenerator = RandomNumberGenerator.new()
	rg.seed = int(freq)
	for i in range(n):
		var t: float = float(i) / RATE
		var env: float = 1.0 - float(i) / n
		var v: float = sin(TAU * freq * t * (1.0 - 0.3 * float(i) / n)) * (1.0 - noise) + rg.randf_range(-1.0, 1.0) * noise
		data.encode_s16(i * 2, int(clampf(v * env * amp, -1.0, 1.0) * 32767.0))
	var s: AudioStreamWAV = AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s
