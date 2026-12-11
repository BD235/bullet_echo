#pragma once

#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/grid_world.hpp"
#include "core/rng.hpp"
#include "core/types.hpp"
#include "systems/projectile_system.hpp"
#include "systems/sound_system.hpp"

#include <array>
#include <cstdint>

namespace ashline {

class WeaponSystem {
public:
    static void update_actor(
        ActorRuntime& actor,
        const MatchSetup& setup,
        const GridWorld& grid,
        const uint8_t faction_hostile[kMaxFactions][kMaxFactions],
        const std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        ProjectileSystem& projectiles,
        SoundSystem& sounds,
        EventQueue& events,
        Pcg32& combat_rng,
        uint32_t tick,
        float dt);
};

}  // namespace ashline
