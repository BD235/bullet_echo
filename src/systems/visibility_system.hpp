#pragma once

#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/grid_world.hpp"
#include "core/types.hpp"

#include <array>
#include <cstdint>

namespace ashline {

struct FovCache {
    Vec2 origin{};
    float facing = 0.0f;
    float fov_rad = 0.0f;
    float range = 0.0f;
    uint32_t map_version = 0;
    bool valid = false;

    std::array<Vec2, kMaxFovPolygonVerts> points{};
    uint32_t point_count = 0;
    uint32_t ray_count = 0;
};

class VisibilitySystem {
public:
    static bool is_target_visible(
        const GridWorld& grid,
        const MatchSetup& setup,
        uint32_t tick,
        const ActorRuntime& viewer,
        const ActorRuntime& target);

    static void update_player_fov_polygon(
        const GridWorld& grid,
        const Vec2& origin,
        float facing,
        float fov_rad,
        float range,
        uint32_t map_version,
        FovCache& cache);

    static void update_player_visibility_flags(
        const GridWorld& grid,
        const MatchSetup& setup,
        uint32_t tick,
        const ActorRuntime& player,
        std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        EventQueue& events);
};

}  // namespace ashline
