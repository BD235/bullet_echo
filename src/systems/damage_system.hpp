#pragma once

#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/types.hpp"

#include <cstdint>

namespace ashline {

class DamageSystem {
public:
    static float apply_damage(
        ActorRuntime& victim,
        ActorRuntime* attacker,
        float base_damage,
        float dist_mult,
        float hit_mult,
        uint16_t weapon_level,
        const SimConfig& cfg,
        EventQueue& events);
};

}  // namespace ashline
