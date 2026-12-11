#include "systems/ability_system.hpp"

namespace ashline {

void AbilitySystem::update_actor(
    ActorRuntime& actor,
    const MatchSetup& setup,
    SoundSystem& sounds,
    EventQueue& events,
    uint32_t tick) {
    actor.modifiers = ActorModifiers{};
    if (!actor.active || (actor.flags & kActorFlagAlive) == 0) {
        actor.ability_active = false;
        actor.flags &= ~kActorFlagAbilityActive;
        return;
    }

    if (actor.hero_index >= setup.hero_count) {
        return;
    }
    const uint16_t ab_idx = setup.heroes[actor.hero_index].ability_index;
    if (ab_idx >= setup.ability_count) {
        return;
    }
    const AbilityDef& ab = setup.abilities[ab_idx];

    if (actor.ability_active && tick >= actor.ability_end_tick) {
        actor.ability_active = false;
        events.push(SimEventType::Ability, actor.position.x, actor.position.y, static_cast<float>(actor.entity_id), 0.0f, static_cast<float>(ab_idx));
    }

    if (actor.input.ability_pressed && !actor.ability_active && tick >= actor.ability_ready_tick) {
        actor.ability_active = true;
        actor.ability_end_tick = tick + ms_to_ticks(ab.duration_ms, setup.sim.tick_rate);
        actor.ability_ready_tick = tick + ms_to_ticks(ab.cooldown_ms, setup.sim.tick_rate);
        if (ab.sound_intensity > 0.0f) {
            sounds.emit(actor.entity_id, actor.faction_id, actor.position, ab.sound_intensity, SoundType::Ability, tick, setup.sim);
        }
        events.push(SimEventType::Ability, actor.position.x, actor.position.y, static_cast<float>(actor.entity_id), 1.0f, static_cast<float>(ab_idx));
    }

    if (actor.ability_active) {
        actor.flags |= kActorFlagAbilityActive;
        switch (ab.effect_type) {
            case AbilityEffectType::HearingBoost:
                actor.modifiers.hearing_mult = ab.effect_magnitude;
                break;
            case AbilityEffectType::ReloadSpreadBoost:
                actor.modifiers.reload_mult = 0.5f;
                actor.modifiers.spread_mult = 0.7f;
                break;
            case AbilityEffectType::DamageReduction:
                actor.modifiers.damage_taken_mult = 0.5f;
                actor.modifiers.speed_mult = 0.7f;
                break;
            case AbilityEffectType::RangeVisionBoost:
                actor.modifiers.vision_range_mult = ab.effect_magnitude;
                actor.modifiers.weapon_range_mult = 1.25f;
                break;
            case AbilityEffectType::StealthNoise:
                actor.modifiers.noise_mult = ab.effect_magnitude;
                break;
        }
    } else {
        actor.flags &= ~kActorFlagAbilityActive;
    }
}

void AbilitySystem::cancel_on_fire(
    ActorRuntime& actor,
    const MatchSetup& setup,
    EventQueue& events) {
    if (!actor.ability_active || actor.hero_index >= setup.hero_count) {
        return;
    }
    const uint16_t ab_idx = setup.heroes[actor.hero_index].ability_index;
    if (ab_idx >= setup.ability_count) {
        return;
    }
    if (setup.abilities[ab_idx].cancel_policy == AbilityCancelPolicy::OnFire) {
        actor.ability_active = false;
        actor.flags &= ~kActorFlagAbilityActive;
        events.push(SimEventType::Ability, actor.position.x, actor.position.y, static_cast<float>(actor.entity_id), 0.0f, static_cast<float>(ab_idx));
    }
}

}  // namespace ashline
