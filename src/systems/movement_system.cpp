#include "systems/movement_system.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

void MovementSystem::update_actor(
    ActorRuntime& actor,
    const MatchSetup& setup,
    const GridWorld& grid,
    SoundSystem& sounds,
    EventQueue& events,
    uint32_t tick,
    float dt) {
    if (!actor.active || (actor.flags & kActorFlagAlive) == 0) {
        actor.velocity = {0.0f, 0.0f};
        actor.move_ratio = 0.0f;
        return;
    }

    actor.prev_position = actor.position;

    // Facing slew toward aim direction
    if (actor.input.aim_active && length_sq(actor.input.aim) > 1e-4f) {
        const float target_angle = std::atan2(actor.input.aim.y, actor.input.aim.x);
        const float max_deg_per_sec = (actor.kind == ActorKind::Player)
                                          ? (720.0f * clampf(setup.aim_sensitivity, 0.5f, 2.0f))
                                          : 540.0f;
        actor.facing_radians = rotate_toward(actor.facing_radians, target_angle, max_deg_per_sec * kDegToRad * dt);
    }

    // Clamp move input length <= 1.0 (prevent diagonal speed exploit)
    Vec2 move = actor.input.move;
    float mag = length(move);
    if (mag > 1.0f) {
        move = move / mag;
        mag = 1.0f;
    } else if (mag < 1e-4f) {
        move = {0.0f, 0.0f};
        mag = 0.0f;
    }

    actor.move_ratio = mag;
    if (mag > 0.01f) {
        actor.move_angle = std::atan2(move.y, move.x);
    }

    const HeroDef& hero = setup.heroes[actor.hero_index];
    const uint16_t weapon_idx = actor.slots[actor.active_slot].weapon_index;
    const float weapon_speed_mult = (weapon_idx < setup.weapon_count)
                                        ? setup.weapons[weapon_idx].move_speed_multiplier
                                        : 1.0f;

    const float speed = hero.movement_speed * mag * weapon_speed_mult * actor.modifiers.speed_mult;
    actor.velocity = move * speed;
    actor.position += actor.velocity * dt;

    grid.resolve_circle(actor.position, setup.sim.actor_radius);

    // Update bush concealment flag
    if (grid.is_concealed_at(actor.position)) {
        actor.flags |= kActorFlagInBush;
    } else {
        actor.flags &= ~kActorFlagInBush;
    }

    // Footstep sound & event
    if (mag > 0.05f && tick >= actor.next_footstep_tick) {
        const uint32_t interval_ticks = std::max(1u, ms_to_ticks(setup.sim.footstep_interval_ms, setup.sim.tick_rate));
        actor.next_footstep_tick = tick + interval_ticks;

        float base_noise = 15.0f;
        if (mag < 0.5f) {
            base_noise = 8.0f;
        } else if (mag >= 0.9f) {
            base_noise = 30.0f;
        }
        const float noise = base_noise * hero.noise_multiplier * actor.modifiers.noise_mult;
        sounds.emit(actor.entity_id, actor.faction_id, actor.position, noise, SoundType::Footstep, tick, setup.sim);

        const SurfaceMaterial mat = grid.material_at_world(actor.position);
        events.push(
            SimEventType::Footstep,
            actor.position.x,
            actor.position.y,
            static_cast<float>(actor.entity_id),
            static_cast<float>(mat),
            mag);
    }
}

void MovementSystem::resolve_actor_separations(
    std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    const GridWorld& grid,
    float radius) {
    const float min_dist = radius * 2.0f;
    const float min_dist_sq = min_dist * min_dist;

    for (uint32_t i = 0; i < actor_count; ++i) {
        ActorRuntime& a = actors[i];
        if (!a.active || (a.flags & kActorFlagAlive) == 0) {
            continue;
        }
        for (uint32_t j = i + 1; j < actor_count; ++j) {
            ActorRuntime& b = actors[j];
            if (!b.active || (b.flags & kActorFlagAlive) == 0) {
                continue;
            }
            const Vec2 diff = b.position - a.position;
            const float d_sq = length_sq(diff);
            if (d_sq < min_dist_sq) {
                Vec2 dir = {1.0f, 0.0f};
                float d = std::sqrt(d_sq);
                if (d > 1e-4f) {
                    dir = diff / d;
                }
                const float push = (min_dist - d) * 0.5f;
                a.position -= dir * push;
                b.position += dir * push;
            }
        }
    }

    // Re-resolve against static walls so actor separation never pushes into walls
    for (uint32_t i = 0; i < actor_count; ++i) {
        ActorRuntime& a = actors[i];
        if (a.active && (a.flags & kActorFlagAlive) != 0) {
            grid.resolve_circle(a.position, radius);
        }
    }
}

}  // namespace ashline
