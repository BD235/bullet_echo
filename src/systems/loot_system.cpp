#include "systems/loot_system.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

void LootSystem::reset(const MatchSetup& setup, const GridWorld& grid, Pcg32& loot_rng) {
    for (auto& item : items_) {
        item = LootRuntime{};
    }
    next_gen_ = 1;
    active_count_ = 0;
    overflow_count_ = 0;

    if (setup.loot_table_count == 0) {
        return;
    }

    // Spawn seeded ground loot at authored 'l' points (capped safely below kMaxLoot)
    const uint16_t pt_count = grid.loot_point_count();
    const uint16_t max_initial = std::min<uint16_t>(pt_count, 36);
    for (uint16_t i = 0; i < max_initial; ++i) {
        const LootTableEntry& entry = pick_table_entry(setup, loot_rng);
        spawn_loot(entry.kind, entry.def_index, grid.loot_point(i), entry.amount, 0);
    }
}

const LootTableEntry& LootSystem::pick_table_entry(const MatchSetup& setup, Pcg32& rng) const {
    if (setup.loot_total_weight == 0) {
        return setup.loot_table[0];
    }
    uint32_t roll = rng.next_bounded(setup.loot_total_weight);
    for (uint16_t i = 0; i < setup.loot_table_count; ++i) {
        if (roll < setup.loot_table[i].weight) {
            return setup.loot_table[i];
        }
        roll -= setup.loot_table[i].weight;
    }
    return setup.loot_table[setup.loot_table_count - 1];
}

bool LootSystem::spawn_loot(LootKind kind, uint16_t def_index, Vec2 pos, uint16_t amount, uint16_t reserve_amount) {
    for (uint32_t i = 0; i < kMaxLoot; ++i) {
        if (!items_[i].active) {
            LootRuntime& it = items_[i];
            it.generation = next_gen_++;
            if (next_gen_ == 0) next_gen_ = 1;
            it.entity_id = make_entity_id(i, it.generation);
            it.kind = kind;
            it.def_index = def_index;
            it.position = pos;
            it.amount = amount;
            it.reserve_amount = reserve_amount;
            it.active = true;
            ++active_count_;
            return true;
        }
    }
    ++overflow_count_;
    return false;
}

void LootSystem::step_auto_pickups(
    const MatchSetup& setup,
    std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    EventQueue& events) {
    const float r_sq = setup.sim.pickup_radius * setup.sim.pickup_radius;
    uint32_t remaining = 0;

    for (uint32_t i = 0; i < kMaxLoot; ++i) {
        LootRuntime& it = items_[i];
        if (!it.active) {
            continue;
        }
        if (it.kind == LootKind::Weapon) {
            ++remaining;
            continue;
        }

        bool consumed = false;
        for (uint32_t a = 0; a < actor_count; ++a) {
            ActorRuntime& actor = actors[a];
            if (!actor.active || (actor.flags & kActorFlagAlive) == 0) {
                continue;
            }
            if (distance_sq(actor.position, it.position) > r_sq) {
                continue;
            }

            if (it.kind == LootKind::Health) {
                if (actor.hp < actor.max_hp) {
                    const float gain = static_cast<float>(it.amount > 0 ? it.amount : 35);
                    actor.hp = std::min(actor.max_hp, actor.hp + gain);
                    consumed = true;
                }
            } else if (it.kind == LootKind::Armor) {
                if (actor.armor < actor.max_armor) {
                    const float gain = static_cast<float>(it.amount > 0 ? it.amount : 25);
                    actor.armor = std::min(actor.max_armor, actor.armor + gain);
                    consumed = true;
                }
            } else if (it.kind == LootKind::Coin) {
                actor.coins_picked += (it.amount > 0 ? it.amount : 5);
                consumed = true;
            } else if (it.kind == LootKind::Ammo) {
                // Match weapon family in active or alternate slot
                for (int pass = 0; pass < 2 && !consumed; ++pass) {
                    const uint8_t s = (pass == 0) ? actor.active_slot : (1u - actor.active_slot);
                    WeaponSlotRuntime& slot = actor.slots[s];
                    if (!slot.valid || slot.weapon_index >= setup.weapon_count) {
                        continue;
                    }
                    const WeaponDef& w = setup.weapons[slot.weapon_index];
                    if (static_cast<uint16_t>(w.family) == it.def_index && slot.reserve_ammo < w.reserve_capacity) {
                        const uint16_t space = w.reserve_capacity - slot.reserve_ammo;
                        const uint16_t add = std::min(space, it.amount > 0 ? it.amount : w.pickup_ammo);
                        slot.reserve_ammo += add;
                        consumed = true;
                    }
                }
            }

            if (consumed) {
                events.push(
                    SimEventType::Pickup,
                    it.position.x,
                    it.position.y,
                    static_cast<float>(actor.entity_id),
                    static_cast<float>(it.kind),
                    static_cast<float>(it.def_index));
                it.active = false;
                break;
            }
        }

        if (it.active) {
            ++remaining;
        }
    }

    active_count_ = remaining;
}

bool LootSystem::try_interact_door_or_container_or_weapon(
    ActorRuntime& actor,
    const MatchSetup& setup,
    GridWorld& grid,
    const std::array<ActorRuntime, kMaxActors>& actors,
    uint32_t actor_count,
    SoundSystem& sounds,
    EventQueue& events,
    Pcg32& loot_rng,
    uint32_t tick) {
    // 1. Door toggle (only if no alive actor overlaps the door cells when closing)
    const int32_t door_idx = grid.find_nearest_door(actor.position, setup.sim.interact_radius);
    if (door_idx >= 0) {
        const DoorGroup& grp = grid.door(static_cast<uint16_t>(door_idx));
        bool blocked_by_actor = false;
        if (grp.open) {
            const float cs = grid.cell_size();
            const float r = setup.sim.actor_radius;
            for (uint32_t a = 0; a < actor_count && !blocked_by_actor; ++a) {
                if (!actors[a].active || (actors[a].flags & kActorFlagAlive) == 0) continue;
                const Vec2 ap = actors[a].position;
                for (uint8_t c = 0; c < grp.cell_count; ++c) {
                    const float x0 = static_cast<float>(grp.cells[c].x) * cs;
                    const float y0 = static_cast<float>(grp.cells[c].y) * cs;
                    const float qx = clampf(ap.x, x0, x0 + cs);
                    const float qy = clampf(ap.y, y0, y0 + cs);
                    if (distance_sq(ap, {qx, qy}) < r * r) {
                        blocked_by_actor = true;
                        break;
                    }
                }
            }
        }
        if (!blocked_by_actor) {
            const bool new_open = !grp.open;
            grid.set_door_open(static_cast<uint16_t>(door_idx), new_open);
            sounds.emit(actor.entity_id, actor.faction_id, grp.center, 25.0f, SoundType::Door, tick, setup.sim);
            events.push(SimEventType::Door, grp.center.x, grp.center.y, static_cast<float>(door_idx), new_open ? 1.0f : 0.0f);
            return true;
        }
    }

    // 2. Unopened loot container
    const int32_t cont_idx = grid.find_nearest_unopened_container(actor.position, setup.sim.interact_radius);
    if (cont_idx >= 0 && setup.loot_table_count > 0) {
        const ContainerState& cs = grid.container(static_cast<uint16_t>(cont_idx));
        grid.mark_container_opened(static_cast<uint16_t>(cont_idx));
        const int32_t count = loot_rng.range_int(1, 2);
        // Spawn slightly toward the actor so pickups are reachable outside the container cell
        const Vec2 toward = normalized(actor.position - cs.center);
        for (int32_t k = 0; k < count; ++k) {
            const LootTableEntry& entry = pick_table_entry(setup, loot_rng);
            const Vec2 jitter = {loot_rng.range_float(-10.0f, 10.0f), loot_rng.range_float(-10.0f, 10.0f)};
            Vec2 drop_pos = cs.center + toward * 24.0f + jitter;
            grid.resolve_circle(drop_pos, 8.0f);
            spawn_loot(entry.kind, entry.def_index, drop_pos, entry.amount, 0);
        }
        sounds.emit(actor.entity_id, actor.faction_id, cs.center, 18.0f, SoundType::Door, tick, setup.sim);
        events.push(SimEventType::Pickup, cs.center.x, cs.center.y, static_cast<float>(actor.entity_id), 99.0f, static_cast<float>(cont_idx));
        return true;
    }

    // 3. Weapon pickup (swap into active slot and drop old weapon with its ammo)
    const float r_sq = setup.sim.interact_radius * setup.sim.interact_radius;
    int32_t best_loot = -1;
    float best_sq = r_sq;
    for (uint32_t i = 0; i < kMaxLoot; ++i) {
        if (!items_[i].active || items_[i].kind != LootKind::Weapon) {
            continue;
        }
        const float d_sq = distance_sq(actor.position, items_[i].position);
        if (d_sq <= best_sq) {
            best_sq = d_sq;
            best_loot = static_cast<int32_t>(i);
        }
    }
    if (best_loot >= 0) {
        LootRuntime& wl = items_[static_cast<size_t>(best_loot)];
        if (wl.def_index < setup.weapon_count) {
            WeaponSlotRuntime& active_slot = actor.slots[actor.active_slot];
            const uint16_t old_w = active_slot.weapon_index;
            const uint16_t old_mag = active_slot.mag_ammo;
            const uint16_t old_res = active_slot.reserve_ammo;
            const bool had_old = active_slot.valid;

            const WeaponDef& nw = setup.weapons[wl.def_index];
            active_slot.weapon_index = wl.def_index;
            active_slot.mag_ammo = (wl.amount > 0) ? std::min(wl.amount, nw.magazine_size) : nw.magazine_size;
            active_slot.reserve_ammo = (wl.reserve_amount > 0) ? std::min(wl.reserve_amount, nw.reserve_capacity) : nw.pickup_ammo;
            active_slot.valid = true;
            actor.is_reloading = false;
            actor.flags &= ~kActorFlagReloading;
            actor.current_spread_rad = nw.spread_min_rad;

            events.push(SimEventType::Pickup, wl.position.x, wl.position.y, static_cast<float>(actor.entity_id), static_cast<float>(LootKind::Weapon), static_cast<float>(wl.def_index));
            const Vec2 drop_pos = wl.position;
            wl.active = false;
            if (had_old) {
                spawn_loot(LootKind::Weapon, old_w, drop_pos, old_mag, old_res);
            }
            return true;
        }
    }

    return false;
}

InteractKind LootSystem::query_player_interact_hint(
    const ActorRuntime& player,
    const MatchSetup& setup,
    const GridWorld& grid,
    const ObjectiveState* active_objective) const {
    if (!player.active || (player.flags & kActorFlagAlive) == 0) {
        return InteractKind::None;
    }
    const float r = setup.sim.interact_radius;
    if (active_objective && !active_objective->completed) {
        if (active_objective->kind == ObjectiveKind::RelayHold &&
            distance_sq(player.position, active_objective->position) <= r * r) {
            return InteractKind::RelayHold;
        }
        if (active_objective->kind == ObjectiveKind::RetrieveCache &&
            distance_sq(player.position, active_objective->position) <= r * r) {
            return InteractKind::CacheRetrieve;
        }
    }
    if (grid.find_nearest_door(player.position, r) >= 0) {
        return InteractKind::DoorToggle;
    }
    if (grid.find_nearest_unopened_container(player.position, r) >= 0) {
        return InteractKind::ContainerOpen;
    }
    for (uint32_t i = 0; i < kMaxLoot; ++i) {
        if (items_[i].active && items_[i].kind == LootKind::Weapon &&
            distance_sq(player.position, items_[i].position) <= r * r) {
            return InteractKind::WeaponPickup;
        }
    }
    return InteractKind::None;
}

}  // namespace ashline
