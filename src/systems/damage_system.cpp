#include "systems/damage_system.hpp"

#include <algorithm>

namespace ashline {

float DamageSystem::apply_damage(
    ActorRuntime& victim,
    ActorRuntime* attacker,
    float base_damage,
    float dist_mult,
    float hit_mult,
    uint16_t weapon_level,
    const SimConfig& cfg,
    EventQueue& events) {
    if (!victim.active || (victim.flags & kActorFlagAlive) == 0) {
        return 0.0f;
    }

    const float lvl_mult = 1.0f + cfg.weapon_dmg_per_level * static_cast<float>((weapon_level > 1) ? (weapon_level - 1) : 0);
    const float armor_mult = 1.0f;
    float final_damage = base_damage * dist_mult * armor_mult * hit_mult * lvl_mult * victim.modifiers.damage_taken_mult;
    if (final_damage < 0.0f) {
        final_damage = 0.0f;
    }

    float hp_dmg = final_damage;
    if (victim.armor > 0.0f && cfg.armor_absorb > 0.0f) {
        const float absorb_req = final_damage * clampf(cfg.armor_absorb, 0.0f, 1.0f);
        const float absorbed = std::min(victim.armor, absorb_req);
        victim.armor -= absorbed;
        hp_dmg = final_damage - absorbed;
    }

    const float prev_hp = victim.hp;
    victim.hp = std::max(0.0f, victim.hp - hp_dmg);

    if (attacker && attacker != &victim) {
        attacker->damage_dealt += final_damage;
    }

    if (prev_hp > 0.0f && victim.hp <= 0.0f) {
        victim.flags &= ~(kActorFlagAlive | kActorFlagReloading | kActorFlagAbilityActive);
        victim.is_reloading = false;
        victim.ability_active = false;
        victim.velocity = {0.0f, 0.0f};
        if (attacker && attacker != &victim) {
            ++attacker->eliminations;
        }
        events.push(
            SimEventType::Death,
            victim.position.x,
            victim.position.y,
            static_cast<float>(victim.entity_id),
            attacker ? static_cast<float>(attacker->entity_id) : 0.0f,
            static_cast<float>(victim.kind));
    }

    return final_damage;
}

}  // namespace ashline
