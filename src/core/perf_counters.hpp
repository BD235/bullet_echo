#pragma once

#include <cstdint>

namespace ashline {

struct PerfCounters {
    uint64_t total_ticks = 0;
    double last_tick_ms = 0.0;
    double last_ai_ms = 0.0;
    double last_path_ms = 0.0;
    double last_fov_ms = 0.0;
    double max_tick_ms = 0.0;

    uint32_t active_actors = 0;
    uint32_t active_projectiles = 0;
    uint32_t active_loot = 0;
    uint32_t active_sounds = 0;
    uint32_t fov_ray_count = 0;
    uint32_t path_searches_last_tick = 0;

    uint32_t projectile_overflow_count = 0;
    uint32_t loot_overflow_count = 0;
    uint32_t event_overflow_count = 0;
    uint32_t dropped_time_events = 0;
};

}  // namespace ashline
