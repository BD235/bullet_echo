#pragma once

#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/grid_world.hpp"
#include "core/types.hpp"

#include <array>
#include <cstdint>

namespace ashline {

class ProjectileSystem {
public:
    void reset();

    bool spawn(
        uint32_t owner_entity_id,
        uint16_t owner_faction,
        uint16_t weapon_index,
        WeaponFamily family,
        Vec2 pos,
        Vec2 velocity,
        float angle,
        float damage,
        float max_range,
        uint32_t tick);

    void step(
        const GridWorld& grid,
        const MatchSetup& setup,
        const uint8_t faction_hostile[kMaxFactions][kMaxFactions],
        std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        EventQueue& events,
        float dt);

    uint32_t active_count() const { return active_count_; }
    uint32_t overflow_count() const { return overflow_count_; }
    const std::array<BulletRuntime, kMaxProjectiles>& bullets() const { return bullets_; }

private:
    std::array<BulletRuntime, kMaxProjectiles> bullets_{};
    uint32_t next_bullet_id_ = 1;
    uint32_t active_count_ = 0;
    uint32_t overflow_count_ = 0;
};

}  // namespace ashline
