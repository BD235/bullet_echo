class_name EffectPool
extends Node2D

const FX_POOL_SIZE: int = 128
const LKP_POOL_SIZE: int = 16

var _fx_sprites: Array[Sprite2D] = []
var _fx_age: PackedFloat32Array = PackedFloat32Array()
var _fx_lifetime: PackedFloat32Array = PackedFloat32Array()
var _fx_start_cell: PackedInt32Array = PackedInt32Array()
var _fx_frame_count: PackedInt32Array = PackedInt32Array()
var _fx_cursor: int = 0

var _lkp_sprites: Array[Sprite2D] = []
var _lkp_age: PackedFloat32Array = PackedFloat32Array()
var _lkp_max_age: float = 2.0
var _lkp_cursor: int = 0


func _ready() -> void:
	var fx_tex := load("res://assets/sprites/fx/fx_atlas.svg") as Texture2D
	_fx_age.resize(FX_POOL_SIZE)
	_fx_lifetime.resize(FX_POOL_SIZE)
	_fx_start_cell.resize(FX_POOL_SIZE)
	_fx_frame_count.resize(FX_POOL_SIZE)
	for i in range(FX_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.texture = fx_tex
		sp.region_enabled = true
		sp.region_rect = Rect2(0, 0, 64, 64)
		sp.scale = Vector2(0.5, 0.5)
		sp.visible = false
		add_child(sp)
		_fx_sprites.append(sp)
		_fx_age[i] = -1.0

	var lkp_tex := load("res://assets/sprites/fx/last_known.svg") as Texture2D
	_lkp_age.resize(LKP_POOL_SIZE)
	for i in range(LKP_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.texture = lkp_tex
		sp.scale = Vector2(0.55, 0.55)
		sp.visible = false
		sp.z_index = 22
		add_child(sp)
		_lkp_sprites.append(sp)
		_lkp_age[i] = -1.0


func set_last_known_lifetime(sec: float) -> void:
	_lkp_max_age = maxf(0.2, sec)


func spawn_muzzle(pos: Vector2, angle: float) -> void:
	_spawn_fx(pos, angle, 0, 2, 0.07, 0.55)


func spawn_spark(pos: Vector2, angle: float) -> void:
	_spawn_fx(pos, angle, 2, 3, 0.14, 0.45)


func spawn_hit_puff(pos: Vector2) -> void:
	_spawn_fx(pos, randf_range(-PI, PI), 5, 3, 0.18, 0.48)


func spawn_dust(pos: Vector2) -> void:
	_spawn_fx(pos, randf_range(-PI, PI), 8, 2, 0.22, 0.35)


func spawn_last_known(pos: Vector2) -> void:
	var sp := _lkp_sprites[_lkp_cursor]
	sp.position = pos
	sp.visible = true
	sp.modulate = Color(1.0, 1.0, 1.0, 0.9)
	_lkp_age[_lkp_cursor] = 0.0
	_lkp_cursor = (_lkp_cursor + 1) % LKP_POOL_SIZE


func _spawn_fx(pos: Vector2, angle: float, start_cell: int, frames: int, life: float, scl: float) -> void:
	var idx := _fx_cursor
	_fx_cursor = (_fx_cursor + 1) % FX_POOL_SIZE
	var sp := _fx_sprites[idx]
	sp.position = pos
	sp.rotation = angle
	sp.scale = Vector2(scl, scl)
	sp.region_rect = Rect2(start_cell * 64, 0, 64, 64)
	sp.modulate = Color.WHITE
	sp.visible = true
	_fx_age[idx] = 0.0
	_fx_lifetime[idx] = life
	_fx_start_cell[idx] = start_cell
	_fx_frame_count[idx] = frames


func _process(delta: float) -> void:
	for i in range(FX_POOL_SIZE):
		var age := _fx_age[i]
		if age < 0.0:
			continue
		age += delta
		var life := _fx_lifetime[i]
		if age >= life:
			_fx_age[i] = -1.0
			_fx_sprites[i].visible = false
			continue
		_fx_age[i] = age
		var t := age / life
		var frame_off := mini(int(floor(t * float(_fx_frame_count[i]))), _fx_frame_count[i] - 1)
		var cell := _fx_start_cell[i] + frame_off
		_fx_sprites[i].region_rect = Rect2(cell * 64, 0, 64, 64)
		_fx_sprites[i].modulate.a = 1.0 - t * 0.6

	for i in range(LKP_POOL_SIZE):
		var age := _lkp_age[i]
		if age < 0.0:
			continue
		age += delta
		if age >= _lkp_max_age:
			_lkp_age[i] = -1.0
			_lkp_sprites[i].visible = false
			continue
		_lkp_age[i] = age
		_lkp_sprites[i].modulate.a = 0.9 * (1.0 - age / _lkp_max_age)
