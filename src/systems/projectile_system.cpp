#include "systems/projectile_system.hpp"

#include "systems/damage_system.hpp"

#include <cmath>

namespace ashline {

void ProjectileSystem::reset() {
    for (auto& b : bullets_) {
        b = BulletRuntime{};
    }
    next_bullet_id_ = 1;
    active_count_ = 0;
    overflow_count_ = 0;
}

bool ProjectileSystem::spawn(
    uint32_t owner_entity_id,
    uint16_t owner_faction,
    uint16_t weapon_index,
    WeaponFamily family,
    Vec2 pos,
    Vec2 velocity,
    float angle,
    float damage,
    float max_range,
    uint32_t tick) {
    for (uint32_t i = 0; i < kMaxProjectiles; ++i) {
        if (!bullets_[i].active) {
            BulletRuntime& b = bullets_[i];
            b.bullet_id = next_bullet_id_++;
            b.owner_entity_id = owner_entity_id;
            b.owner_faction = owner_faction;
            b.weapon_index = weapon_index;
            b.family = family;
            b.position = pos;
            b.prev_position = pos;
            b.velocity = velocity;
            b.angle = angle;
            b.damage = damage;
            b.remaining_range = max_range;
            b.spawn_tick = tick;
            b.active = true;
            ++active_count_;
            return true;
        }
    }
    ++overflow_count_;
    return false;
}

void ProjectileSystem::step(
    const GridWorld& grid,
    const MatchSetup& setup,
    const uint8_t faction_hostile[kMaxFactions][kMaxFactions],
    std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    EventQueue& events,
    float dt) {
    uint32_t count = 0;

    for (uint32_t i = 0; i < kMaxProjectiles; ++i) {
        BulletRuntime& b = bullets_[i];
        if (!b.active) {
            continue;
        }
        b.prev_position = b.position;

        const Vec2 step_vec = b.velocity * dt;
        const float step_len = length(step_vec);
        if (step_len <= 1e-6f || b.remaining_range <= 0.0f) {
            b.active = false;
            continue;
        }

        const float actual_len = (step_len > b.remaining_range) ? b.remaining_range : step_len;
        const Vec2 dir = step_vec / step_len;
        const Vec2 target_pos = b.position + dir * actual_len;

        // 1. Static wall/cover sweep via DDA
        const RayHit wall_hit = grid.raycast(b.position, target_pos, kCellBlockProjectile);
        const float t_wall = wall_hit.hit ? wall_hit.t : 1.0f;

        // 2. Dynamic actor swept circle check
        int32_t hit_actor_idx = -1;
        float best_t = t_wall;

        for (uint32_t a = 0; a < actor_count; ++a) {
            const ActorRuntime& target = actors[a];
            if (!target.active || (target.flags & kActorFlagAlive) == 0) {
                continue;
            }
            if (target.entity_id == b.owner_entity_id) {
                continue;
            }
            if (b.owner_faction < kMaxFactions && target.faction_id < kMaxFactions &&
                faction_hostile[b.owner_faction][target.faction_id] == 0) {
                continue;
            }
            float t_actor = 1.0f;
            if (segment_circle_intersect(b.position, target_pos, target.position, setup.sim.actor_radius, t_actor)) {
                if (t_actor < best_t) {
                    best_t = t_actor;
                    hit_actor_idx = static_cast<int32_t>(a);
                }
            }
        }

        if (hit_actor_idx >= 0) {
            const Vec2 hit_pt = b.position + (target_pos - b.position) * best_t;
            ActorRuntime& victim = actors[static_cast<size_t>(hit_actor_idx)];
            ActorRuntime* attacker = nullptr;
            uint16_t weapon_level = 1;
            for (uint32_t a = 0; a < actor_count; ++a) {
                if (actors[a].active && actors[a].entity_id == b.owner_entity_id) {
                    attacker = &actors[a];
                    for (int s = 0; s < 2; ++s) {
                        if (attacker->slots[s].valid && attacker->slots[s].weapon_index == b.weapon_index) {
                            weapon_level = attacker->weapon_levels[s];
                            break;
                        }
                    }
                    break;
                }
            }
            const float dmg = DamageSystem::apply_damage(victim, attacker, b.damage, 1.0f, 1.0f, weapon_level, setup.sim, events);
            events.push(SimEventType::HitActor, hit_pt.x, hit_pt.y, static_cast<float>(victim.entity_id), dmg, static_cast<float>(b.owner_entity_id));
            b.position = hit_pt;
            b.active = false;
            continue;
        }

        if (wall_hit.hit) {
            events.push(SimEventType::HitWall, wall_hit.point.x, wall_hit.point.y, b.angle, static_cast<float>(b.family));
            b.position = wall_hit.point;
            b.active = false;
            continue;
        }

        b.position = target_pos;
        b.remaining_range -= actual_len;
        if (b.remaining_range <= 0.0f) {
            b.active = false;
            continue;
        }
        ++count;
    }

    active_count_ = count;
}

}  // namespace ashline
