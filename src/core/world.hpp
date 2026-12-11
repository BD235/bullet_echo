#pragma once

#include "ai/ai_system.hpp"
#include "ai/pathfinding.hpp"
#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/grid_world.hpp"
#include "core/perf_counters.hpp"
#include "core/rng.hpp"
#include "core/types.hpp"
#include "systems/ability_system.hpp"
#include "systems/loot_system.hpp"
#include "systems/match_rules_system.hpp"
#include "systems/movement_system.hpp"
#include "systems/projectile_system.hpp"
#include "systems/sound_system.hpp"
#include "systems/visibility_system.hpp"
#include "systems/weapon_system.hpp"
#include "systems/zone_system.hpp"

#include <array>
#include <cstdint>
#include <string>

namespace ashline {

class SimulationWorld {
public:
    bool setup(
        const MatchSetup& cfg,
        const char* const* map_rows,
        uint16_t row_count,
        uint16_t col_count,
        std::string& out_error);

    void set_player_input(Vec2 move, Vec2 aim, bool aim_active, uint32_t buttons_bitmask);
    uint32_t step(float delta);
    void tick();

    float get_interpolation_alpha() const;
    uint64_t get_state_hash() const;

    bool is_initialized() const { return initialized_; }
    uint32_t tick_count() const { return tick_; }
    uint32_t match_time_ms() const;
    uint32_t survival_time_ms() const { return survival_time_ms_; }

    const MatchSetup& setup_cfg() const { return setup_; }
    const GridWorld& grid() const { return grid_; }
    const std::array<ActorRuntime, kMaxActors>& actors() const { return actors_; }
    uint32_t actor_count() const { return actor_count_; }
    const std::array<BotAIState, kMaxBots>& bot_ai() const { return bot_ai_; }
    const ProjectileSystem& projectiles() const { return projectiles_; }
    const LootSystem& loot() const { return loot_; }
    const SoundSystem& sounds() const { return sounds_; }
    const ZoneSystem& zone() const { return zone_; }
    const MatchRulesSystem& match_rules() const { return match_rules_; }
    const FovCache& fov_cache() const { return fov_cache_; }
    const PerfCounters& perf() const { return perf_; }
    EventQueue& events() { return events_; }
    const EventQueue& events() const { return events_; }

    InteractKind player_interact_hint() const;

    // Debug/testing helpers
    bool debug_force_spawn_projectile(Vec2 pos, Vec2 vel, float damage, float range);
    void debug_set_actor_pos(uint32_t idx, Vec2 pos, float facing);
    void debug_set_ai_enabled(bool enabled) { debug_ai_enabled_ = enabled; }
    void debug_refill_player();
    void debug_prepare_player_reload();
    void debug_set_player_loadout(int32_t primary_weapon_idx, int32_t alt_weapon_idx, int32_t cosmetic_idx);
    void debug_set_player_hero(int32_t hero_idx);
    void debug_apply_player_tuning(
        float move_speed,
        float fov_deg,
        float vision_range,
        float noise_mult,
        float max_hp,
        float max_armor,
        float fire_rate_mult,
        float reload_speed_mult,
        float spread_mult,
        float projectile_speed,
        bool aim_assist,
        bool auto_fire,
        bool god_mode,
        bool infinite_ammo,
        bool instant_ability);

private:
    void init_actor(
        uint32_t slot_idx,
        ActorKind kind,
        uint16_t hero_idx,
        uint16_t hero_level,
        uint16_t w0_idx,
        uint16_t w0_level,
        uint16_t w1_idx,
        uint16_t w1_level,
        uint16_t cosmetic_idx,
        uint16_t faction_id,
        uint16_t ai_profile,
        Vec2 pos,
        float facing);

    void spawn_survival_wave(uint16_t count, uint16_t ai_profile_idx);

    bool initialized_ = false;
    bool debug_ai_enabled_ = true;
    bool debug_god_mode_ = false;
    bool debug_infinite_ammo_ = false;
    bool debug_instant_ability_ = false;
    MatchSetup setup_{};
    std::array<HeroDef, kMaxHeroes> base_heroes_{};
    std::array<WeaponDef, kMaxWeapons> base_weapons_{};
    GridWorld grid_{};

    Pcg32 ai_rng_{};
    Pcg32 combat_rng_{};
    Pcg32 loot_rng_{};
    Pcg32 zone_rng_{};

    uint8_t faction_hostile_[kMaxFactions][kMaxFactions]{};

    std::array<ActorRuntime, kMaxActors> actors_{};
    uint32_t actor_count_ = 0;
    std::array<BotAIState, kMaxBots> bot_ai_{};

    ProjectileSystem projectiles_{};
    SoundSystem sounds_{};
    LootSystem loot_{};
    ZoneSystem zone_{};
    MatchRulesSystem match_rules_{};
    AISystem ai_{};
    PathfindingSystem pathfinder_{};
    EventQueue events_{};
    FovCache fov_cache_{};
    PerfCounters perf_{};

    uint32_t tick_ = 0;
    float accumulator_ = 0.0f;
    uint32_t survival_time_ms_ = 0;

    // Player input state with edge latching across sub-ticks
    Vec2 pending_move_{};
    Vec2 pending_aim_{};
    bool pending_aim_active_ = false;
    uint32_t current_buttons_ = 0;
    uint32_t prev_buttons_ = 0;
    uint32_t latched_edges_ = 0;
};

}  // namespace ashline
