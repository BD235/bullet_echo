#include "ai/ai_system.hpp"

#include "systems/visibility_system.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

void AISystem::reset(std::array<BotAIState, kMaxBots>& bot_ai) {
    for (uint32_t i = 0; i < kMaxBots; ++i) {
        bot_ai[i] = BotAIState{};
        bot_ai[i].state = AIState::Idle;
        bot_ai[i].idle_end_tick = 60u + (i % 6u) * 10u;
        bot_ai[i].next_decision_tick = i % 6u;
        bot_ai[i].patrol_index = i;
    }
}

Vec2 AISystem::pick_explore_point(const GridWorld& grid, const ZoneSystem& zone, Pcg32& rng) {
    const Vec2 center = zone.enabled() ? zone.target_center() : Vec2{grid.world_width() * 0.5f, grid.world_height() * 0.5f};
    const float radius = zone.enabled() ? std::max(128.0f, zone.current_radius() * 0.8f)
                                        : std::min(grid.world_width(), grid.world_height()) * 0.45f;

    for (int attempt = 0; attempt < 20; ++attempt) {
        const float r = radius * std::sqrt(rng.next_float01());
        const float a = rng.range_float(-kPi, kPi);
        Vec2 cand = center + from_angle(a) * r;
        cand.x = clampf(cand.x, grid.cell_size() * 2.0f, grid.world_width() - grid.cell_size() * 2.0f);
        cand.y = clampf(cand.y, grid.cell_size() * 2.0f, grid.world_height() - grid.cell_size() * 2.0f);
        const CellCoord cc = grid.world_to_cell(cand);
        if (grid.is_walkable(cc.x, cc.y)) {
            return grid.cell_center(cc.x, cc.y);
        }
    }
    if (grid.patrol_node_count() > 0) {
        return grid.patrol_node(rng.next_bounded(grid.patrol_node_count()));
    }
    return center;
}

bool AISystem::find_cover_point(const GridWorld& grid, Vec2 bot_pos, Vec2 threat_pos, Vec2& out_cover) {
    const CellCoord bc = grid.world_to_cell(bot_pos);
    uint32_t checked = 0;
    float best_score = 1e30f;
    bool found = false;

    for (int32_t r = 2; r <= 6 && checked < 24; ++r) {
        for (int32_t dy = -r; dy <= r && checked < 24; dy += 2) {
            for (int32_t dx = -r; dx <= r && checked < 24; dx += 2) {
                if (std::abs(dx) < r && std::abs(dy) < r) continue;
                const int32_t nx = bc.x + dx;
                const int32_t ny = bc.y + dy;
                if (!grid.is_walkable(nx, ny)) continue;
                ++checked;
                const Vec2 cand = grid.cell_center(nx, ny);
                const RayHit los = grid.raycast(cand, threat_pos, kCellBlockVision);
                if (los.hit) {
                    const float d = distance(bot_pos, cand);
                    if (d < best_score) {
                        best_score = d;
                        out_cover = cand;
                        found = true;
                    }
                }
            }
        }
    }
    return found;
}

void AISystem::transition_state(
    ActorRuntime& bot,
    BotAIState& ai,
    AIState next,
    const AIProfileDef& profile,
    const MatchSetup& setup,
    const GridWorld& grid,
    const ZoneSystem& zone,
    Pcg32& rng,
    uint32_t tick) {
    if (ai.state == next) {
        return;
    }

    // Exit actions
    if (ai.state == AIState::Engage) {
        bot.input.fire_held = false;
        bot.input.fire_pressed = false;
    }

    ai.state = next;
    ai.state_enter_tick = tick;

    // Enter actions
    switch (next) {
        case AIState::Idle:
            ai.has_move_goal = false;
            ai.idle_end_tick = tick + ms_to_ticks(static_cast<uint32_t>(rng.range_int(900, 1800)), setup.sim.tick_rate);
            break;
        case AIState::Patrol:
            if (grid.patrol_node_count() > 0) {
                ai.patrol_index = (ai.patrol_index + 1u) % grid.patrol_node_count();
                ai.move_goal = grid.patrol_node(static_cast<uint16_t>(ai.patrol_index));
                ai.has_move_goal = true;
            } else {
                ai.move_goal = pick_explore_point(grid, zone, rng);
                ai.has_move_goal = true;
            }
            break;
        case AIState::Explore:
            ai.move_goal = pick_explore_point(grid, zone, rng);
            ai.has_move_goal = true;
            break;
        case AIState::InvestigateSound:
            ai.move_goal = ai.investigate_position;
            ai.has_move_goal = true;
            break;
        case AIState::SearchLastKnown:
            ai.has_move_goal = false;
            ai.search_end_tick = tick + ms_to_ticks(profile.search_duration_ms, setup.sim.tick_rate);
            break;
        case AIState::Chase:
            ai.move_goal = ai.last_known_position;
            ai.has_move_goal = true;
            break;
        case AIState::Engage:
            ai.has_move_goal = false;
            ai.aim_error_offset = rng.range_float(-profile.aim_error_rad, profile.aim_error_rad);
            break;
        case AIState::TakeCover:
            ai.cover_end_tick = tick + ms_to_ticks(2000, setup.sim.tick_rate);
            break;
        case AIState::Retreat: {
            const Vec2 away = normalized(bot.position - ai.last_known_position);
            Vec2 target = bot.position + away * 320.0f;
            if (zone.enabled() && !zone.is_inside_safe(target)) {
                target = zone.current_center();
            }
            target.x = clampf(target.x, grid.cell_size() * 2.0f, grid.world_width() - grid.cell_size() * 2.0f);
            target.y = clampf(target.y, grid.cell_size() * 2.0f, grid.world_height() - grid.cell_size() * 2.0f);
            ai.move_goal = target;
            ai.has_move_goal = true;
            break;
        }
        case AIState::Loot:
            ai.has_move_goal = true;
            break;
        case AIState::Dead:
            ai.has_move_goal = false;
            bot.input = ActorInput{};
            break;
    }
}

void AISystem::update_bot_steering(
    ActorRuntime& bot,
    BotAIState& ai,
    const GridWorld& grid,
    const MatchSetup& setup,
    PathfindingSystem& pathfinder,
    uint32_t bot_slot,
    uint32_t tick) {
    bot.input.move = {0.0f, 0.0f};
    bot.input.interact_pressed = false;
    bot.input.interact_held = false;

    if (!ai.has_move_goal) {
        return;
    }

    // Request path if missing, goal moved > 2 cells, or door state changed
    const float cell_thresh = grid.cell_size() * 2.0f;
    const bool need_path =
        (ai.path_count == 0 || ai.path_cursor >= ai.path_count ||
         ai.path_map_version != grid.map_version() ||
         distance_sq(ai.move_goal, ai.path_goal_cached) > cell_thresh * cell_thresh);

    if (need_path && !ai.path_pending) {
        PathPriority prio = PathPriority::Explore;
        if (ai.state == AIState::Engage || ai.state == AIState::Chase || ai.state == AIState::TakeCover || ai.state == AIState::Retreat) {
            prio = PathPriority::Combat;
        } else if (ai.state == AIState::InvestigateSound) {
            prio = PathPriority::Investigate;
        }
        ai.path_pending = true;
        pathfinder.enqueue_request(static_cast<uint16_t>(bot_slot), bot.position, ai.move_goal, prio);
    }

    Vec2 steer_target = ai.move_goal;
    if (ai.path_count > 0 && ai.path_cursor < ai.path_count) {
        steer_target = ai.path_points[ai.path_cursor];
        if (distance_sq(bot.position, steer_target) < 22.0f * 22.0f && ai.path_cursor + 1 < ai.path_count) {
            ++ai.path_cursor;
            steer_target = ai.path_points[ai.path_cursor];
        }
    }

    const Vec2 to_target = steer_target - bot.position;
    const float dist = length(to_target);
    if (dist > 8.0f) {
        const Vec2 dir = to_target / dist;
        const float speed_scale = (ai.state == AIState::InvestigateSound || ai.state == AIState::SearchLastKnown) ? 0.7f : 0.95f;
        bot.input.move = dir * speed_scale;

        // If not aiming at a live target, face movement direction
        if (ai.state != AIState::Engage && ai.state != AIState::SearchLastKnown) {
            bot.input.aim = dir;
            bot.input.aim_active = true;
        }

        // Open closed door blocking the bot's immediate path
        const int32_t door_idx = grid.find_nearest_door(bot.position + dir * 20.0f, setup.sim.interact_radius);
        if (door_idx >= 0 && !grid.door(static_cast<uint16_t>(door_idx)).open && (tick % 15u == 0u)) {
            bot.input.interact_pressed = true;
        }
    }
}

void AISystem::step(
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
    uint32_t tick) {
    const uint32_t bot_count = (actor_count > 1u) ? std::min<uint32_t>(actor_count - 1u, kMaxBots) : 0u;

    for (uint32_t b = 0; b < bot_count; ++b) {
        ActorRuntime& bot = actors[b + 1u];
        BotAIState& ai = bot_ai[b];

        if (!bot.active || (bot.flags & kActorFlagAlive) == 0) {
            ai.state = AIState::Dead;
            bot.input = ActorInput{};
            continue;
        }

        const uint16_t prof_idx = (bot.ai_profile_index < setup.ai_profile_count) ? bot.ai_profile_index : 0;
        const AIProfileDef& profile = setup.ai_profiles[prof_idx];
        const uint32_t interval_ticks = std::max(1u, ms_to_ticks(profile.decision_interval_ms, setup.sim.tick_rate));

        // Clear one-shot button edges every tick
        bot.input.fire_pressed = false;
        bot.input.reload_pressed = false;
        bot.input.ability_pressed = false;
        bot.input.swap_pressed = false;
        bot.input.interact_pressed = false;
        bot.input.interact_held = false;

        // Staggered perception & decision update
        if (tick >= ai.next_decision_tick) {
            ai.next_decision_tick = tick + interval_ticks;

            // Decay memory confidence
            if (ai.has_memory) {
                const uint32_t mem_ticks = std::max(1u, ms_to_ticks(profile.memory_duration_ms, setup.sim.tick_rate));
                const uint32_t elapsed = tick - ai.last_known_tick;
                if (elapsed >= mem_ticks) {
                    ai.has_memory = false;
                    ai.perception_confidence = 0.0f;
                } else {
                    ai.perception_confidence = 1.0f - static_cast<float>(elapsed) / static_cast<float>(mem_ticks);
                }
            }

            // 1. Visual perception (uses exact same FoV/LOS/bush rules as player)
            int32_t best_vis_idx = -1;
            float best_vis_dist_sq = 1e30f;
            for (uint32_t i = 0; i < actor_count; ++i) {
                const ActorRuntime& other = actors[i];
                if (!other.active || (other.flags & kActorFlagAlive) == 0 || other.entity_id == bot.entity_id) {
                    continue;
                }
                if (bot.faction_id < kMaxFactions && other.faction_id < kMaxFactions &&
                    faction_hostile[bot.faction_id][other.faction_id] == 0) {
                    continue;
                }
                if (VisibilitySystem::is_target_visible(grid, setup, tick, bot, other)) {
                    const float d_sq = distance_sq(bot.position, other.position);
                    if (d_sq < best_vis_dist_sq) {
                        best_vis_dist_sq = d_sq;
                        best_vis_idx = static_cast<int32_t>(i);
                    }
                }
            }

            if (best_vis_idx >= 0) {
                const ActorRuntime& target = actors[static_cast<size_t>(best_vis_idx)];
                if (!ai.has_target_sight || ai.target_entity_id != target.entity_id) {
                    ai.first_sight_tick = tick;
                    ai.aim_error_offset = ai_rng.range_float(-profile.aim_error_rad, profile.aim_error_rad);
                }
                ai.has_target_sight = true;
                ai.target_entity_id = target.entity_id;
                ai.last_known_position = target.position;
                ai.last_known_tick = tick;
                ai.perception_confidence = 1.0f;
                ai.has_memory = true;
            } else {
                ai.has_target_sight = false;
            }

            // 2. Auditory perception (only recent events; attenuated & jittered)
            ai.has_sound_target = false;
            const uint32_t sound_window = interval_ticks * 3u + 15u;
            const auto& evs = sounds.events();
            float best_sound_score = 0.0f;
            for (uint32_t i = 0; i < kMaxSounds; ++i) {
                const SoundEvent& ev = evs[i];
                if (!ev.valid || tick < ev.created_tick || (tick - ev.created_tick) > sound_window) {
                    continue;
                }
                if (ev.source_entity_id == bot.entity_id) {
                    continue;
                }
                if (ev.faction_id < kMaxFactions && bot.faction_id < kMaxFactions &&
                    faction_hostile[bot.faction_id][ev.faction_id] == 0 && ev.source_entity_id != 0) {
                    continue;
                }
                float eff_rad = 0.0f;
                float dist = 0.0f;
                const float hear_mult = profile.hearing_multiplier * bot.modifiers.hearing_mult;
                if (sounds.can_hear(ev, bot.position, hear_mult, grid, setup.sim, eff_rad, dist)) {
                    const float score = ev.intensity / std::max(32.0f, dist);
                    if (score > best_sound_score) {
                        best_sound_score = score;
                        ai.investigate_position = SoundSystem::estimate_sound_position(
                            ev.position, dist, eff_rad, profile.sound_precision_px, ai_rng);
                        ai.has_sound_target = true;
                    }
                }
            }

            // 3. Explicit state transitions
            const float hp_ratio = bot.hp / std::max(1.0f, bot.max_hp);
            if (ai.has_target_sight) {
                if (hp_ratio < 0.30f && ai.state != AIState::Retreat && ai_rng.next_float01() > profile.aggression) {
                    transition_state(bot, ai, AIState::Retreat, profile, setup, grid, zone, ai_rng, tick);
                } else if (hp_ratio < 0.60f && ai.state == AIState::Engage &&
                           (tick - ai.state_enter_tick) > ms_to_ticks(1200, setup.sim.tick_rate) &&
                           ai_rng.next_float01() < profile.cover_preference) {
                    Vec2 cover_pt{};
                    if (find_cover_point(grid, bot.position, ai.last_known_position, cover_pt)) {
                        transition_state(bot, ai, AIState::TakeCover, profile, setup, grid, zone, ai_rng, tick);
                        ai.move_goal = cover_pt;
                        ai.has_move_goal = true;
                    }
                } else if (ai.state != AIState::TakeCover && ai.state != AIState::Retreat) {
                    transition_state(bot, ai, AIState::Engage, profile, setup, grid, zone, ai_rng, tick);
                }
            } else {
                if (ai.state == AIState::Engage) {
                    if (ai.has_memory) {
                        transition_state(bot, ai, AIState::Chase, profile, setup, grid, zone, ai_rng, tick);
                    } else {
                        transition_state(bot, ai, AIState::SearchLastKnown, profile, setup, grid, zone, ai_rng, tick);
                    }
                } else if (ai.state == AIState::TakeCover) {
                    if (!bot.is_reloading && tick >= ai.cover_end_tick) {
                        transition_state(bot, ai, ai.has_memory ? AIState::Chase : AIState::SearchLastKnown, profile, setup, grid, zone, ai_rng, tick);
                    }
                } else if (ai.state == AIState::Retreat) {
                    if ((tick - ai.state_enter_tick) > ms_to_ticks(3500, setup.sim.tick_rate) || hp_ratio > 0.45f) {
                        transition_state(bot, ai, AIState::Explore, profile, setup, grid, zone, ai_rng, tick);
                    }
                } else if (ai.state == AIState::Chase) {
                    if (distance_sq(bot.position, ai.last_known_position) <= 48.0f * 48.0f || !ai.has_memory) {
                        transition_state(bot, ai, AIState::SearchLastKnown, profile, setup, grid, zone, ai_rng, tick);
                    } else if (ai.has_sound_target) {
                        ai.last_known_position = ai.investigate_position;
                        ai.move_goal = ai.investigate_position;
                    }
                } else if (ai.state == AIState::InvestigateSound) {
                    if (ai.has_sound_target) {
                        ai.move_goal = ai.investigate_position;
                    }
                    if (distance_sq(bot.position, ai.move_goal) <= 48.0f * 48.0f) {
                        ai.last_known_position = ai.move_goal;
                        transition_state(bot, ai, AIState::SearchLastKnown, profile, setup, grid, zone, ai_rng, tick);
                    }
                } else if (ai.state == AIState::SearchLastKnown) {
                    if (ai.has_sound_target) {
                        transition_state(bot, ai, AIState::InvestigateSound, profile, setup, grid, zone, ai_rng, tick);
                    } else if (tick >= ai.search_end_tick) {
                        const AIState fallback = (setup.mode == GameMode::Mission && grid.patrol_node_count() > 0)
                                                     ? AIState::Patrol
                                                     : AIState::Explore;
                        transition_state(bot, ai, fallback, profile, setup, grid, zone, ai_rng, tick);
                    }
                } else if (ai.state == AIState::Idle) {
                    if (ai.has_sound_target) {
                        transition_state(bot, ai, AIState::InvestigateSound, profile, setup, grid, zone, ai_rng, tick);
                    } else if (tick >= ai.idle_end_tick) {
                        const AIState next = (setup.mode == GameMode::Mission && grid.patrol_node_count() > 0)
                                                 ? AIState::Patrol
                                                 : AIState::Explore;
                        transition_state(bot, ai, next, profile, setup, grid, zone, ai_rng, tick);
                    }
                } else if (ai.state == AIState::Patrol || ai.state == AIState::Explore || ai.state == AIState::Loot) {
                    if (ai.has_sound_target) {
                        transition_state(bot, ai, AIState::InvestigateSound, profile, setup, grid, zone, ai_rng, tick);
                    } else {
                        // Zone safety priority in BR
                        if (zone.enabled() && !zone.is_inside_safe(bot.position)) {
                            ai.move_goal = zone.current_center();
                            ai.has_move_goal = true;
                        } else if (ai.state != AIState::Loot && ai_rng.next_float01() < profile.loot_priority) {
                            // Check nearby visible useful loot within 300 px
                            const auto& items = loot.items();
                            float best_loot_sq = 300.0f * 300.0f;
                            int32_t loot_idx = -1;
                            for (uint32_t li = 0; li < kMaxLoot; ++li) {
                                if (!items[li].active || items[li].kind == LootKind::Weapon || items[li].kind == LootKind::Coin) {
                                    continue;
                                }
                                bool useful = false;
                                if (items[li].kind == LootKind::Health && bot.hp < bot.max_hp * 0.7f) useful = true;
                                if (items[li].kind == LootKind::Armor && bot.armor < bot.max_armor) useful = true;
                                if (items[li].kind == LootKind::Ammo) {
                                    const WeaponSlotRuntime& sl = bot.slots[bot.active_slot];
                                    if (sl.valid && sl.weapon_index < setup.weapon_count &&
                                        static_cast<uint16_t>(setup.weapons[sl.weapon_index].family) == items[li].def_index &&
                                        sl.reserve_ammo < setup.weapons[sl.weapon_index].reserve_capacity / 2) {
                                        useful = true;
                                    }
                                }
                                if (!useful) continue;
                                const float d_sq = distance_sq(bot.position, items[li].position);
                                if (d_sq < best_loot_sq && !grid.raycast(bot.position, items[li].position, kCellBlockVision).hit) {
                                    best_loot_sq = d_sq;
                                    loot_idx = static_cast<int32_t>(li);
                                }
                            }
                            if (loot_idx >= 0) {
                                transition_state(bot, ai, AIState::Loot, profile, setup, grid, zone, ai_rng, tick);
                                ai.move_goal = items[static_cast<size_t>(loot_idx)].position;
                            }
                        }

                        if (!ai.has_move_goal || distance_sq(bot.position, ai.move_goal) <= 36.0f * 36.0f) {
                            if (ai.state == AIState::Patrol && grid.patrol_node_count() > 0) {
                                ai.patrol_index = (ai.patrol_index + 1u) % grid.patrol_node_count();
                                ai.move_goal = grid.patrol_node(static_cast<uint16_t>(ai.patrol_index));
                            } else {
                                transition_state(bot, ai, AIState::Explore, profile, setup, grid, zone, ai_rng, tick);
                                ai.move_goal = pick_explore_point(grid, zone, ai_rng);
                            }
                            ai.has_move_goal = true;
                        }
                    }
                }
            }

            // 4. Ability activation heuristics
            if (!bot.ability_active && tick >= bot.ability_ready_tick && bot.hero_index < setup.hero_count) {
                const uint16_t ab_idx = setup.heroes[bot.hero_index].ability_index;
                if (ab_idx < setup.ability_count) {
                    const AbilityEffectType et = setup.abilities[ab_idx].effect_type;
                    if (et == AbilityEffectType::DamageReduction && ai.state == AIState::Engage && hp_ratio < 0.70f) {
                        bot.input.ability_pressed = true;
                    } else if (et == AbilityEffectType::ReloadSpreadBoost && bot.is_reloading &&
                               (ai.state == AIState::Engage || ai.state == AIState::TakeCover)) {
                        bot.input.ability_pressed = true;
                    } else if (et == AbilityEffectType::RangeVisionBoost && ai.state == AIState::Engage &&
                               distance(bot.position, ai.last_known_position) > 450.0f) {
                        bot.input.ability_pressed = true;
                    } else if ((et == AbilityEffectType::HearingBoost || et == AbilityEffectType::StealthNoise) &&
                               (ai.state == AIState::InvestigateSound || ai.state == AIState::Chase)) {
                        bot.input.ability_pressed = true;
                    }
                }
            }
        }

        // 5. Continuous combat & steering between decision ticks
        bot.input.fire_held = false;
        if (ai.state == AIState::Engage && ai.has_target_sight) {
            const Vec2 to_tgt = ai.last_known_position - bot.position;
            const float dist = length(to_tgt);
            const float base_ang = (dist > 1e-3f) ? std::atan2(to_tgt.y, to_tgt.x) : bot.facing_radians;
            const float desired_ang = wrap_angle(base_ang + ai.aim_error_offset);
            bot.input.aim = from_angle(desired_ang);
            bot.input.aim_active = true;

            const uint32_t react_ticks = ms_to_ticks(profile.reaction_time_ms, setup.sim.tick_rate);
            const WeaponSlotRuntime& sl = bot.slots[bot.active_slot];
            const float w_range = (sl.valid && sl.weapon_index < setup.weapon_count)
                                      ? setup.weapons[sl.weapon_index].effective_range * bot.modifiers.weapon_range_mult
                                      : 500.0f;
            if ((tick - ai.first_sight_tick) >= react_ticks &&
                dist <= w_range &&
                std::fabs(angle_diff(bot.facing_radians, desired_ang)) < 10.0f * kDegToRad &&
                !grid.raycast(bot.position, ai.last_known_position, kCellBlockProjectile).hit) {
                bot.input.fire_held = true;
                bot.input.fire_pressed = true;
                // Re-roll aim jitter slightly while firing
                if ((tick % 12u) == 0u) {
                    ai.aim_error_offset = ai_rng.range_float(-profile.aim_error_rad, profile.aim_error_rad);
                }
            }

            // Slight combat strafe or close-in if beyond optimal range
            if (dist > w_range * 0.75f && dist > 1.0f) {
                bot.input.move = (to_tgt / dist) * 0.7f;
            } else {
                bot.input.move = {0.0f, 0.0f};
            }

            // Reload when mag empty
            if (sl.valid && sl.mag_ammo == 0 && sl.reserve_ammo > 0 && !bot.is_reloading) {
                bot.input.reload_pressed = true;
            }
        } else {
            // Opportunistic reload when out of combat
            const WeaponSlotRuntime& sl = bot.slots[bot.active_slot];
            if (sl.valid && sl.weapon_index < setup.weapon_count && !bot.is_reloading) {
                const WeaponDef& wd = setup.weapons[sl.weapon_index];
                if (sl.mag_ammo < wd.magazine_size / 2 && sl.reserve_ammo > 0) {
                    bot.input.reload_pressed = true;
                }
            }

            if (ai.state == AIState::SearchLastKnown) {
                const float sweep = std::sin(static_cast<float>(tick - ai.state_enter_tick) * 0.06f) * 1.3f;
                const float base = std::atan2(ai.last_known_position.y - bot.position.y,
                                              ai.last_known_position.x - bot.position.x);
                bot.input.aim = from_angle(base + sweep);
                bot.input.aim_active = true;
            }

            update_bot_steering(bot, ai, grid, setup, pathfinder, b, tick);
        }
    }
}

}  // namespace ashline
