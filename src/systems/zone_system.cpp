#include "systems/zone_system.hpp"

#include "systems/damage_system.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

void ZoneSystem::reset(const MatchSetup& setup, const GridWorld& grid, Pcg32& zone_rng) {
    enabled_ = setup.zone_enabled && setup.zone_phase_count > 0;
    const Vec2 map_center = {grid.world_width() * 0.5f, grid.world_height() * 0.5f};
    current_center_ = map_center;
    start_center_ = map_center;
    target_center_ = map_center;
    current_radius_ = setup.zone_start_radius;
    start_radius_ = setup.zone_start_radius;
    target_radius_ = setup.zone_start_radius;
    current_dps_ = 0.0f;
    phase_index_ = 0;
    stage_start_tick_ = 0;
    stage_end_tick_ = 0;

    if (!enabled_) {
        stage_ = ZoneStage::Inactive;
        return;
    }

    begin_phase(setup, grid, zone_rng, 0, 0, nullptr);
}

Vec2 ZoneSystem::pick_target_center(
    const GridWorld& grid,
    Pcg32& rng,
    Vec2 prev_center,
    float prev_radius,
    float next_radius) const {
    const float max_offset = std::max(0.0f, prev_radius - next_radius);
    const float margin = grid.cell_size() * 4.0f;
    const float min_x = margin;
    const float max_x = std::max(min_x, grid.world_width() - margin);
    const float min_y = margin;
    const float max_y = std::max(min_y, grid.world_height() - margin);

    for (int attempt = 0; attempt < 24; ++attempt) {
        const float r = max_offset * std::sqrt(rng.next_float01()) * 0.65f;
        const float a = rng.range_float(-kPi, kPi);
        Vec2 cand = prev_center + from_angle(a) * r;
        cand.x = clampf(cand.x, min_x, max_x);
        cand.y = clampf(cand.y, min_y, max_y);
        const CellCoord cc = grid.world_to_cell(cand);
        if (grid.is_walkable(cc.x, cc.y)) {
            return cand;
        }
    }
    return prev_center;
}

void ZoneSystem::begin_phase(
    const MatchSetup& setup,
    const GridWorld& grid,
    Pcg32& zone_rng,
    uint16_t idx,
    uint32_t tick,
    EventQueue* events) {
    if (idx >= setup.zone_phase_count) {
        stage_ = ZoneStage::Finished;
        return;
    }
    phase_index_ = idx;
    const ZonePhaseDef& ph = setup.zone_phases[idx];
    start_center_ = current_center_;
    start_radius_ = current_radius_;
    target_radius_ = ph.target_radius;
    target_center_ = ph.has_target_center
                         ? ph.target_center
                         : pick_target_center(grid, zone_rng, current_center_, current_radius_, target_radius_);
    current_dps_ = ph.damage_per_second;
    stage_ = ZoneStage::Waiting;
    stage_start_tick_ = tick;
    stage_end_tick_ = tick + ms_to_ticks(ph.wait_ms, setup.sim.tick_rate);

    if (events) {
        events->push(SimEventType::ZonePhase, target_center_.x, target_center_.y, static_cast<float>(phase_index_), target_radius_, static_cast<float>(stage_));
    }
}

void ZoneSystem::step(
    const MatchSetup& setup,
    const GridWorld& grid,
    std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    EventQueue& events,
    Pcg32& zone_rng,
    uint32_t tick,
    float dt) {
    if (!enabled_) {
        return;
    }

    const ZonePhaseDef& ph = setup.zone_phases[phase_index_];

    if (stage_ == ZoneStage::Waiting && tick >= stage_end_tick_) {
        stage_ = ZoneStage::Shrinking;
        stage_start_tick_ = tick;
        stage_end_tick_ = tick + std::max(1u, ms_to_ticks(ph.shrink_ms, setup.sim.tick_rate));
        start_center_ = current_center_;
        start_radius_ = current_radius_;
        events.push(SimEventType::ZonePhase, target_center_.x, target_center_.y, static_cast<float>(phase_index_), target_radius_, static_cast<float>(stage_));
    }

    if (stage_ == ZoneStage::Shrinking) {
        const uint32_t span = std::max(1u, stage_end_tick_ - stage_start_tick_);
        const float t = clampf(static_cast<float>(tick - stage_start_tick_) / static_cast<float>(span), 0.0f, 1.0f);
        current_center_ = start_center_ + (target_center_ - start_center_) * t;
        current_radius_ = start_radius_ + (target_radius_ - start_radius_) * t;
        if (tick >= stage_end_tick_) {
            current_center_ = target_center_;
            current_radius_ = target_radius_;
            if (phase_index_ + 1 < setup.zone_phase_count) {
                begin_phase(setup, grid, zone_rng, phase_index_ + 1, tick, &events);
            } else {
                stage_ = ZoneStage::Finished;
            }
        }
    }

    // Outside-zone damage using simulation time dt (ignores armor)
    if (current_dps_ > 0.0f) {
        const float dmg = current_dps_ * dt;
        for (uint32_t i = 0; i < actor_count; ++i) {
            ActorRuntime& a = actors[i];
            if (!a.active || (a.flags & kActorFlagAlive) == 0) {
                continue;
            }
            if (!is_inside_safe(a.position)) {
                const float saved_armor = a.armor;
                const float saved_mult = a.modifiers.damage_taken_mult;
                a.armor = 0.0f;
                a.modifiers.damage_taken_mult = 1.0f;
                DamageSystem::apply_damage(a, nullptr, dmg, 1.0f, 1.0f, 1, setup.sim, events);
                a.armor = saved_armor;
                a.modifiers.damage_taken_mult = saved_mult;
            }
        }
    }
}

float ZoneSystem::stage_time_remaining_sec(uint32_t tick, uint32_t tick_rate) const {
    if (stage_ == ZoneStage::Inactive || stage_ == ZoneStage::Finished || tick >= stage_end_tick_) {
        return 0.0f;
    }
    return static_cast<float>(stage_end_tick_ - tick) / static_cast<float>(std::max(1u, tick_rate));
}

bool ZoneSystem::is_inside_safe(Vec2 pos) const {
    if (!enabled_) {
        return true;
    }
    return distance_sq(pos, current_center_) <= current_radius_ * current_radius_;
}

}  // namespace ashline
