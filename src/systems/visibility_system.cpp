#include "systems/visibility_system.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

bool VisibilitySystem::is_target_visible(
    const GridWorld& grid,
    const MatchSetup& setup,
    uint32_t tick,
    const ActorRuntime& viewer,
    const ActorRuntime& target) {
    if (!viewer.active || (viewer.flags & kActorFlagAlive) == 0) {
        return false;
    }
    if (!target.active || (target.flags & kActorFlagAlive) == 0) {
        return false;
    }
    if (viewer.entity_id == target.entity_id) {
        return true;
    }
    if (viewer.hero_index >= setup.hero_count) {
        return false;
    }

    const HeroDef& hero = setup.heroes[viewer.hero_index];
    const float max_range = hero.vision_range * viewer.modifiers.vision_range_mult;
    const Vec2 delta = target.position - viewer.position;
    const float dist_sq = length_sq(delta);
    if (dist_sq > max_range * max_range) {
        return false;
    }

    const float dist = std::sqrt(dist_sq);
    if (dist > 1e-4f) {
        const float target_angle = std::atan2(delta.y, delta.x);
        const float diff = std::fabs(angle_diff(viewer.facing_radians, target_angle));
        const float half_fov = hero.fov_radians * 0.5f;
        // Inclusive boundary rule with small float tolerance
        if (diff > half_fov + 1e-4f) {
            return false;
        }
    }

    const RayHit hit = grid.raycast(viewer.position, target.position, kCellBlockVision);
    if (hit.hit) {
        return false;
    }

    // Bush concealment rule
    if (grid.is_concealed_at(target.position)) {
        const uint32_t fire_reveal_ticks = ms_to_ticks(setup.sim.fire_reveal_ms, setup.sim.tick_rate);
        const bool fired_recently = target.has_fired_recently && (tick - target.last_fire_tick) <= fire_reveal_ticks;
        if (dist > setup.sim.bush_reveal_distance && !fired_recently) {
            return false;
        }
    }

    return true;
}

void VisibilitySystem::update_player_fov_polygon(
    const GridWorld& grid,
    const Vec2& origin,
    float facing,
    float fov_rad,
    float range,
    uint32_t map_version,
    FovCache& cache) {
    if (cache.valid &&
        cache.map_version == map_version &&
        distance(origin, cache.origin) <= 2.0f &&
        std::fabs(angle_diff(facing, cache.facing)) <= 0.5f * kDegToRad &&
        std::fabs(range - cache.range) <= 1.0f &&
        std::fabs(fov_rad - cache.fov_rad) <= 0.001f) {
        return;
    }

    cache.origin = origin;
    cache.facing = facing;
    cache.fov_rad = fov_rad;
    cache.range = range;
    cache.map_version = map_version;
    cache.valid = true;

    std::array<float, kMaxFovRays> offsets{};
    uint32_t ray_count = 0;

    const float half_fov = clampf(fov_rad * 0.5f, 0.05f, kPi - 0.001f);
    const int32_t uniform_steps = clampi(static_cast<int32_t>(std::ceil(fov_rad * kRadToDeg)), 32, 140);

    for (int32_t i = 0; i <= uniform_steps && ray_count < kMaxFovRays; ++i) {
        const float t = static_cast<float>(i) / static_cast<float>(uniform_steps);
        offsets[ray_count++] = -half_fov + t * (2.0f * half_fov);
    }

    // Add corner rays (+/- 0.0005 rad) for vision-blocking cell corners inside cone & range
    const float cs = grid.cell_size();
    const float inv_cs = grid.inv_cell_size();
    const float range_sq = (range + cs * 1.5f) * (range + cs * 1.5f);
    const int32_t min_cx = clampi(static_cast<int32_t>(std::floor((origin.x - range) * inv_cs)) - 1, 0, grid.width() - 1);
    const int32_t max_cx = clampi(static_cast<int32_t>(std::floor((origin.x + range) * inv_cs)) + 1, 0, grid.width() - 1);
    const int32_t min_cy = clampi(static_cast<int32_t>(std::floor((origin.y - range) * inv_cs)) - 1, 0, grid.height() - 1);
    const int32_t max_cy = clampi(static_cast<int32_t>(std::floor((origin.y + range) * inv_cs)) + 1, 0, grid.height() - 1);

    for (int32_t cy = min_cy; cy <= max_cy && ray_count + 8 <= kMaxFovRays; ++cy) {
        for (int32_t cx = min_cx; cx <= max_cx && ray_count + 8 <= kMaxFovRays; ++cx) {
            if ((grid.cell_flags(cx, cy) & kCellBlockVision) == 0) {
                continue;
            }
            // Skip interior wall cells that have all 4 cardinal neighbors also blocking vision
            const bool interior =
                (grid.cell_flags(cx + 1, cy) & kCellBlockVision) != 0 &&
                (grid.cell_flags(cx - 1, cy) & kCellBlockVision) != 0 &&
                (grid.cell_flags(cx, cy + 1) & kCellBlockVision) != 0 &&
                (grid.cell_flags(cx, cy - 1) & kCellBlockVision) != 0;
            if (interior) {
                continue;
            }
            const float x0 = static_cast<float>(cx) * cs;
            const float y0 = static_cast<float>(cy) * cs;
            const Vec2 corners[4] = {{x0, y0}, {x0 + cs, y0}, {x0 + cs, y0 + cs}, {x0, y0 + cs}};
            for (int c = 0; c < 4 && ray_count + 2 <= kMaxFovRays; ++c) {
                const Vec2 d = corners[c] - origin;
                if (length_sq(d) > range_sq || length_sq(d) < 1.0f) {
                    continue;
                }
                const float off = angle_diff(facing, std::atan2(d.y, d.x));
                if (std::fabs(off) <= half_fov) {
                    offsets[ray_count++] = clampf(off - 0.0005f, -half_fov, half_fov);
                    offsets[ray_count++] = clampf(off + 0.0005f, -half_fov, half_fov);
                }
            }
        }
    }

    std::sort(offsets.begin(), offsets.begin() + ray_count);

    // Deduplicate near-identical offsets
    uint32_t unique_count = 0;
    for (uint32_t i = 0; i < ray_count; ++i) {
        if (unique_count == 0 || (offsets[i] - offsets[unique_count - 1]) > 1e-4f) {
            offsets[unique_count++] = offsets[i];
        }
    }

    cache.ray_count = unique_count;
    cache.points[0] = origin;
    uint32_t pt_count = 1;

    for (uint32_t i = 0; i < unique_count && pt_count < kMaxFovPolygonVerts; ++i) {
        const float ang = facing + offsets[i];
        const Vec2 dir = from_angle(ang);
        const Vec2 end = origin + dir * range;
        const RayHit hit = grid.raycast(origin, end, kCellBlockVision);
        if (hit.hit) {
            // Extend 12 px into wall face for visual readability only (gameplay LOS uses unextended raycast)
            const float hit_dist = distance(origin, hit.point);
            const float vis_dist = std::min(range, hit_dist + 12.0f);
            cache.points[pt_count++] = origin + dir * vis_dist;
        } else {
            cache.points[pt_count++] = end;
        }
    }

    cache.point_count = pt_count;
}

void VisibilitySystem::update_player_visibility_flags(
    const GridWorld& grid,
    const MatchSetup& setup,
    uint32_t tick,
    const ActorRuntime& player,
    std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    EventQueue& events) {
    for (uint32_t i = 0; i < actor_count; ++i) {
        ActorRuntime& a = actors[i];
        if (!a.active) {
            continue;
        }
        if (a.entity_id == player.entity_id) {
            if ((a.flags & kActorFlagAlive) != 0) {
                a.flags |= kActorFlagVisibleToPlayer;
            } else {
                a.flags &= ~kActorFlagVisibleToPlayer;
            }
            continue;
        }

        const bool was_visible = (a.flags & kActorFlagVisibleToPlayer) != 0;
        const bool now_visible = is_target_visible(grid, setup, tick, player, a);
        if (now_visible) {
            a.flags |= kActorFlagVisibleToPlayer;
        } else {
            a.flags &= ~kActorFlagVisibleToPlayer;
            if (was_visible && (a.flags & kActorFlagAlive) != 0) {
                events.push(SimEventType::LostSight, a.position.x, a.position.y, static_cast<float>(a.entity_id));
            }
        }
    }
}

}  // namespace ashline
