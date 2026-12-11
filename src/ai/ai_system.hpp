#pragma once

#include "ai/pathfinding.hpp"
#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/grid_world.hpp"
#include "core/rng.hpp"
#include "core/types.hpp"
#include "systems/loot_system.hpp"
#include "systems/sound_system.hpp"
#include "systems/zone_system.hpp"

#include <array>
#include <cstdint>

namespace ashline {

class AISystem {
public:
    void reset(std::array<BotAIState, kMaxBots>& bot_ai);

    void step(
        const MatchSetup& setup,
        const GridWorld& grid,
        const uint8_t faction_hostile[kMaxFactions][kMaxFactions],
        std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        std::array<BotAIState, kMaxBots>& bot_ai,
        const SoundSystem& sounds,
        const LootSystem& loot,
        const ZoneSystem& zone,
        PathfindingSystem& pathfinder,
        Pcg32& ai_rng,
        uint32_t tick);

private:
    static void transition_state(
        ActorRuntime& bot,
        BotAIState& ai,
        AIState next,
        const AIProfileDef& profile,
        const MatchSetup& setup,
        const GridWorld& grid,
        const ZoneSystem& zone,
        Pcg32& rng,
        uint32_t tick);

    static Vec2 pick_explore_point(
        const GridWorld& grid,
        const ZoneSystem& zone,
        Pcg32& rng);

    static bool find_cover_point(
        const GridWorld& grid,
        Vec2 bot_pos,
        Vec2 threat_pos,
        Vec2& out_cover);

    static void update_bot_steering(
        ActorRuntime& bot,
        BotAIState& ai,
        const GridWorld& grid,
        const MatchSetup& setup,
        PathfindingSystem& pathfinder,
        uint32_t bot_slot,
        uint32_t tick);
};

}  // namespace ashline
