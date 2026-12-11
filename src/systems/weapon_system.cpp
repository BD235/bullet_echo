#include "systems/weapon_system.hpp"

#include "systems/ability_system.hpp"
#include "systems/visibility_system.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

static void begin_reload(
    ActorRuntime& actor,
    const WeaponDef& weapon,
    const MatchSetup& setup,
    SoundSystem& sounds,
    EventQueue& events,
    uint32_t tick) {
    const uint32_t scaled_ms = static_cast<uint32_t>(std::max(100.0f, static_cast<float>(weapon.reload_ms) * actor.modifiers.reload_mult));
    actor.is_reloading = true;
    actor.reload_start_tick = tick;
    actor.reload_end_tick = tick + ms_to_ticks(scaled_ms, setup.sim.tick_rate);
    actor.flags |= kActorFlagReloading;
    sounds.emit(actor.entity_id, actor.faction_id, actor.position, 10.0f, SoundType::Reload, tick, setup.sim);
    events.push(SimEventType::ReloadStart, actor.position.x, actor.position.y, static_cast<float>(actor.entity_id), static_cast<float>(scaled_ms));
}

void WeaponSystem::update_actor(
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
    float dt) {
    if (!actor.active || (actor.flags & kActorFlagAlive) == 0) {
        actor.flags &= ~kActorFlagReloading;
        return;
    }

    // Expire recent-fire visibility reveal flag
    const uint32_t reveal_ticks = ms_to_ticks(setup.sim.fire_reveal_ms, setup.sim.tick_rate);
    if (actor.has_fired_recently && (tick - actor.last_fire_tick) > reveal_ticks) {
        actor.has_fired_recently = false;
    }

    // Weapon swap
    const uint8_t alt_slot = 1u - actor.active_slot;
    if (actor.input.swap_pressed && actor.slots[alt_slot].valid && tick >= actor.swap_end_tick) {
        actor.active_slot = alt_slot;
        actor.is_reloading = false;
        actor.flags &= ~kActorFlagReloading;
        actor.swap_end_tick = tick + ms_to_ticks(setup.sim.swap_ms, setup.sim.tick_rate);
        if (actor.slots[actor.active_slot].weapon_index < setup.weapon_count) {
            actor.current_spread_rad = setup.weapons[actor.slots[actor.active_slot].weapon_index].spread_min_rad;
        }
        return;
    }

    WeaponSlotRuntime& slot = actor.slots[actor.active_slot];
    if (!slot.valid || slot.weapon_index >= setup.weapon_count) {
        return;
    }
    const WeaponDef& weapon = setup.weapons[slot.weapon_index];

    // Spread recovery
    const float recover_rate = (weapon.spread_max_rad - weapon.spread_min_rad) / 0.5f;
    actor.current_spread_rad = std::max(weapon.spread_min_rad, actor.current_spread_rad - recover_rate * dt);

    // Reload completion or movement interruption
    if (actor.is_reloading) {
        if (weapon.reload_interrupt == ReloadInterruptPolicy::Move &&
            actor.move_ratio >= setup.sim.reload_interrupt_move_threshold) {
            actor.is_reloading = false;
            actor.flags &= ~kActorFlagReloading;
        } else if (tick >= actor.reload_end_tick) {
            const uint16_t needed = (weapon.magazine_size > slot.mag_ammo) ? (weapon.magazine_size - slot.mag_ammo) : 0;
            const uint16_t transfer = std::min(needed, slot.reserve_ammo);
            slot.mag_ammo += transfer;
            slot.reserve_ammo -= transfer;
            actor.is_reloading = false;
            actor.flags &= ~kActorFlagReloading;
            events.push(SimEventType::ReloadEnd, actor.position.x, actor.position.y, static_cast<float>(actor.entity_id));
        } else {
            actor.flags |= kActorFlagReloading;
        }
    }

    // Manual reload request
    if (actor.input.reload_pressed && !actor.is_reloading && tick >= actor.swap_end_tick &&
        slot.mag_ammo < weapon.magazine_size && slot.reserve_ammo > 0) {
        begin_reload(actor, weapon, setup, sounds, events, tick);
    }

    // Optional player aim-assist and auto-fire (strictly visible hostiles only!)
    bool auto_fire_trigger = false;
    const float effective_weapon_range = weapon.effective_range * actor.modifiers.weapon_range_mult;
    if (actor.kind == ActorKind::Player && (setup.aim_assist || setup.auto_fire)) {
        const float assist_rad = setup.sim.aim_assist_deg * kDegToRad;
        const float auto_rad = setup.sim.auto_fire_deg * kDegToRad;
        int32_t best_idx = -1;
        float best_dist_sq = effective_weapon_range * effective_weapon_range;
        float best_angle = actor.facing_radians;

        for (uint32_t i = 0; i < actor_count; ++i) {
            const ActorRuntime& other = actors[i];
            if (!other.active || (other.flags & kActorFlagAlive) == 0 || other.entity_id == actor.entity_id) {
                continue;
            }
            if (actor.faction_id < kMaxFactions && other.faction_id < kMaxFactions &&
                faction_hostile[actor.faction_id][other.faction_id] == 0) {
                continue;
            }
            if ((other.flags & kActorFlagVisibleToPlayer) == 0) {
                continue;
            }
            const Vec2 d = other.position - actor.position;
            const float d_sq = length_sq(d);
            if (d_sq > best_dist_sq) {
                continue;
            }
            const float ang = std::atan2(d.y, d.x);
            const float diff = std::fabs(angle_diff(actor.facing_radians, ang));
            if (diff <= assist_rad) {
                // Also verify projectile LOS is clear
                const RayHit proj_hit = grid.raycast(actor.position, other.position, kCellBlockProjectile);
                if (!proj_hit.hit) {
                    best_dist_sq = d_sq;
                    best_idx = static_cast<int32_t>(i);
                    best_angle = ang;
                }
            }
        }

        if (best_idx >= 0) {
            if (setup.aim_assist) {
                actor.facing_radians = best_angle;
            }
            if (setup.auto_fire && std::fabs(angle_diff(actor.facing_radians, best_angle)) <= auto_rad) {
                auto_fire_trigger = true;
            }
        }
    }

    // Firing (firing during reload does NOT interrupt reload per GDD 6.5)
    bool wants_fire = (weapon.fire_mode == FireMode::Auto) ? actor.input.fire_held : actor.input.fire_pressed;
    if (auto_fire_trigger) {
        wants_fire = true;
    }

    if (!wants_fire || actor.is_reloading || tick < actor.swap_end_tick || tick < actor.next_fire_tick) {
        return;
    }

    if (slot.mag_ammo == 0) {
        if (slot.reserve_ammo > 0) {
            begin_reload(actor, weapon, setup, sounds, events, tick);
        } else {
            actor.next_fire_tick = tick + ms_to_ticks(250, setup.sim.tick_rate);
            events.push(SimEventType::Empty, actor.position.x, actor.position.y, static_cast<float>(actor.entity_id));
        }
        return;
    }

    // Execute shot
    --slot.mag_ammo;
    actor.next_fire_tick = tick + ms_to_ticks(weapon.fire_interval_ms, setup.sim.tick_rate);
    actor.last_fire_tick = tick;
    actor.has_fired_recently = true;
    AbilitySystem::cancel_on_fire(actor, setup, events);

    const float move_penalty = 0.3f * (weapon.spread_max_rad - weapon.spread_min_rad) * actor.move_ratio;
    const float spread_rad = clampf((actor.current_spread_rad + move_penalty) * actor.modifiers.spread_mult, 0.0f, weapon.spread_max_rad * 1.5f);

    // Compute safe muzzle origin (never spawn bullet on the far side of an adjacent wall)
    Vec2 muzzle_pos = actor.position + from_angle(actor.facing_radians) * weapon.muzzle_offset;
    const RayHit muzzle_wall = grid.raycast(actor.position, muzzle_pos, kCellBlockProjectile);
    if (muzzle_wall.hit) {
        muzzle_pos = actor.position;
    }

    const uint8_t pellets = (weapon.pellets > 0 && weapon.pellets <= kMaxPellets) ? weapon.pellets : 1;
    for (uint8_t p = 0; p < pellets; ++p) {
        const float jitter = combat_rng.range_float(-spread_rad, spread_rad);
        const float shot_angle = wrap_angle(actor.facing_radians + jitter);
        const Vec2 vel = from_angle(shot_angle) * weapon.projectile_speed;
        projectiles.spawn(
            actor.entity_id,
            actor.faction_id,
            slot.weapon_index,
            weapon.family,
            muzzle_pos,
            vel,
            shot_angle,
            weapon.base_damage,
            effective_weapon_range,
            tick);
    }

    actor.current_spread_rad = std::min(weapon.spread_max_rad, actor.current_spread_rad + weapon.recoil_rad);
    sounds.emit(actor.entity_id, actor.faction_id, actor.position, weapon.sound_intensity, SoundType::Fire, tick, setup.sim);
    events.push(
        SimEventType::Shot,
        muzzle_pos.x,
        muzzle_pos.y,
        actor.facing_radians,
        static_cast<float>(actor.entity_id),
        static_cast<float>(weapon.family));
}

}  // namespace ashline
