class_name CharacterRig2D
extends Node2D

const RIG_SCALE: float = 0.24
const BONE_L1: float = 44.0
const BONE_L2: float = 46.0
const SHOULDER_L: Vector2 = Vector2(6.0, -44.0)
const SHOULDER_R: Vector2 = Vector2(2.0, 44.0)

const HD_WEAPON_PATHS: Array[String] = [
	"res://assets/sprites/weapons/hd/weapon_rifle_hd.svg",
	"res://assets/sprites/weapons/hd/weapon_smg_hd.svg",
	"res://assets/sprites/weapons/hd/weapon_shotgun_hd.svg",
	"res://assets/sprites/weapons/hd/weapon_sniper_hd.svg",
	"res://assets/sprites/weapons/hd/weapon_lmg_hd.svg",
]

const FOREGRIP_OFFSETS: Array[Vector2] = [
	Vector2(28.0, -4.0),  # Rifle
	Vector2(23.0, -4.0),  # SMG
	Vector2(30.0, -2.0),  # Shotgun pump
	Vector2(31.0, -3.0),  # Sniper handguard
	Vector2(27.0, -5.0),  # LMG handguard
]

var _shadow_sprite: Sprite2D
var _aura_sprite: Sprite2D
var _rig_root: Node2D
var _hips_pivot: Node2D
var _leg_l: Sprite2D
var _leg_r: Sprite2D
var _coat_sprite: Sprite2D
var _torso_pivot: Node2D
var _upper_arm_l: Sprite2D
var _upper_arm_r: Sprite2D
var _torso_sprite: Sprite2D
var _weapon_pivot: Node2D
var _weapon_sprite: Sprite2D
var _mag_sprite: Sprite2D
var _forearm_l: Sprite2D
var _forearm_r: Sprite2D
var _head_pivot: Node2D
var _ribbon_sprite: Sprite2D
var _head_sprite: Sprite2D

var _hd_weapons: Array[Texture2D] = []
var _cur_weapon_idx: int = -1

var _initialized_angles: bool = false
var _head_angle: float = 0.0
var _torso_angle: float = 0.0
var _hips_angle: float = 0.0
var _prev_torso_angle: float = 0.0

var _walk_phase: float = 0.0
var _stride_amp: float = 0.0
var _idle_time: float = 0.0
var _leg_dir_sign: float = 1.0

var _recoil_offset: float = 0.0
var _recoil_vel: float = 0.0
var _recoil_rot: float = 0.0
var _pump_timer: float = 0.0
var _hit_jolt: float = 0.0
var _ribbon_angle: float = 0.0
var _ribbon_vel: float = 0.0
var _aura_pulse: float = 0.0
var _is_downed: bool = false

# Live-tunable rig parameters (adjustable from Sandbox)
var custom_scale_mult: float = 1.0
var max_twist_rad: float = 0.92
var stride_reach_mult: float = 1.0
var recoil_mult: float = 1.0

# Telemetry exposed for Character Sandbox inspector
var last_twist_deg: float = 0.0
var last_facing_deg: float = 0.0
var last_move_deg: float = 0.0
var last_stride_amp: float = 0.0


func _ready() -> void:
	_build_rig()


func ensure_built() -> void:
	if _rig_root == null:
		_build_rig()


func _build_rig() -> void:
	if _rig_root != null:
		return

	for wp in HD_WEAPON_PATHS:
		_hd_weapons.append(load(wp) as Texture2D)

	_shadow_sprite = Sprite2D.new()
	_shadow_sprite.texture = load("res://assets/sprites/heroes/wren_rig/wren_shadow.svg") as Texture2D
	_shadow_sprite.scale = Vector2(RIG_SCALE * 1.15, RIG_SCALE * 1.15)
	_shadow_sprite.position = Vector2(3.0, 4.5)
	_shadow_sprite.z_index = 0
	add_child(_shadow_sprite)

	_aura_sprite = Sprite2D.new()
	_aura_sprite.texture = load("res://assets/sprites/heroes/wren_rig/wren_aura_echo.svg") as Texture2D
	_aura_sprite.scale = Vector2(RIG_SCALE * 1.1, RIG_SCALE * 1.1)
	_aura_sprite.visible = false
	_aura_sprite.z_index = 0
	add_child(_aura_sprite)

	_rig_root = Node2D.new()
	_rig_root.scale = Vector2(RIG_SCALE, RIG_SCALE)
	_rig_root.z_index = 2
	add_child(_rig_root)

	_hips_pivot = Node2D.new()
	_rig_root.add_child(_hips_pivot)

	_leg_l = Sprite2D.new()
	_leg_l.texture = load("res://assets/sprites/heroes/wren_rig/wren_leg_l.svg") as Texture2D
	_leg_l.z_index = 0
	_hips_pivot.add_child(_leg_l)

	_leg_r = Sprite2D.new()
	_leg_r.texture = load("res://assets/sprites/heroes/wren_rig/wren_leg_r.svg") as Texture2D
	_leg_r.z_index = 0
	_hips_pivot.add_child(_leg_r)

	_coat_sprite = Sprite2D.new()
	_coat_sprite.texture = load("res://assets/sprites/heroes/wren_rig/wren_hips_coat.svg") as Texture2D
	_coat_sprite.z_index = 1
	_hips_pivot.add_child(_coat_sprite)

	_torso_pivot = Node2D.new()
	_torso_pivot.z_index = 2
	_rig_root.add_child(_torso_pivot)

	_upper_arm_l = Sprite2D.new()
	_upper_arm_l.texture = load("res://assets/sprites/heroes/wren_rig/wren_arm_upper_l.svg") as Texture2D
	_upper_arm_l.centered = false
	_upper_arm_l.offset = Vector2(-24.0, -64.0)
	_upper_arm_l.scale = Vector2(1.16, 1.06)
	_upper_arm_l.z_index = 0
	_torso_pivot.add_child(_upper_arm_l)

	_upper_arm_r = Sprite2D.new()
	_upper_arm_r.texture = load("res://assets/sprites/heroes/wren_rig/wren_arm_upper_r.svg") as Texture2D
	_upper_arm_r.centered = false
	_upper_arm_r.offset = Vector2(-24.0, -64.0)
	_upper_arm_r.scale = Vector2(1.16, 1.06)
	_upper_arm_r.z_index = 0
	_torso_pivot.add_child(_upper_arm_r)

	_torso_sprite = Sprite2D.new()
	_torso_sprite.texture = load("res://assets/sprites/heroes/wren_rig/wren_torso_rig.svg") as Texture2D
	_torso_sprite.z_index = 1
	_torso_pivot.add_child(_torso_sprite)

	_weapon_pivot = Node2D.new()
	_weapon_pivot.position = Vector2(34.0, 14.0)
	_weapon_pivot.z_index = 2
	_torso_pivot.add_child(_weapon_pivot)

	_weapon_sprite = Sprite2D.new()
	_weapon_sprite.centered = false
	_weapon_sprite.offset = Vector2(-88.0, -48.0)
	_weapon_pivot.add_child(_weapon_sprite)

	_mag_sprite = Sprite2D.new()
	_mag_sprite.texture = load("res://assets/sprites/heroes/wren_rig/wren_mag_detach.svg") as Texture2D
	_mag_sprite.scale = Vector2(1.0, 1.0)
	_mag_sprite.visible = false
	_mag_sprite.z_index = 5
	_torso_pivot.add_child(_mag_sprite)

	_forearm_l = Sprite2D.new()
	_forearm_l.texture = load("res://assets/sprites/heroes/wren_rig/wren_forearm_l.svg") as Texture2D
	_forearm_l.centered = false
	_forearm_l.offset = Vector2(-24.0, -64.0)
	_forearm_l.scale = Vector2(1.15, 1.06)
	_forearm_l.z_index = 4
	_torso_pivot.add_child(_forearm_l)

	_forearm_r = Sprite2D.new()
	_forearm_r.texture = load("res://assets/sprites/heroes/wren_rig/wren_forearm_r.svg") as Texture2D
	_forearm_r.centered = false
	_forearm_r.offset = Vector2(-24.0, -64.0)
	_forearm_r.scale = Vector2(1.15, 1.06)
	_forearm_r.z_index = 4
	_torso_pivot.add_child(_forearm_r)

	_head_pivot = Node2D.new()
	_head_pivot.position = Vector2(8.0, 0.0)
	_head_pivot.z_index = 6
	_rig_root.add_child(_head_pivot)

	_ribbon_sprite = Sprite2D.new()
	_ribbon_sprite.texture = load("res://assets/sprites/heroes/wren_rig/wren_hood_ribbon.svg") as Texture2D
	_ribbon_sprite.centered = false
	_ribbon_sprite.offset = Vector2(-96.0, -64.0)
	_ribbon_sprite.position = Vector2(-34.0, 0.0)
	_ribbon_sprite.z_index = -1
	_head_pivot.add_child(_ribbon_sprite)

	_head_sprite = Sprite2D.new()
	_head_sprite.texture = load("res://assets/sprites/heroes/wren_rig/wren_head_hood.svg") as Texture2D
	_head_sprite.z_index = 0
	_head_pivot.add_child(_head_sprite)


func reset_pose(facing: float) -> void:
	ensure_built()
	_initialized_angles = true
	_head_angle = facing
	_torso_angle = facing
	_hips_angle = facing
	_prev_torso_angle = facing
	_walk_phase = 0.0
	_stride_amp = 0.0
	_recoil_offset = 0.0
	_recoil_vel = 0.0
	_recoil_rot = 0.0
	_pump_timer = 0.0
	_hit_jolt = 0.0
	_ribbon_angle = 0.0
	_ribbon_vel = 0.0
	_is_downed = false


func trigger_shot(weapon_family: int) -> void:
	ensure_built()
	var kick: float = 14.0
	var torque: float = 0.09
	match weapon_family:
		1:  # SMG
			kick = 11.0
			torque = 0.07
		2:  # Shotgun
			kick = 24.0
			torque = 0.16
			_pump_timer = 0.36
		3:  # Sniper
			kick = 27.0
			torque = 0.18
			_pump_timer = 0.42
		4:  # LMG
			kick = 13.5
			torque = 0.08
	_recoil_offset = clampf(_recoil_offset + kick * recoil_mult, 0.0, 38.0)
	_recoil_vel = -kick * recoil_mult * 6.5
	_recoil_rot = clampf(_recoil_rot + torque * recoil_mult, 0.0, 0.30)


func trigger_hit() -> void:
	ensure_built()
	_hit_jolt = 1.0


func set_downed(downed: bool) -> void:
	ensure_built()
	_is_downed = downed
	if downed:
		_aura_sprite.visible = false
		_mag_sprite.visible = false
		_rig_root.rotation = 0.38
		_rig_root.scale = Vector2(RIG_SCALE * 0.96, RIG_SCALE * 0.92)
		_torso_pivot.position = Vector2(-8.0, 6.0)
		_torso_pivot.rotation = _torso_angle + 0.35
		_head_pivot.position = Vector2(10.0, 12.0)
		_head_pivot.rotation = _head_angle - 0.55
		_weapon_pivot.position = Vector2(18.0, 26.0)
		_weapon_pivot.rotation = 0.65
		modulate = Color(0.68, 0.66, 0.66, 1.0)
	else:
		_rig_root.rotation = 0.0
		var s: float = RIG_SCALE * custom_scale_mult
		_rig_root.scale = Vector2(s, s)
		modulate = Color.WHITE


func get_ik_debug_joints() -> PackedVector2Array:
	ensure_built()
	var xform: Transform2D = transform * _rig_root.transform * _torso_pivot.transform
	if is_inside_tree():
		xform = _torso_pivot.get_global_transform()
	var s_l: Vector2 = xform * _upper_arm_l.position
	var e_l: Vector2 = xform * _forearm_l.position
	var h_l: Vector2 = xform * (_forearm_l.position + Vector2.RIGHT.rotated(_forearm_l.rotation) * BONE_L2)
	var s_r: Vector2 = xform * _upper_arm_r.position
	var e_r: Vector2 = xform * _forearm_r.position
	var h_r: Vector2 = xform * (_forearm_r.position + Vector2.RIGHT.rotated(_forearm_r.rotation) * BONE_L2)
	return PackedVector2Array([s_l, e_l, h_l, s_r, e_r, h_r])


func update_pose(
	facing: float,
	move_angle: float,
	move_ratio: float,
	weapon_idx: int,
	reloading: bool,
	reload_prog: float,
	ability_active: bool,
	cosmetic_tint: Color,
	delta: float
) -> void:
	ensure_built()
	if _is_downed:
		set_downed(false)

	var eff_scale: float = RIG_SCALE * clampf(custom_scale_mult, 0.5, 2.0)
	_rig_root.scale = Vector2(eff_scale, eff_scale)
	_shadow_sprite.scale = Vector2(eff_scale * 1.15, eff_scale * 1.15)

	var dt: float = clampf(delta, 0.0001, 0.05)
	_idle_time += dt

	if not _initialized_angles:
		reset_pose(facing)

	# Switch HD weapon texture when weapon index changes
	if weapon_idx != _cur_weapon_idx and weapon_idx >= 0 and weapon_idx < _hd_weapons.size():
		_cur_weapon_idx = weapon_idx
		_weapon_sprite.texture = _hd_weapons[weapon_idx]

	# Tint cloth layers subtly with active cosmetic skin without muting metal highlights
	var cloth_tint: Color = Color.WHITE.lerp(cosmetic_tint, 0.75)
	_coat_sprite.modulate = cloth_tint
	_head_sprite.modulate = cloth_tint
	_upper_arm_l.modulate = cloth_tint
	_upper_arm_r.modulate = cloth_tint

	# 1. Rotational Inertia (Head leads -> Torso follows -> Hips align within +-52 deg twist)
	_head_angle = lerp_angle(_head_angle, facing, 1.0 - exp(-26.0 * dt))
	_torso_angle = lerp_angle(_torso_angle, facing, 1.0 - exp(-15.5 * dt))

	var ang_vel: float = angle_difference(_prev_torso_angle, _torso_angle) / dt
	_prev_torso_angle = _torso_angle

	var clamped_mr: float = clampf(move_ratio, 0.0, 1.0)
	var desired_hips: float = _torso_angle
	var dir_sign: float = 1.0
	if clamped_mr > 0.05:
		var move_diff: float = angle_difference(_torso_angle, move_angle)
		if absf(move_diff) > PI * 0.62:
			dir_sign = -1.0
			move_diff = angle_difference(_torso_angle, move_angle + PI)
		var twist_limit: float = clampf(max_twist_rad, 0.0, 1.45)
		var clamped_twist: float = clampf(move_diff, -twist_limit, twist_limit)
		desired_hips = _torso_angle + clamped_twist

	_leg_dir_sign = dir_sign
	_hips_angle = lerp_angle(_hips_angle, desired_hips, 1.0 - exp(-12.5 * dt))

	var twist_rad: float = angle_difference(_hips_angle, _torso_angle)
	last_twist_deg = rad_to_deg(twist_rad)
	last_facing_deg = rad_to_deg(facing)
	last_move_deg = rad_to_deg(move_angle)

	# 2. Continuous Stride Cycle (Sneak / Walk / Sprint)
	var target_amp: float = clamped_mr if clamped_mr > 0.04 else 0.0
	_stride_amp = lerpf(_stride_amp, target_amp, 1.0 - exp(-14.0 * dt))
	last_stride_amp = _stride_amp

	if clamped_mr > 0.04:
		var freq: float = 5.2 + clamped_mr * 9.5
		_walk_phase = fmod(_walk_phase + freq * dt * _leg_dir_sign, TAU)
	else:
		# Gracefully settle feet back toward neutral stance when standing still
		_walk_phase = lerp_angle(_walk_phase, 0.0, 1.0 - exp(-7.0 * dt))

	var sin_p: float = sin(_walk_phase)
	var cos_p: float = cos(_walk_phase)
	var stride_reach: float = 42.0 * _stride_amp * clampf(stride_reach_mult, 0.3, 1.8)

	_leg_l.position = Vector2(6.0 + sin_p * stride_reach, -21.0)
	_leg_l.rotation = -0.07 + sin_p * 0.16 * _stride_amp
	var l_fore: float = 0.90 + 0.14 * (sin_p * _stride_amp)
	_leg_l.scale = Vector2(l_fore, 0.96)

	_leg_r.position = Vector2(-4.0 - sin_p * stride_reach, 21.0)
	_leg_r.rotation = 0.07 - sin_p * 0.16 * _stride_amp
	var r_fore: float = 0.90 - 0.14 * (sin_p * _stride_amp)
	_leg_r.scale = Vector2(r_fore, 0.96)

	# Lower coat flare & hip sway
	_hips_pivot.rotation = _hips_angle + sin_p * 0.075 * _stride_amp
	_coat_sprite.scale = Vector2(1.0 + 0.05 * _stride_amp, 1.0 + absf(cos_p) * 0.05 * _stride_amp)
	_shadow_sprite.rotation = _hips_angle

	# 3. Torso Breathing, Counter-Roll, Recoil & Hit Jolt
	var breath: float = sin(_idle_time * 3.2) * 0.016
	var stride_bob: float = absf(sin_p) * 3.8 * _stride_amp
	var crouch_offset: float = 0.0
	if clamped_mr > 0.05 and clamped_mr < 0.55:
		crouch_offset = 0.04  # Sneak compact posture

	# Recoil damped spring
	var spring_acc: float = -180.0 * _recoil_offset - 22.0 * _recoil_vel
	_recoil_vel += spring_acc * dt
	_recoil_offset = clampf(_recoil_offset + _recoil_vel * dt, 0.0, 32.0)
	if absf(_recoil_offset) < 0.05 and absf(_recoil_vel) < 0.5:
		_recoil_offset = 0.0
		_recoil_vel = 0.0
	_recoil_rot = lerpf(_recoil_rot, 0.0, 1.0 - exp(-18.0 * dt))

	if _pump_timer > 0.0:
		_pump_timer = maxf(0.0, _pump_timer - dt)
	if _hit_jolt > 0.0:
		_hit_jolt = maxf(0.0, _hit_jolt - dt * 5.2)

	var jolt_vec: Vector2 = Vector2(-_hit_jolt * 10.0, sin(_idle_time * 42.0) * _hit_jolt * 4.5)
	var forward_lean: Vector2 = Vector2.RIGHT.rotated(_hips_angle) * (4.0 * _stride_amp)
	var shoulder_roll: float = -sin_p * 0.095 * _stride_amp
	var recoil_torso_twist: float = -_recoil_rot * 0.45

	_torso_pivot.position = forward_lean + jolt_vec + Vector2(stride_bob * 0.4, 0.0)
	_torso_pivot.rotation = _torso_angle + shoulder_roll + recoil_torso_twist + _hit_jolt * 0.14
	_torso_pivot.scale = Vector2(1.0 + breath - crouch_offset, 1.0 + breath * 1.4 - crouch_offset * 0.5)

	# 4. Head Lead & Trailing Hood Ribbon Flutter
	_head_pivot.position = forward_lean * 1.3 + jolt_vec * 0.6 + Vector2.RIGHT.rotated(_torso_angle) * (6.5 + stride_bob * 0.3)
	_head_pivot.rotation = _head_angle + shoulder_roll * 0.35

	var target_ribbon: float = clampf(-ang_vel * 0.055, -0.58, 0.58)
	target_ribbon += sin(_idle_time * (5.5 + clamped_mr * 13.0)) * (0.04 + 0.16 * _stride_amp)
	var rib_acc: float = 95.0 * (target_ribbon - _ribbon_angle) - 11.0 * _ribbon_vel
	_ribbon_vel += rib_acc * dt
	_ribbon_angle = clampf(_ribbon_angle + _ribbon_vel * dt, -0.75, 0.75)
	_ribbon_sprite.rotation = _ribbon_angle
	_ribbon_sprite.scale = Vector2(0.86 + 0.24 * _stride_amp, 1.0)

	# 5. Weapon Pose + 4-Stage Tactical Reload + 2-Bone Arm IK
	var w_idx: int = maxi(0, mini(_cur_weapon_idx, FOREGRIP_OFFSETS.size() - 1))
	var base_foregrip: Vector2 = FOREGRIP_OFFSETS[w_idx]

	var micro_sway_x: float = cos(_idle_time * 2.4) * 1.1 + cos(_walk_phase * 2.0) * 1.8 * _stride_amp
	var micro_sway_y: float = sin(_idle_time * 3.1) * 1.3 + sin_p * 2.6 * _stride_amp
	var weap_pos: Vector2 = Vector2(34.0 - _recoil_offset + micro_sway_x, 14.0 + micro_sway_y)
	var weap_rot: float = -_recoil_rot - sin_p * 0.04 * _stride_amp

	var left_hand_target_torso: Vector2 = Vector2.ZERO
	_mag_sprite.visible = false

	if reloading:
		var p: float = clampf(reload_prog, 0.0, 1.0)
		var cant_blend: float = 1.0
		if p < 0.18:
			cant_blend = p / 0.18
		elif p > 0.84:
			cant_blend = (1.0 - p) / 0.16
		weap_pos = weap_pos.lerp(Vector2(29.0, 11.0), cant_blend)
		weap_rot = lerpf(weap_rot, -0.58, cant_blend)

		_weapon_pivot.position = weap_pos
		_weapon_pivot.rotation = weap_rot

		var magwell_local: Vector2 = weap_pos + Vector2(18.0, 8.0).rotated(weap_rot)
		var chest_pouch_local: Vector2 = Vector2(28.0, -32.0)
		var foregrip_local: Vector2 = weap_pos + base_foregrip.rotated(weap_rot)
		var bolt_front_local: Vector2 = weap_pos + Vector2(16.0, -3.0).rotated(weap_rot)
		var bolt_back_local: Vector2 = weap_pos + Vector2(4.0, -3.0).rotated(weap_rot)

		if p < 0.22:
			var t: float = p / 0.22
			left_hand_target_torso = foregrip_local.lerp(magwell_local, t)
		elif p < 0.50:
			var t: float = (p - 0.22) / 0.28
			left_hand_target_torso = magwell_local.lerp(chest_pouch_local, t)
			_mag_sprite.visible = true
			_mag_sprite.position = left_hand_target_torso
			_mag_sprite.rotation = weap_rot + 0.8 * t
		elif p < 0.76:
			var t: float = (p - 0.50) / 0.26
			left_hand_target_torso = chest_pouch_local.lerp(magwell_local, t)
			_mag_sprite.visible = true
			_mag_sprite.position = left_hand_target_torso
			_mag_sprite.rotation = weap_rot + 0.8 * (1.0 - t)
		elif p < 0.90:
			var t: float = (p - 0.76) / 0.14
			var rack_t: float = sin(t * PI)
			left_hand_target_torso = bolt_front_local.lerp(bolt_back_local, rack_t)
		else:
			var t: float = (p - 0.90) / 0.10
			left_hand_target_torso = bolt_front_local.lerp(foregrip_local, t)
	else:
		_weapon_pivot.position = weap_pos
		_weapon_pivot.rotation = weap_rot
		var fore_local: Vector2 = base_foregrip
		if _pump_timer > 0.0:
			var pump_cycle: float = sin((_pump_timer / 0.40) * PI)
			fore_local.x -= 11.0 * pump_cycle
		left_hand_target_torso = weap_pos + fore_local.rotated(weap_rot)

	var right_hand_target_torso: Vector2 = weap_pos + Vector2(0.0, 1.0).rotated(weap_rot)

	_solve_two_bone_ik(SHOULDER_L, left_hand_target_torso, BONE_L1, BONE_L2, -1.0, _upper_arm_l, _forearm_l)
	_solve_two_bone_ik(SHOULDER_R, right_hand_target_torso, BONE_L1, BONE_L2, 1.0, _upper_arm_r, _forearm_r)

	# 6. Echo Sense Tactical Aura
	if ability_active:
		_aura_sprite.visible = true
		_aura_pulse += dt * 4.5
		_aura_sprite.rotation += dt * 1.4
		var pulse_s: float = eff_scale * (1.06 + 0.12 * sin(_aura_pulse))
		_aura_sprite.scale = Vector2(pulse_s, pulse_s)
		_aura_sprite.modulate = Color(1.0, 1.0, 1.0, 0.72 + 0.25 * sin(_aura_pulse * 1.5))
	else:
		_aura_sprite.visible = false


static func _solve_two_bone_ik(
	shoulder: Vector2,
	target: Vector2,
	l1: float,
	l2: float,
	bend_sign: float,
	upper: Sprite2D,
	forearm: Sprite2D
) -> void:
	var to_t: Vector2 = target - shoulder
	var raw_dist: float = to_t.length()
	var max_reach: float = l1 + l2 - 1.5
	var min_reach: float = absf(l1 - l2) + 3.0
	var dist: float = clampf(raw_dist, min_reach, max_reach)
	var base_ang: float = to_t.angle() if raw_dist > 0.001 else 0.0
	var cos_a: float = clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var ang_a: float = acos(cos_a)
	var upper_ang: float = base_ang + bend_sign * ang_a
	var elbow: Vector2 = shoulder + Vector2.RIGHT.rotated(upper_ang) * l1
	var eff_target: Vector2 = shoulder + Vector2.RIGHT.rotated(base_ang) * dist
	upper.position = shoulder
	upper.rotation = upper_ang
	forearm.position = elbow
	forearm.rotation = (eff_target - elbow).angle()
