class_name ActorView
extends Node2D

var entity_id: int = 0
var was_visible_alive: bool = false
var _is_player: bool = false
var _hero_index: int = -1
var _weapon_index: int = -1
var _cosmetic_index: int = 0
var _walk_dist: float = 0.0
var _hit_flash_timer: float = 0.0
var _dead_fade_timer: float = -1.0
var _legacy_recoil: float = 0.0

var _ring_sprite: Sprite2D
var _legs_sprite: Sprite2D
var _body_sprite: Sprite2D
var _weapon_sprite: Sprite2D
var _wren_rig: CharacterRig2D
var _hp_bg: ColorRect
var _hp_fill: ColorRect

var _hero_textures: Array[Texture2D] = []
var _weapon_textures: Array[Texture2D] = []
var _cosmetic_tints: Array[Color] = []
var _tex_ring_player: Texture2D
var _tex_ring_enemy: Texture2D
var _tex_legs: Texture2D
var _tex_downed: Texture2D


func setup_textures(
	hero_tex: Array[Texture2D],
	weapon_tex: Array[Texture2D],
	cosmetic_tints: Array[Color],
	ring_p: Texture2D,
	ring_e: Texture2D,
	legs_tex: Texture2D,
	downed_tex: Texture2D
) -> void:
	_hero_textures = hero_tex
	_weapon_textures = weapon_tex
	_cosmetic_tints = cosmetic_tints
	_tex_ring_player = ring_p
	_tex_ring_enemy = ring_e
	_tex_legs = legs_tex
	_tex_downed = downed_tex

	_ring_sprite = Sprite2D.new()
	_ring_sprite.scale = Vector2(0.45, 0.45)
	_ring_sprite.z_index = 0
	add_child(_ring_sprite)

	_legs_sprite = Sprite2D.new()
	_legs_sprite.texture = _tex_legs
	_legs_sprite.region_enabled = true
	_legs_sprite.region_rect = Rect2(0, 0, 96, 96)
	_legs_sprite.scale = Vector2(0.42, 0.42)
	_legs_sprite.z_index = 1
	add_child(_legs_sprite)

	_body_sprite = Sprite2D.new()
	_body_sprite.scale = Vector2(0.42, 0.42)
	_body_sprite.z_index = 2
	add_child(_body_sprite)

	_weapon_sprite = Sprite2D.new()
	_weapon_sprite.scale = Vector2(0.42, 0.42)
	_weapon_sprite.position = Vector2(10.0, 2.0)
	_weapon_sprite.z_index = 3
	add_child(_weapon_sprite)

	_wren_rig = CharacterRig2D.new()
	_wren_rig.z_index = 2
	_wren_rig.visible = false
	add_child(_wren_rig)
	_wren_rig.ensure_built()

	_hp_bg = ColorRect.new()
	_hp_bg.color = Color(0.08, 0.09, 0.1, 0.85)
	_hp_bg.size = Vector2(32.0, 4.0)
	_hp_bg.position = Vector2(-16.0, -26.0)
	_hp_bg.z_index = 5
	_hp_bg.visible = false
	add_child(_hp_bg)

	_hp_fill = ColorRect.new()
	_hp_fill.color = Color("#ff5a3c")
	_hp_fill.size = Vector2(32.0, 4.0)
	_hp_fill.position = Vector2.ZERO
	_hp_bg.add_child(_hp_fill)


func get_rig() -> CharacterRig2D:
	return _wren_rig


func trigger_shot(weapon_family: int) -> void:
	if _hero_index == 0 and _wren_rig != null:
		_wren_rig.trigger_shot(weapon_family)
	else:
		_legacy_recoil = 3.5


func trigger_hit_flash() -> void:
	_hit_flash_timer = 0.09
	if _hero_index == 0 and _wren_rig != null:
		_wren_rig.trigger_hit()


func trigger_death() -> void:
	_dead_fade_timer = 0.9
	_ring_sprite.visible = false
	_hp_bg.visible = false
	if _hero_index == 0 and _wren_rig != null:
		_wren_rig.visible = true
		_wren_rig.set_downed(true)
		_legs_sprite.visible = false
		_weapon_sprite.visible = false
		_body_sprite.visible = false
	else:
		_legs_sprite.visible = false
		_weapon_sprite.visible = false
		_body_sprite.visible = true
		_body_sprite.texture = _tex_downed
		_body_sprite.modulate = Color(0.75, 0.75, 0.75, 1.0)


func update_from_snapshot(
	snap: PackedFloat32Array,
	base: int,
	proto: SimProtocol,
	alpha: float,
	delta: float
) -> void:
	var eid: int = int(snap[base + proto.af_id])
	if eid != entity_id:
		entity_id = eid
		was_visible_alive = false
		_dead_fade_timer = -1.0
		_hit_flash_timer = 0.0
		_legacy_recoil = 0.0
		if _wren_rig != null:
			_wren_rig.reset_pose(snap[base + proto.af_facing])

	var flags: int = int(snap[base + proto.af_flags])
	var alive: bool = (flags & proto.flag_alive) != 0
	var vis: bool = (flags & proto.flag_visible_to_player) != 0
	_is_player = (flags & proto.flag_is_player) != 0

	var px: float = lerpf(snap[base + proto.af_prev_x], snap[base + proto.af_x], alpha)
	var py: float = lerpf(snap[base + proto.af_prev_y], snap[base + proto.af_y], alpha)
	position = Vector2(px, py)

	if not alive:
		if _dead_fade_timer > 0.0:
			_dead_fade_timer -= delta
			visible = _is_player or was_visible_alive
			modulate = Color(1.0, 1.0, 1.0, clampf(_dead_fade_timer / 0.9, 0.0, 1.0))
		else:
			visible = false
		return

	was_visible_alive = _is_player or vis
	if not _is_player and not vis:
		visible = false
		return

	visible = true
	var in_bush: bool = (flags & proto.flag_in_bush) != 0
	var alpha_mod: float = 0.65 if (in_bush and _is_player) else 1.0

	if _hit_flash_timer > 0.0:
		_hit_flash_timer -= delta
		modulate = Color(1.8, 0.65, 0.65, alpha_mod)
	else:
		modulate = Color(1.0, 1.0, 1.0, alpha_mod)

	_ring_sprite.visible = true
	_ring_sprite.texture = _tex_ring_player if _is_player else _tex_ring_enemy
	var facing: float = snap[base + proto.af_facing]
	_ring_sprite.rotation = facing

	var h_idx: int = int(snap[base + proto.af_hero_index])
	if h_idx != _hero_index and h_idx >= 0 and h_idx < _hero_textures.size():
		_hero_index = h_idx
		_body_sprite.texture = _hero_textures[_hero_index]

	var cos_idx: int = int(snap[base + proto.af_cosmetic_index])
	var cos_color: Color = Color.WHITE
	if cos_idx > 0 and cos_idx <= _cosmetic_tints.size():
		cos_color = _cosmetic_tints[cos_idx - 1]
	_cosmetic_index = cos_idx

	var w_idx: int = int(snap[base + proto.af_weapon_index])
	if w_idx != _weapon_index and w_idx >= 0 and w_idx < _weapon_textures.size():
		_weapon_index = w_idx
		_weapon_sprite.texture = _weapon_textures[_weapon_index]

	var move_ratio: float = snap[base + proto.af_move_ratio]
	var move_angle: float = snap[base + proto.af_move_angle]
	var reloading: bool = (flags & proto.flag_reloading) != 0
	var reload_prog: float = snap[base + proto.af_reload_progress]
	var ability_active: bool = (flags & proto.flag_ability_active) != 0

	if h_idx == 0 and _wren_rig != null:
		_ring_sprite.modulate = Color(1.0, 1.0, 1.0, 0.45)
		_legs_sprite.visible = false
		_body_sprite.visible = false
		_weapon_sprite.visible = false
		_wren_rig.visible = true
		_wren_rig.update_pose(
			facing,
			move_angle,
			move_ratio,
			w_idx,
			reloading,
			reload_prog,
			ability_active,
			cos_color,
			delta
		)
	else:
		_ring_sprite.modulate = Color.WHITE
		if _wren_rig != null:
			_wren_rig.visible = false
		_body_sprite.visible = true
		_body_sprite.modulate = cos_color
		_body_sprite.rotation = facing
		_weapon_sprite.visible = true
		_weapon_sprite.rotation = facing
		_legacy_recoil = maxf(0.0, _legacy_recoil - delta * 24.0)
		_weapon_sprite.position = Vector2.RIGHT.rotated(facing) * (10.0 - _legacy_recoil)

		_legs_sprite.visible = true
		_legs_sprite.rotation = move_angle
		if move_ratio > 0.05:
			_walk_dist += move_ratio * delta * 12.0
			var frame: int = int(floor(_walk_dist)) % 4
			_legs_sprite.region_rect = Rect2(frame * 96, 0, 96, 96)
		else:
			_legs_sprite.region_rect = Rect2(0, 0, 96, 96)

	var hp: float = snap[base + proto.af_hp]
	var max_hp: float = maxf(1.0, snap[base + proto.af_max_hp])
	if not _is_player and hp < max_hp:
		_hp_bg.visible = true
		_hp_fill.size.x = 32.0 * clampf(hp / max_hp, 0.0, 1.0)
	else:
		_hp_bg.visible = false
