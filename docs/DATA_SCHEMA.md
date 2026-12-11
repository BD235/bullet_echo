# Data Schema
## Runtime entities, content definitions, and local persistence

- **Document status:** Draft v0.1
- **Schema version:** 1
- **Design rule:** stable IDs and explicit serialization; never persist raw C++ memory layouts or pointers.

---

## 1. Data Categories

1. **Runtime state:** player, bot, bullet, sound event, loot, match state. Usually not persisted.
2. **Content definitions:** hero, weapon, ability, map, loot tables, AI tuning. Stored as project resources/configuration.
3. **Player progression:** coins, unlocks, upgrades, statistics, settings. Persisted locally.
4. **Diagnostics:** optional logs and crash metadata. Must not contain unnecessary personal data.

---

## 2. ID and Numeric Conventions

- IDs are stable lowercase `snake_case` strings, e.g. `hero_scout`, `weapon_rifle_01`.
- Runtime entity IDs are unsigned 32-bit integers; reserve `0` as invalid.
- Positions use logical world coordinates in floating-point units.
- Simulation time uses integer milliseconds or fixed ticks consistently.
- Health/damage use floating-point values initially; clamp and validate.
- Angles are radians internally unless an API explicitly requires degrees.
- Do not serialize pointers, object addresses, Node instance IDs, or compiler-dependent struct padding.

---

## 3. Runtime Structures (Conceptual C++)

These are logical schemas, not a promise that every field must be copied verbatim into one C++ struct. Prefer compact POD-like structures for hot simulation and separate presentation data.

```cpp
struct Vec2 {
    float x;
    float y;
};

enum class ActorKind : uint8_t {
    Player,
    Bot
};

enum class AIState : uint8_t {
    Idle,
    Patrol,
    Explore,
    InvestigateSound,
    SearchLastKnown,
    Chase,
    Engage,
    TakeCover,
    Retreat,
    Loot,
    Dead
};

struct ActorRuntime {
    uint32_t entity_id;
    ActorKind kind;
    uint16_t definition_index;
    Vec2 position;
    Vec2 velocity;
    float facing_radians;
    float hp;
    float max_hp;
    float armor;
    uint16_t active_weapon_slot;
    uint16_t magazine_ammo;
    uint16_t reserve_ammo;
    uint32_t next_fire_tick;
    uint32_t reload_end_tick;
    uint32_t ability_ready_tick;
    uint32_t flags;
};

struct PlayerRuntime {
    ActorRuntime actor;
    uint32_t coins_earned_this_match;
    uint32_t objective_flags;
};

struct BotRuntime {
    ActorRuntime actor;
    AIState state;
    uint32_t target_entity_id;
    Vec2 last_known_position;
    uint32_t last_known_tick;
    float perception_confidence;
    uint16_t faction_id;
    uint16_t decision_profile;
};

struct BulletRuntime {
    uint32_t bullet_id;
    uint32_t owner_entity_id;
    uint16_t weapon_definition_index;
    Vec2 position;
    Vec2 velocity;
    float damage;
    float remaining_range;
    uint32_t spawn_tick;
    uint32_t flags;
    bool active;
};

struct SoundEvent {
    uint32_t event_id;
    uint32_t source_entity_id;
    Vec2 position;
    float intensity;
    float radius;
    uint32_t created_tick;
    uint16_t sound_type;
    uint16_t faction_id;
};

struct LootRuntime {
    uint32_t entity_id;
    uint16_t loot_definition_index;
    Vec2 position;
    uint16_t amount;
    bool active;
};
```

### 3.1 Struct rules

- Runtime arrays have fixed capacities or reserved capacity.
- Use explicit initialization; do not rely on uninitialized memory.
- Use `active`/generation handles or a free-list for pooled entities.
- Entity ID reuse must not cause stale target references; use generation counters if needed.
- Keep `ActorRuntime` compact; large strings and dynamic containers do not belong in hot simulation structs.
- Use separate content definitions for weapon/hero names and tuning.

---

## 4. Content Definition Schemas

### 4.1 Hero definition

Required fields:
- `id`
- `display_name`
- `base_hp`
- `movement_speed`
- `fov_degrees`
- `vision_range`
- `noise_multiplier`
- `armor_value`
- `primary_weapon_id`
- `alternate_weapon_id`
- `ability_id`
- `unlock_cost`
- `upgrade_cap`

### 4.2 Weapon definition

Required fields:
- `id`
- `display_name`
- `family`
- `base_damage`
- `fire_interval_ms`
- `magazine_size`
- `reserve_capacity`
- `reload_ms`
- `projectile_speed`
- `effective_range`
- `spread_min`
- `spread_max`
- `recoil`
- `sound_intensity`
- `penetration_policy`
- `pickup_ammo`

### 4.3 Ability definition

Required fields:
- `id`
- `duration_ms`
- `cooldown_ms`
- `effect_type`
- `effect_magnitude`
- `sound_intensity`
- `visibility_effect`
- `cancel_policy`

### 4.4 Zone phase definition

Required fields:
- `phase_index`
- `wait_ms`
- `shrink_ms`
- `target_center`
- `target_radius`
- `damage_per_second`

### 4.5 AI profile

Required fields:
- `id`
- `decision_interval_ms`
- `aim_error_degrees`
- `hearing_multiplier`
- `memory_duration_ms`
- `cover_preference`
- `aggression`
- `loot_priority`

Content data should be validated at startup or import time. Invalid definitions should produce actionable errors.

---

## 5. Persistent Save Format

### 5.1 File strategy

Recommended initial format: JSON for inspectability and safe iteration. Use a dedicated codec interface so the on-disk format can be changed later if profiling justifies it.

Suggested paths:
- `user://save_v1.json`
- `user://save_backup.json`
- `user://save_temp.json`

Use the engine's user data location. Never store progression in the project resource directory.

### 5.2 Example save

```json
{
  "schema_version": 1,
  "save_id": "local_profile",
  "created_at_utc": "2026-01-01T00:00:00Z",
  "updated_at_utc": "2026-01-01T00:00:00Z",
  "wallet": {
    "coins": 1000
  },
  "selection": {
    "hero_id": "hero_scout",
    "primary_weapon_id": "weapon_rifle_01",
    "alternate_weapon_id": "weapon_smg_01"
  },
  "unlocks": {
    "hero_ids": ["hero_scout"],
    "weapon_ids": ["weapon_rifle_01", "weapon_smg_01"],
    "cosmetic_ids": []
  },
  "hero_progress": {
    "hero_scout": {
      "level": 1,
      "upgrade_points": 0
    }
  },
  "weapon_progress": {
    "weapon_rifle_01": {
      "level": 1
    }
  },
  "statistics": {
    "matches_played": 0,
    "matches_won": 0,
    "eliminations": 0,
    "total_play_time_seconds": 0
  },
  "missions": {
    "completed_ids": []
  },
  "settings": {
    "master_volume": 1.0,
    "music_volume": 0.7,
    "sfx_volume": 1.0,
    "ui_volume": 1.0,
    "vibration_enabled": true,
    "aim_sensitivity": 1.0,
    "joystick_scale": 1.0,
    "left_handed_layout": false,
    "target_fps": 60
  }
}
```

Timestamps are informational; game progression must not depend on device wall-clock correctness.

---

## 6. Validation Rules

On load:
- File must parse as valid JSON.
- `schema_version` must be supported or migratable.
- Coins and statistics must be non-negative and within safe integer bounds.
- All IDs must exist in current content registry or be safely ignored/migrated.
- Hero/weapon selection must reference unlocked valid IDs.
- Upgrade levels must be within configured caps.
- Volume and sensitivity values must be clamped to valid ranges.
- Arrays must have configured maximum lengths.
- Missing optional fields receive defaults.
- Missing required fields trigger recovery or migration, not undefined behavior.

Do not trust a valid JSON file to be legitimate. Local save data can be edited by the device owner. If anti-cheat is required later, a server-authoritative design will be needed.

---

## 7. Save Transaction and Recovery

1. Build a complete snapshot in memory.
2. Validate the snapshot.
3. Serialize to temporary file.
4. Flush and close.
5. Replace primary save atomically where supported.
6. Retain previous known-good backup.
7. On startup, validate primary; if invalid, attempt backup.
8. If both fail, preserve files for diagnostics and offer safe new-profile recovery.

Never overwrite the last known-good save with an invalid or partial snapshot.

---

## 8. Migration Policy

- Every released schema has an integer `schema_version`.
- Migrations are sequential: `v1 → v2 → v3`.
- Each migration is deterministic and tested with fixture files.
- Preserve unknown optional data where feasible.
- Do not silently discard progression.
- Keep at least one backup before migration.
- A future version newer than the game build must not be overwritten by an older build; show an incompatibility/recovery message.

---

## 9. Save Triggers

Save after:
- match result is finalized,
- currency reward is granted,
- purchase or unlock succeeds,
- upgrade succeeds,
- settings are changed (debounced),
- explicit profile changes.

Do not save every simulation tick.

---

## 10. Schema Change Checklist

When changing this document:
1. Update `schema_version` if persisted structure changes.
2. Add migration function and fixture tests.
3. Update runtime/content structs if needed.
4. Update GDD if player-visible behavior changes.
5. Update TDD persistence implementation.
6. Record rationale in `DECISIONS.md`.
7. Verify old save fixtures still load.
