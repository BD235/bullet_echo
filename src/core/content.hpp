#pragma once

#include "core/constants.hpp"
#include "core/math.hpp"
#include "core/types.hpp"

#include <array>
#include <cstdint>

namespace ashline {

struct SimConfig {
    uint32_t tick_rate = kTickRate;
    float cell_size = 32.0f;
    float actor_radius = 13.0f;
    float noise_radius_scale = 12.0f;
    float wall_sound_atten = 0.5f;
    float door_sound_atten = 0.7f;
    uint32_t max_sound_walls = 3;
    float bush_reveal_distance = 96.0f;
    uint32_t fire_reveal_ms = 1000;
    uint32_t last_known_marker_ms = 2000;
    uint32_t sound_clue_lifetime_ms = 1500;
    uint32_t footstep_interval_ms = 350;
    float reload_interrupt_move_threshold = 0.9f;
    uint32_t swap_ms = 300;
    float armor_max = 50.0f;
    float armor_absorb = 0.5f;
    float aim_assist_deg = 8.0f;
    float auto_fire_deg = 5.0f;
    float hero_hp_per_level = 3.0f;
    float weapon_dmg_per_level = 0.02f;
    float interact_radius = 48.0f;
    float pickup_radius = 22.0f;
    float extraction_radius = 64.0f;
    uint32_t relay_hold_ms = 3000;
    uint32_t wave_intermission_ms = 5000;
    uint32_t intro_duration_ms = 3000;
};

struct WeaponDef {
    char id[48]{};
    WeaponFamily family = WeaponFamily::Assault;
    FireMode fire_mode = FireMode::Auto;
    float base_damage = 14.0f;
    uint32_t fire_interval_ms = 110;
    uint16_t magazine_size = 30;
    uint16_t reserve_capacity = 120;
    uint32_t reload_ms = 1900;
    float projectile_speed = 1800.0f;
    float effective_range = 650.0f;
    float spread_min_rad = 1.5f * kDegToRad;
    float spread_max_rad = 6.0f * kDegToRad;
    float recoil_rad = 0.6f * kDegToRad;
    float sound_intensity = 60.0f;
    uint8_t pellets = 1;
    float move_speed_multiplier = 1.0f;
    ReloadInterruptPolicy reload_interrupt = ReloadInterruptPolicy::Move;
    uint16_t pickup_ammo = 30;
    float muzzle_offset = 18.0f;
};

struct AbilityDef {
    char id[48]{};
    uint32_t duration_ms = 4000;
    uint32_t cooldown_ms = 18000;
    AbilityEffectType effect_type = AbilityEffectType::HearingBoost;
    float effect_magnitude = 1.6f;
    float sound_intensity = 15.0f;
    bool visibility_effect = false;
    AbilityCancelPolicy cancel_policy = AbilityCancelPolicy::None;
};

struct HeroDef {
    char id[48]{};
    float base_hp = 100.0f;
    float movement_speed = 210.0f;
    float fov_radians = 90.0f * kDegToRad;
    float vision_range = 600.0f;
    float noise_multiplier = 1.0f;
    float armor_value = 0.0f;
    uint16_t primary_weapon_index = 0;
    uint16_t alternate_weapon_index = 1;
    uint16_t ability_index = 0;
    uint16_t upgrade_cap = 5;
};

struct AIProfileDef {
    char id[32]{};
    uint32_t decision_interval_ms = 200;
    float aim_error_rad = 5.0f * kDegToRad;
    float hearing_multiplier = 1.0f;
    uint32_t memory_duration_ms = 6000;
    uint32_t search_duration_ms = 8000;
    float cover_preference = 0.4f;
    float aggression = 0.6f;
    float loot_priority = 0.5f;
    uint32_t reaction_time_ms = 300;
    float sound_precision_px = 110.0f;
};

struct ZonePhaseDef {
    uint16_t phase_index = 0;
    uint32_t wait_ms = 40000;
    uint32_t shrink_ms = 25000;
    bool has_target_center = false;
    Vec2 target_center{};
    float target_radius = 900.0f;
    float damage_per_second = 2.0f;
};

struct LootTableEntry {
    LootKind kind = LootKind::Ammo;
    uint16_t def_index = 0;  // weapon_index or family
    uint16_t amount = 0;
    uint32_t weight = 10;
};

struct WaveDef {
    uint16_t bot_count = 3;
    uint16_t ai_profile_index = 1;
};

struct MatchSetup {
    uint64_t seed = 1;
    GameMode mode = GameMode::BattleRoyale;
    uint16_t player_hero_index = 0;
    uint16_t player_primary_weapon = 0;
    uint16_t player_alt_weapon = 1;
    uint16_t player_hero_level = 1;
    uint16_t player_primary_level = 1;
    uint16_t player_alt_level = 1;
    uint16_t player_cosmetic_index = 0;

    uint16_t bot_count = 15;
    uint16_t default_ai_profile = 1;
    float aim_sensitivity = 1.0f;
    bool aim_assist = true;
    bool auto_fire = false;

    bool zone_enabled = true;
    float zone_start_radius = 1500.0f;

    uint16_t map_width = 0;
    uint16_t map_height = 0;

    SimConfig sim{};

    std::array<WeaponDef, kMaxWeapons> weapons{};
    uint16_t weapon_count = 0;

    std::array<AbilityDef, kMaxAbilities> abilities{};
    uint16_t ability_count = 0;

    std::array<HeroDef, kMaxHeroes> heroes{};
    uint16_t hero_count = 0;

    std::array<AIProfileDef, kMaxAiProfiles> ai_profiles{};
    uint16_t ai_profile_count = 0;

    std::array<ZonePhaseDef, kMaxZonePhases> zone_phases{};
    uint16_t zone_phase_count = 0;

    std::array<LootTableEntry, kMaxLootTableEntries> loot_table{};
    uint16_t loot_table_count = 0;
    uint32_t loot_total_weight = 0;

    std::array<WaveDef, kMaxWaves> waves{};
    uint16_t wave_count = 0;

    uint16_t mission_bot_count = 6;
    uint16_t mission_ai_profile = 1;
};

}  // namespace ashline
