#pragma once

#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/types.hpp"
#include "systems/sound_system.hpp"

#include <cstdint>

namespace ashline {

class AbilitySystem {
public:
    static void update_actor(
        ActorRuntime& actor,
        const MatchSetup& setup,
        SoundSystem& sounds,
        EventQueue& events,
        uint32_t tick);

    static void cancel_on_fire(
        ActorRuntime& actor,
        const MatchSetup& setup,
        EventQueue& events);
};

}  // namespace ashline
