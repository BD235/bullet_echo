#pragma once

#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/grid_world.hpp"
#include "core/rng.hpp"
#include "core/types.hpp"

#include <array>
#include <cstdint>

namespace ashline {

class SoundSystem {
public:
    void reset();

    void emit(
        uint32_t source_entity_id,
        uint16_t faction_id,
        Vec2 position,
        float intensity,
        SoundType type,
        uint32_t tick,
        const SimConfig& cfg);

    bool can_hear(
        const SoundEvent& ev,
        Vec2 listener_pos,
        float hearing_mult,
        const GridWorld& grid,
        const SimConfig& cfg,
        float& out_effective_radius,
        float& out_dist) const;

    static Vec2 estimate_sound_position(
        Vec2 true_pos,
        float dist,
        float effective_radius,
        float precision_px,
        Pcg32& rng);

    void update_player_clues(
        const ActorRuntime& player,
        const std::array<ActorRuntime, kMaxActors>& actors,
        uint32_t actor_count,
        const uint8_t faction_hostile[kMaxFactions][kMaxFactions],
        const GridWorld& grid,
        const SimConfig& cfg,
        uint32_t tick);

    uint32_t active_event_count(uint32_t tick, uint32_t max_age_ticks) const;

    const std::array<SoundEvent, kMaxSounds>& events() const { return events_; }
    uint32_t clue_count() const { return clue_count_; }
    const std::array<SoundClue, kMaxSoundClues>& clues() const { return clues_; }

private:
    std::array<SoundEvent, kMaxSounds> events_{};
    uint32_t write_index_ = 0;
    uint32_t next_event_id_ = 1;

    std::array<SoundClue, kMaxSoundClues> clues_{};
    uint32_t clue_count_ = 0;
};

}  // namespace ashline
