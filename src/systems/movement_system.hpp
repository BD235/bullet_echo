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

class MovementSystem {
public:
    static void update_actor(
        ActorRuntime& actor,
        const MatchSetup& setup,
        const GridWorld& grid,
        SoundSystem& sounds,
        EventQueue& events,
        uint32_t tick,
        float dt);

    static void resolve_actor_separations(
        std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        const GridWorld& grid,
        float radius);
};

}  // namespace ashline
