#pragma once

#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/event_queue.hpp"
#include "core/grid_world.hpp"
#include "core/rng.hpp"
#include "core/types.hpp"
#include "systems/sound_system.hpp"

#include <array>
#include <cstdint>

namespace ashline {

class LootSystem {
public:
    void reset(const MatchSetup& setup, const GridWorld& grid, Pcg32& loot_rng);

    bool spawn_loot(LootKind kind, uint16_t def_index, Vec2 pos, uint16_t amount, uint16_t reserve_amount = 0);

    void step_auto_pickups(
        const MatchSetup& setup,
        std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        EventQueue& events);

    bool try_interact_door_or_container_or_weapon(
        ActorRuntime& actor,
        const MatchSetup& setup,
        GridWorld& grid,
        const std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        SoundSystem& sounds,
        EventQueue& events,
        Pcg32& loot_rng,
        uint32_t tick);

    InteractKind query_player_interact_hint(
        const ActorRuntime& player,
        const MatchSetup& setup,
        const GridWorld& grid,
        const ObjectiveState* active_objective) const;

    uint32_t active_count() const { return active_count_; }
    uint32_t overflow_count() const { return overflow_count_; }
    const std::array<LootRuntime, kMaxLoot>& items() const { return items_; }

private:
    const LootTableEntry& pick_table_entry(const MatchSetup& setup, Pcg32& rng) const;

    std::array<LootRuntime, kMaxLoot> items_{};
    uint16_t next_gen_ = 1;
    uint32_t active_count_ = 0;
    uint32_t overflow_count_ = 0;
};

}  // namespace ashline
