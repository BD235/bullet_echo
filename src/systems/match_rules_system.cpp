#include "systems/match_rules_system.hpp"

#include <algorithm>

namespace ashline {

void MatchRulesSystem::reset(const MatchSetup& setup, const GridWorld& grid) {
    phase_ = MatchPhase::Intro;
    intro_end_tick_ = ms_to_ticks(setup.sim.intro_duration_ms, setup.sim.tick_rate);
    player_rank_ = 1;
    alive_count_ = 1;
    current_wave_ = 0;
    total_waves_ = setup.wave_count;
    in_intermission_ = false;
    next_wave_tick_ = intro_end_tick_;

    objective_count_ = 0;
    active_objective_index_ = 0;
    last_relay_sound_tick_ = 0;

    if (setup.mode == GameMode::Mission) {
        if (grid.has_relay()) {
            objectives_[objective_count_++] = {ObjectiveKind::RelayHold, grid.relay_pos(), 0.0f, false};
        }
        if (grid.has_cache()) {
            objectives_[objective_count_++] = {ObjectiveKind::RetrieveCache, grid.cache_pos(), 0.0f, false};
        }
        if (grid.has_extraction()) {
            objectives_[objective_count_++] = {ObjectiveKind::ExtractZone, grid.extraction_pos(), 0.0f, false};
        }
    }
}

void MatchRulesSystem::step(
    const MatchSetup& setup,
    const GridWorld&,
    std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    SoundSystem& sounds,
    EventQueue& events,
    uint32_t tick,
    float dt,
    bool& out_spawn_wave,
    uint16_t& out_wave_bot_count,
    uint16_t& out_wave_profile) {
    out_spawn_wave = false;
    out_wave_bot_count = 0;
    out_wave_profile = 0;

    // Count alive actors
    bool player_alive = false;
    uint16_t alive_bots = 0;
    for (uint32_t i = 0; i < actor_count; ++i) {
        const ActorRuntime& a = actors[i];
        if (!a.active || (a.flags & kActorFlagAlive) == 0) {
            continue;
        }
        if (a.kind == ActorKind::Player) {
            player_alive = true;
        } else {
            ++alive_bots;
        }
    }
    alive_count_ = static_cast<uint16_t>((player_alive ? 1 : 0) + alive_bots);

    if (phase_ == MatchPhase::Victory || phase_ == MatchPhase::Defeat) {
        return;
    }

    if (phase_ == MatchPhase::Intro) {
        if (tick >= intro_end_tick_) {
            phase_ = MatchPhase::Active;
            if (setup.mode == GameMode::Survival && total_waves_ > 0) {
                current_wave_ = 1;
                out_spawn_wave = true;
                out_wave_bot_count = setup.waves[0].bot_count;
                out_wave_profile = setup.waves[0].ai_profile_index;
                events.push(SimEventType::WaveStart, 0.0f, 0.0f, static_cast<float>(current_wave_), static_cast<float>(total_waves_));
            }
        }
        return;
    }

    if (!player_alive) {
        phase_ = MatchPhase::Defeat;
        player_rank_ = alive_bots + 1;
        events.push(SimEventType::MatchEnd, 0.0f, 0.0f, 0.0f, static_cast<float>(player_rank_));
        return;
    }

    if (setup.mode == GameMode::BattleRoyale) {
        if (alive_bots == 0) {
            phase_ = MatchPhase::Victory;
            player_rank_ = 1;
            events.push(SimEventType::MatchEnd, 0.0f, 0.0f, 1.0f, 1.0f);
        }
        return;
    }

    if (setup.mode == GameMode::Survival) {
        if (alive_bots == 0 && !in_intermission_) {
            if (current_wave_ >= total_waves_) {
                phase_ = MatchPhase::Victory;
                player_rank_ = 1;
                events.push(SimEventType::MatchEnd, 0.0f, 0.0f, 1.0f, 1.0f);
                return;
            }
            in_intermission_ = true;
            next_wave_tick_ = tick + ms_to_ticks(setup.sim.wave_intermission_ms, setup.sim.tick_rate);
        } else if (in_intermission_ && tick >= next_wave_tick_) {
            in_intermission_ = false;
            ++current_wave_;
            const WaveDef& w = setup.waves[current_wave_ - 1];
            out_spawn_wave = true;
            out_wave_bot_count = w.bot_count;
            out_wave_profile = w.ai_profile_index;
            events.push(SimEventType::WaveStart, 0.0f, 0.0f, static_cast<float>(current_wave_), static_cast<float>(total_waves_));
        }
        return;
    }

    // Mission mode: ordered objectives
    if (setup.mode == GameMode::Mission && actor_count > 0) {
        const ActorRuntime& player = actors[0];
        if (active_objective_index_ < objective_count_) {
            ObjectiveState& obj = objectives_[active_objective_index_];
            const float r_int_sq = setup.sim.interact_radius * setup.sim.interact_radius;
            const float d_sq = distance_sq(player.position, obj.position);

            if (obj.kind == ObjectiveKind::RelayHold) {
                if (player.input.interact_held && d_sq <= r_int_sq) {
                    const float hold_sec = std::max(0.5f, static_cast<float>(setup.sim.relay_hold_ms) / 1000.0f);
                    obj.progress = std::min(1.0f, obj.progress + dt / hold_sec);
                    if (tick - last_relay_sound_tick_ >= ms_to_ticks(500, setup.sim.tick_rate)) {
                        last_relay_sound_tick_ = tick;
                        sounds.emit(player.entity_id, player.faction_id, obj.position, 20.0f, SoundType::Objective, tick, setup.sim);
                    }
                    if (obj.progress >= 1.0f) {
                        obj.completed = true;
                    }
                } else {
                    obj.progress = std::max(0.0f, obj.progress - dt * 0.5f);
                }
            } else if (obj.kind == ObjectiveKind::RetrieveCache) {
                if (player.input.interact_pressed && d_sq <= r_int_sq) {
                    obj.progress = 1.0f;
                    obj.completed = true;
                }
            } else if (obj.kind == ObjectiveKind::ExtractZone) {
                const float ext_sq = setup.sim.extraction_radius * setup.sim.extraction_radius;
                if (d_sq <= ext_sq) {
                    obj.progress = 1.0f;
                    obj.completed = true;
                }
            }

            if (obj.completed) {
                events.push(SimEventType::Objective, obj.position.x, obj.position.y, static_cast<float>(active_objective_index_), static_cast<float>(obj.kind));
                ++active_objective_index_;
                if (active_objective_index_ >= objective_count_) {
                    phase_ = MatchPhase::Victory;
                    player_rank_ = 1;
                    events.push(SimEventType::MatchEnd, 0.0f, 0.0f, 1.0f, 1.0f);
                }
            }
        } else if (objective_count_ == 0) {
            phase_ = MatchPhase::Victory;
            player_rank_ = 1;
            events.push(SimEventType::MatchEnd, 0.0f, 0.0f, 1.0f, 1.0f);
        }
    }
}

}  // namespace ashline
