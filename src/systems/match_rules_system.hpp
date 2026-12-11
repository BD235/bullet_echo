#pragma once

#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/grid_world.hpp"
#include "core/types.hpp"
#include "systems/sound_system.hpp"

#include <array>
#include <cstdint>

namespace ashline {

class MatchRulesSystem {
public:
    void reset(const MatchSetup& setup, const GridWorld& grid);

    // Returns true if survival wants to spawn a wave this tick (out_wave_count, out_profile)
    void step(
        const MatchSetup& setup,
        const GridWorld& grid,
        std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        SoundSystem& sounds,
        EventQueue& events,
        uint32_t tick,
        float dt,
        bool& out_spawn_wave,
        uint16_t& out_wave_bot_count,
        uint16_t& out_wave_profile);

    MatchPhase phase() const { return phase_; }
    uint16_t player_rank() const { return player_rank_; }
    uint16_t alive_count() const { return alive_count_; }
    uint16_t current_wave() const { return current_wave_; }
    uint16_t total_waves() const { return total_waves_; }
    uint16_t active_objective_index() const { return active_objective_index_; }
    uint16_t objective_count() const { return objective_count_; }
    const ObjectiveState* active_objective() const {
        return (active_objective_index_ < objective_count_) ? &objectives_[active_objective_index_] : nullptr;
    }

private:
    MatchPhase phase_ = MatchPhase::Intro;
    uint32_t intro_end_tick_ = 0;
    uint16_t player_rank_ = 1;
    uint16_t alive_count_ = 0;

    // Survival
    uint16_t current_wave_ = 0;
    uint16_t total_waves_ = 0;
    bool in_intermission_ = false;
    uint32_t next_wave_tick_ = 0;

    // Mission
    std::array<ObjectiveState, kMaxObjectives> objectives_{};
    uint16_t objective_count_ = 0;
    uint16_t active_objective_index_ = 0;
    uint32_t last_relay_sound_tick_ = 0;
};

}  // namespace ashline
