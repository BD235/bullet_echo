# Native Simulation Protocol (`AshlineSimulation`)

- **Protocol Version:** `1`
- **Registered Godot Class:** `AshlineSimulation : RefCounted`
- **GDExtension Entry Symbol:** `ashline_library_init` (`compatibility_minimum = "4.7"`)

GDScript does **not** duplicate snapshot field indices; `SimulationBridge` calls `get_protocol()` once and caches every offset/enum into `SimProtocol`.

---

## 1. Public Methods on `AshlineSimulation`

| Method | Signature | Description |
|---|---|---|
| `setup` | `(cfg: Dictionary) -> bool` | Parses content definitions & ASCII map once, validates ranges (`pellets <= 12`, `map <= 128x128`, sufficient spawns), seeds PCG32 streams, initializes pools. On `false`, read `get_last_error()`. |
| `get_last_error` | `() -> String` | Actionable validation/setup error string. |
| `set_player_input` | `(move: Vector2, aim: Vector2, aim_active: bool, buttons_bitmask: int) -> void` | Latches edge presses (`FIRE=1`, `RELOAD=2`, `ABILITY=4`, `INTERACT=8`, `SWAP=16`) and updates continuous intent. |
| `step` | `(delta: float) -> int` | Accumulates clamped delta (`<= 0.25s`), runs `0..8` fixed 60 Hz ticks, increments `dropped_time_events` if clamped. Returns ticks stepped. |
| `get_interpolation_alpha` | `() -> float` | Sub-tick fraction `[0.0, 1.0]` for smooth visual interpolation. |
| `get_protocol` | `() -> Dictionary` | Returns version, strides, `actor_fields`, `hud_fields`, `event_types`, `flags`, `ai_states`, and `buttons`. |
| `get_actor_snapshot` | `() -> PackedFloat32Array` | Packed actor records (`stride = 20`). |
| `get_projectile_snapshot` | `() -> PackedFloat32Array` | Packed active bullets (`stride = 6`). |
| `get_loot_snapshot` | `() -> PackedFloat32Array` | Packed active ground loot (`stride = 5`). |
| `get_player_fov_polygon` | `() -> PackedVector2Array` | Origin `[0]` followed by sorted cone boundary points `[1..N]`. |
| `get_sound_clues` | `() -> PackedFloat32Array` | Non-visible hostile sound clues (`stride = 4`, max 8). |
| `get_hud_state` | `() -> PackedFloat32Array` | Fixed 37-float HUD state array. |
| `drain_events` | `() -> PackedFloat32Array` | Drains queued sim events (`stride = 6`, max 512) and resets queue. |
| `get_match_result` | `() -> Dictionary` | `outcome`, `rank`, `eliminations`, `damage_dealt`, `survival_time_ms`, `waves_cleared`, `objectives_completed`, `coins_picked`, `seed`. |
| `get_perf_counters` | `() -> Dictionary` | Tick timings (`last_tick_ms`, `max_tick_ms`, `last_ai_ms`, `last_path_ms`, `last_fov_ms`), active counts, overflow counters. |
| `get_state_hash` | `() -> int` | Deterministic FNV-1a 64-bit simulation state hash. |
| `get_debug_bot_states` | `() -> Array` | Debug inspection dictionaries per bot (`entity_id`, `x`, `y`, `hp`, `ai_state`, `confidence`, `visible`). |
| `debug_force_spawn_projectile` | `(pos: Vector2, vel: Vector2, damage: float, range: float) -> bool` | Stress/test helper to populate the 256-projectile pool. |

---

## 2. Packed Snapshot Layouts

### 2.1 Entity IDs (`< 2^23`)
Runtime IDs encode `(generation << 8) | slot` with `generation in [1..32767]` and `slot in [0..255]`, ensuring every ID is non-zero and losslessly representable inside IEEE-754 `float32` (`< 2^24`).

### 2.2 Actor Snapshot (`stride = 20`)
`[0] id`, `[1] kind (0=Player,1=Bot)`, `[2] x`, `[3] y`, `[4] prev_x`, `[5] prev_y`, `[6] facing`, `[7] move_angle`, `[8] move_ratio`, `[9] hp`, `[10] max_hp`, `[11] armor`, `[12] flags`, `[13] hero_index`, `[14] weapon_index`, `[15] ai_state`, `[16] faction (0..19)`, `[17] reload_progress (0..1)`, `[18] cosmetic_index`, `[19] reserved`.

Actor bitflags: `ALIVE=1`, `VISIBLE_TO_PLAYER=2`, `RELOADING=4`, `IN_BUSH=8`, `ABILITY_ACTIVE=16`, `IS_PLAYER=32`.

### 2.3 Projectile Snapshot (`stride = 6`)
`[0] x`, `[1] y`, `[2] prev_x`, `[3] prev_y`, `[4] angle`, `[5] family`.

### 2.4 Loot Snapshot (`stride = 5`)
`[0] id`, `[1] kind (0=Ammo,1=Health,2=Armor,3=Weapon,4=Coin)`, `[2] def_index`, `[3] x`, `[4] y`.

### 2.5 Sound Clues (`stride = 4`)
`[0] dir_x`, `[1] dir_y`, `[2] intensity01`, `[3] age01`.

### 2.6 Events (`stride = 6`)
`[0] type`, `[1] x`, `[2] y`, `[3] a`, `[4] b`, `[5] c`.

Event types: `SHOT(0)`, `HIT_ACTOR(1)`, `HIT_WALL(2)`, `DEATH(3)`, `RELOAD_START(4)`, `RELOAD_END(5)`, `EMPTY(6)`, `PICKUP(7)`, `DOOR(8)`, `ABILITY(9)`, `ZONE_PHASE(10)`, `WAVE_START(11)`, `OBJECTIVE(12)`, `FOOTSTEP(13)`, `LOST_SIGHT(14)`, `MATCH_END(15)`.

### 2.7 HUD State (`37` floats)
`0:hp`, `1:max_hp`, `2:armor`, `3:max_armor`, `4:active_slot`, `5:weapon_index`, `6:alt_weapon_index`, `7:mag_ammo`, `8:reserve_ammo`, `9:is_reloading`, `10:reload_progress`, `11:ability_ready`, `12:ability_active`, `13:ability_cd_remaining`, `14:ability_cd_total`, `15:alive_count`, `16:eliminations`, `17:zone_enabled`, `18:zone_stage`, `19:zone_phase`, `20:zone_time_remaining`, `21:zone_radius`, `22:zone_center_x`, `23:zone_center_y`, `24:zone_next_radius`, `25:zone_next_x`, `26:zone_next_y`, `27:outside_zone`, `28:wave_current`, `29:wave_total`, `30:objective_index`, `31:objective_total`, `32:objective_progress`, `33:interact_hint`, `34:match_time_sec`, `35:match_phase`, `36:coins_picked`.
