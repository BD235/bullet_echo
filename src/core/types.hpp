#pragma once

#include "core/constants.hpp"
#include "core/math.hpp"

#include <array>
#include <cstdint>

namespace ashline {

enum class GameMode : uint8_t {
    BattleRoyale = 0,
    Survival = 1,
    Mission = 2
};

enum class ActorKind : uint8_t {
    Player = 0,
    Bot = 1
};

enum class AIState : uint8_t {
    Idle = 0,
    Patrol = 1,
    Explore = 2,
    InvestigateSound = 3,
    SearchLastKnown = 4,
    Chase = 5,
    Engage = 6,
    TakeCover = 7,
    Retreat = 8,
    Loot = 9,
    Dead = 10
};

enum ActorFlag : uint32_t {
    kActorFlagAlive = 1u << 0,
    kActorFlagVisibleToPlayer = 1u << 1,
    kActorFlagReloading = 1u << 2,
    kActorFlagInBush = 1u << 3,
    kActorFlagAbilityActive = 1u << 4,
    kActorFlagIsPlayer = 1u << 5
};

enum class WeaponFamily : uint8_t {
    Assault = 0,
    Smg = 1,
    Shotgun = 2,
    Sniper = 3,
    Lmg = 4
};

enum class FireMode : uint8_t {
    Auto = 0,
    Semi = 1
};

enum class ReloadInterruptPolicy : uint8_t {
    None = 0,
    Move = 1
};

enum class AbilityEffectType : uint8_t {
    HearingBoost = 0,
    ReloadSpreadBoost = 1,
    DamageReduction = 2,
    RangeVisionBoost = 3,
    StealthNoise = 4
};

enum class AbilityCancelPolicy : uint8_t {
    None = 0,
    OnFire = 1
};

enum class LootKind : uint8_t {
    Ammo = 0,
    Health = 1,
    Armor = 2,
    Weapon = 3,
    Coin = 4
};

enum class SoundType : uint16_t {
    Footstep = 0,
    Fire = 1,
    Reload = 2,
    Ability = 3,
    Door = 4,
    Objective = 5,
    Explosion = 6
};

enum class MatchPhase : uint8_t {
    Intro = 0,
    Active = 1,
    Victory = 2,
    Defeat = 3
};

enum class ZoneStage : uint8_t {
    Inactive = 0,
    Waiting = 1,
    Shrinking = 2,
    Finished = 3
};

enum class ObjectiveKind : uint8_t {
    RelayHold = 0,
    RetrieveCache = 1,
    ExtractZone = 2
};

enum class InteractKind : uint8_t {
    None = 0,
    RelayHold = 1,
    DoorToggle = 2,
    ContainerOpen = 3,
    WeaponPickup = 4,
    CacheRetrieve = 5
};

struct WeaponSlotRuntime {
    uint16_t weapon_index = 0;
    uint16_t mag_ammo = 0;
    uint16_t reserve_ammo = 0;
    bool valid = false;
};

struct ActorModifiers {
    float speed_mult = 1.0f;
    float noise_mult = 1.0f;
    float hearing_mult = 1.0f;
    float reload_mult = 1.0f;
    float spread_mult = 1.0f;
    float damage_taken_mult = 1.0f;
    float vision_range_mult = 1.0f;
    float weapon_range_mult = 1.0f;
};

struct ActorInput {
    Vec2 move{};
    Vec2 aim{};
    bool aim_active = false;
    bool fire_held = false;
    bool fire_pressed = false;
    bool reload_pressed = false;
    bool ability_pressed = false;
    bool interact_pressed = false;
    bool interact_held = false;
    bool swap_pressed = false;
};

struct ActorRuntime {
    uint32_t entity_id = 0;
    uint16_t generation = 1;
    ActorKind kind = ActorKind::Bot;
    uint16_t hero_index = 0;
    uint16_t hero_level = 1;
    uint16_t weapon_levels[2] = {1, 1};
    uint16_t cosmetic_index = 0;
    uint16_t faction_id = 0;
    uint16_t ai_profile_index = 0;

    Vec2 position{};
    Vec2 prev_position{};
    Vec2 velocity{};
    float facing_radians = 0.0f;
    float move_angle = 0.0f;
    float move_ratio = 0.0f;

    float hp = 100.0f;
    float max_hp = 100.0f;
    float armor = 0.0f;
    float max_armor = 50.0f;

    WeaponSlotRuntime slots[2]{};
    uint8_t active_slot = 0;

    uint32_t next_fire_tick = 0;
    uint32_t reload_start_tick = 0;
    uint32_t reload_end_tick = 0;
    bool is_reloading = false;
    uint32_t swap_end_tick = 0;
    float current_spread_rad = 0.0f;

    bool ability_active = false;
    uint32_t ability_end_tick = 0;
    uint32_t ability_ready_tick = 0;

    uint32_t next_footstep_tick = 0;
    uint32_t last_fire_tick = 0;
    bool has_fired_recently = false;

    uint32_t flags = 0;
    uint16_t eliminations = 0;
    float damage_dealt = 0.0f;
    uint32_t coins_picked = 0;

    ActorModifiers modifiers{};
    ActorInput input{};
    bool active = false;
};

struct BotAIState {
    AIState state = AIState::Idle;
    uint32_t state_enter_tick = 0;
    uint32_t next_decision_tick = 0;
    uint32_t target_entity_id = 0;
    uint32_t first_sight_tick = 0;
    bool has_target_sight = false;

    Vec2 last_known_position{};
    uint32_t last_known_tick = 0;
    float perception_confidence = 0.0f;
    bool has_memory = false;

    Vec2 investigate_position{};
    bool has_sound_target = false;

    Vec2 move_goal{};
    bool has_move_goal = false;
    uint32_t patrol_index = 0;

    // Cached path
    std::array<Vec2, kMaxPathNodes> path_points{};
    uint16_t path_count = 0;
    uint16_t path_cursor = 0;
    Vec2 path_goal_cached{};
    uint32_t path_map_version = 0;
    bool path_pending = false;

    float aim_target_angle = 0.0f;
    float aim_error_offset = 0.0f;
    uint32_t cover_end_tick = 0;
    uint32_t search_end_tick = 0;
    uint32_t idle_end_tick = 0;
};

struct BulletRuntime {
    uint32_t bullet_id = 0;
    uint32_t owner_entity_id = 0;
    uint16_t owner_faction = 0;
    uint16_t weapon_index = 0;
    WeaponFamily family = WeaponFamily::Assault;
    Vec2 position{};
    Vec2 prev_position{};
    Vec2 velocity{};
    float angle = 0.0f;
    float damage = 0.0f;
    float remaining_range = 0.0f;
    uint32_t spawn_tick = 0;
    bool active = false;
};

struct SoundEvent {
    uint32_t event_id = 0;
    uint32_t source_entity_id = 0;
    Vec2 position{};
    float intensity = 0.0f;
    float radius = 0.0f;
    uint32_t created_tick = 0;
    SoundType sound_type = SoundType::Footstep;
    uint16_t faction_id = 0;
    bool valid = false;
};

struct SoundClue {
    float dir_x = 0.0f;
    float dir_y = 0.0f;
    float intensity01 = 0.0f;
    float age01 = 0.0f;
};

struct LootRuntime {
    uint32_t entity_id = 0;
    uint16_t generation = 1;
    LootKind kind = LootKind::Ammo;
    uint16_t def_index = 0;  // weapon_index or weapon_family for ammo
    Vec2 position{};
    uint16_t amount = 0;
    uint16_t reserve_amount = 0;  // used when dropped weapon has reserve
    bool active = false;
};

struct ObjectiveState {
    ObjectiveKind kind = ObjectiveKind::RelayHold;
    Vec2 position{};
    float progress = 0.0f;  // 0..1
    bool completed = false;
};

}  // namespace ashline
