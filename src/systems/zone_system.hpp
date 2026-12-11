#pragma once

#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/grid_world.hpp"
#include "core/rng.hpp"
#include "core/types.hpp"

#include <array>
#include <cstdint>

namespace ashline {

class ZoneSystem {
public:
    void reset(const MatchSetup& setup, const GridWorld& grid, Pcg32& zone_rng);

    void step(
        const MatchSetup& setup,
        const GridWorld& grid,
        std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        EventQueue& events,
        Pcg32& zone_rng,
        uint32_t tick,
        float dt);

    bool enabled() const { return enabled_; }
    ZoneStage stage() const { return stage_; }
    uint16_t phase_index() const { return phase_index_; }
    Vec2 current_center() const { return current_center_; }
    float current_radius() const { return current_radius_; }
    Vec2 target_center() const { return target_center_; }
    float target_radius() const { return target_radius_; }
    float current_dps() const { return current_dps_; }
    float stage_time_remaining_sec(uint32_t tick, uint32_t tick_rate) const;
    bool is_inside_safe(Vec2 pos) const;

private:
    void begin_phase(const MatchSetup& setup, const GridWorld& grid, Pcg32& zone_rng, uint16_t idx, uint32_t tick, EventQueue* events);
    Vec2 pick_target_center(const GridWorld& grid, Pcg32& rng, Vec2 prev_center, float prev_radius, float next_radius) const;

    bool enabled_ = false;
    ZoneStage stage_ = ZoneStage::Inactive;
    uint16_t phase_index_ = 0;

    Vec2 start_center_{};
    float start_radius_ = 1500.0f;
    Vec2 current_center_{};
    float current_radius_ = 1500.0f;
    Vec2 target_center_{};
    float target_radius_ = 900.0f;
    float current_dps_ = 0.0f;

    uint32_t stage_start_tick_ = 0;
    uint32_t stage_end_tick_ = 0;
};

}  // namespace ashline
