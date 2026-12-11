#include "systems/sound_system.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

void SoundSystem::reset() {
    for (auto& ev : events_) {
        ev = SoundEvent{};
    }
    write_index_ = 0;
    next_event_id_ = 1;
    clue_count_ = 0;
}

void SoundSystem::emit(
    uint32_t source_entity_id,
    uint16_t faction_id,
    Vec2 position,
    float intensity,
    SoundType type,
    uint32_t tick,
    const SimConfig& cfg) {
    if (intensity <= 0.0f) {
        return;
    }
    SoundEvent& slot = events_[write_index_ % kMaxSounds];
    slot.event_id = next_event_id_++;
    slot.source_entity_id = source_entity_id;
    slot.faction_id = faction_id;
    slot.position = position;
    slot.intensity = intensity;
    slot.radius = intensity * cfg.noise_radius_scale;
    slot.created_tick = tick;
    slot.sound_type = type;
    slot.valid = true;
    ++write_index_;
}

bool SoundSystem::can_hear(
    const SoundEvent& ev,
    Vec2 listener_pos,
    float hearing_mult,
    const GridWorld& grid,
    const SimConfig& cfg,
    float& out_effective_radius,
    float& out_dist) const {
    if (!ev.valid) {
        return false;
    }
    const float max_possible = ev.radius * hearing_mult;
    const float d_sq = distance_sq(ev.position, listener_pos);
    if (d_sq > max_possible * max_possible) {
        return false;
    }

    uint32_t walls = 0;
    uint32_t doors = 0;
    grid.walls_between(ev.position, listener_pos, cfg.max_sound_walls, walls, doors);

    float atten = 1.0f;
    for (uint32_t i = 0; i < walls; ++i) atten *= cfg.wall_sound_atten;
    for (uint32_t i = 0; i < doors; ++i) atten *= cfg.door_sound_atten;

    out_effective_radius = max_possible * atten;
    out_dist = std::sqrt(d_sq);
    return out_dist <= out_effective_radius;
}

Vec2 SoundSystem::estimate_sound_position(
    Vec2 true_pos,
    float dist,
    float effective_radius,
    float precision_px,
    Pcg32& rng) {
    const float ratio = clampf(dist / std::max(1.0f, effective_radius), 0.0f, 1.0f);
    const float jitter = precision_px * ratio * rng.range_float(0.35f, 1.0f);
    const float angle = rng.range_float(-kPi, kPi);
    return true_pos + from_angle(angle) * jitter;
}

void SoundSystem::update_player_clues(
    const ActorRuntime& player,
    const std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    const uint8_t faction_hostile[kMaxFactions][kMaxFactions],
    const GridWorld& grid,
    const SimConfig& cfg,
    uint32_t tick) {
    clue_count_ = 0;
    if (!player.active || (player.flags & kActorFlagAlive) == 0) {
        return;
    }

    const uint32_t lifetime_ticks = std::max(1u, ms_to_ticks(cfg.sound_clue_lifetime_ms, cfg.tick_rate));

    // Keep track of strongest clues (up to kMaxSoundClues)
    struct Candidate {
        float score = 0.0f;
        SoundClue clue{};
    };
    std::array<Candidate, kMaxSoundClues> best{};
    uint32_t best_count = 0;

    for (uint32_t i = 0; i < kMaxSounds; ++i) {
        const SoundEvent& ev = events_[i];
        if (!ev.valid) {
            continue;
        }
        if (tick < ev.created_tick || (tick - ev.created_tick) > lifetime_ticks) {
            continue;
        }
        if (ev.source_entity_id == player.entity_id) {
            continue;
        }
        if (ev.faction_id < kMaxFactions && player.faction_id < kMaxFactions &&
            faction_hostile[player.faction_id][ev.faction_id] == 0 && ev.source_entity_id != 0) {
            continue;
        }

        // Do not emit sound clue if the source actor is currently visible to the player
        bool source_visible = false;
        if (ev.source_entity_id != 0) {
            for (uint32_t a = 0; a < actor_count; ++a) {
                if (actors[a].active && actors[a].entity_id == ev.source_entity_id) {
                    if ((actors[a].flags & kActorFlagVisibleToPlayer) != 0) {
                        source_visible = true;
                    }
                    break;
                }
            }
        }
        if (source_visible) {
            continue;
        }

        float eff_rad = 0.0f;
        float dist = 0.0f;
        if (!can_hear(ev, player.position, player.modifiers.hearing_mult, grid, cfg, eff_rad, dist)) {
            continue;
        }

        const Vec2 dir = (dist > 1e-3f) ? ((ev.position - player.position) / dist) : Vec2{1.0f, 0.0f};
        const float age01 = clampf(static_cast<float>(tick - ev.created_tick) / static_cast<float>(lifetime_ticks), 0.0f, 1.0f);
        const float intensity01 = clampf((ev.intensity / 100.0f) * (1.0f - 0.5f * (dist / std::max(1.0f, eff_rad))), 0.1f, 1.0f);
        const float score = intensity01 * (1.0f - age01);

        const Candidate cand{score, {dir.x, dir.y, intensity01, age01}};
        if (best_count < kMaxSoundClues) {
            best[best_count++] = cand;
        } else {
            uint32_t min_idx = 0;
            for (uint32_t j = 1; j < kMaxSoundClues; ++j) {
                if (best[j].score < best[min_idx].score) {
                    min_idx = j;
                }
            }
            if (cand.score > best[min_idx].score) {
                best[min_idx] = cand;
            }
        }
    }

    for (uint32_t i = 0; i < best_count; ++i) {
        clues_[i] = best[i].clue;
    }
    clue_count_ = best_count;
}

uint32_t SoundSystem::active_event_count(uint32_t tick, uint32_t max_age_ticks) const {
    uint32_t count = 0;
    for (uint32_t i = 0; i < kMaxSounds; ++i) {
        const SoundEvent& ev = events_[i];
        if (ev.valid && tick >= ev.created_tick && (tick - ev.created_tick) <= max_age_ticks) {
            ++count;
        }
    }
    return count;
}

}  // namespace ashline
