#include "bridge/setup_parser.hpp"

#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <algorithm>
#include <cstring>

namespace ashline {

static void copy_cstr(char* dst, size_t cap, const godot::String& src) {
    if (cap == 0) return;
    const godot::CharString utf8 = src.utf8();
    const char* p = utf8.get_data();
    if (!p) {
        dst[0] = '\0';
        return;
    }
    std::strncpy(dst, p, cap - 1);
    dst[cap - 1] = '\0';
}

static WeaponFamily parse_weapon_family(const godot::String& s) {
    if (s == "smg") return WeaponFamily::Smg;
    if (s == "shotgun") return WeaponFamily::Shotgun;
    if (s == "sniper") return WeaponFamily::Sniper;
    if (s == "lmg") return WeaponFamily::Lmg;
    return WeaponFamily::Assault;
}

static FireMode parse_fire_mode(const godot::String& s) {
    return (s == "semi") ? FireMode::Semi : FireMode::Auto;
}

static ReloadInterruptPolicy parse_reload_interrupt(const godot::String& s) {
    return (s == "none") ? ReloadInterruptPolicy::None : ReloadInterruptPolicy::Move;
}

static AbilityEffectType parse_ability_effect(const godot::String& s) {
    if (s == "hearing_boost") return AbilityEffectType::HearingBoost;
    if (s == "reload_spread_boost") return AbilityEffectType::ReloadSpreadBoost;
    if (s == "damage_reduction") return AbilityEffectType::DamageReduction;
    if (s == "range_vision_boost") return AbilityEffectType::RangeVisionBoost;
    if (s == "stealth_noise") return AbilityEffectType::StealthNoise;
    return AbilityEffectType::HearingBoost;
}

static AbilityCancelPolicy parse_cancel_policy(const godot::String& s) {
    return (s == "on_fire") ? AbilityCancelPolicy::OnFire : AbilityCancelPolicy::None;
}

static LootKind parse_loot_kind(const godot::String& s) {
    if (s == "health") return LootKind::Health;
    if (s == "armor") return LootKind::Armor;
    if (s == "weapon") return LootKind::Weapon;
    if (s == "coin") return LootKind::Coin;
    return LootKind::Ammo;
}

static GameMode parse_game_mode(const godot::String& s) {
    if (s == "survival") return GameMode::Survival;
    if (s == "mission") return GameMode::Mission;
    return GameMode::BattleRoyale;
}

bool parse_match_setup(
    const godot::Dictionary& dict,
    MatchSetup& out_setup,
    std::vector<std::string>& out_map_rows,
    std::string& out_error) {
    out_setup = MatchSetup{};
    out_map_rows.clear();
    out_error.clear();

    out_setup.seed = static_cast<uint64_t>(static_cast<int64_t>(dict.get("seed", 1)));
    out_setup.mode = parse_game_mode(dict.get("mode", "battle_royale"));
    out_setup.player_hero_index = static_cast<uint16_t>(int32_t(dict.get("player_hero_index", 0)));
    out_setup.player_primary_weapon = static_cast<uint16_t>(int32_t(dict.get("player_primary_weapon", 0)));
    out_setup.player_alt_weapon = static_cast<uint16_t>(int32_t(dict.get("player_alt_weapon", 1)));
    out_setup.player_hero_level = static_cast<uint16_t>(std::max<int32_t>(1, dict.get("player_hero_level", 1)));
    out_setup.player_primary_level = static_cast<uint16_t>(std::max<int32_t>(1, dict.get("player_primary_level", 1)));
    out_setup.player_alt_level = static_cast<uint16_t>(std::max<int32_t>(1, dict.get("player_alt_level", 1)));
    out_setup.player_cosmetic_index = static_cast<uint16_t>(std::max<int32_t>(0, dict.get("player_cosmetic_index", 0)));

    out_setup.bot_count = static_cast<uint16_t>(clampi(dict.get("bot_count", 15), 0, static_cast<int32_t>(kMaxBots)));
    out_setup.default_ai_profile = static_cast<uint16_t>(std::max<int32_t>(0, dict.get("default_ai_profile", 1)));
    out_setup.aim_sensitivity = clampf(float(dict.get("aim_sensitivity", 1.0)), 0.5f, 2.0f);
    out_setup.aim_assist = bool(dict.get("aim_assist", true));
    out_setup.auto_fire = bool(dict.get("auto_fire", false));
    out_setup.zone_enabled = bool(dict.get("zone_enabled", out_setup.mode == GameMode::BattleRoyale));
    out_setup.zone_start_radius = float(dict.get("zone_start_radius", 1500.0));
    out_setup.mission_bot_count = static_cast<uint16_t>(clampi(dict.get("mission_bot_count", 6), 0, static_cast<int32_t>(kMaxBots)));
    out_setup.mission_ai_profile = static_cast<uint16_t>(std::max<int32_t>(0, dict.get("mission_ai_profile", 1)));

    // sim_config
    if (dict.has("sim_config")) {
        const godot::Dictionary sc = dict["sim_config"];
        SimConfig& s = out_setup.sim;
        s.tick_rate = static_cast<uint32_t>(std::max<int32_t>(1, sc.get("tick_rate", int32_t(kTickRate))));
        s.cell_size = float(sc.get("cell_size", 32.0));
        s.actor_radius = float(sc.get("actor_radius", 13.0));
        s.noise_radius_scale = float(sc.get("noise_radius_scale", 12.0));
        s.wall_sound_atten = float(sc.get("wall_sound_atten", 0.5));
        s.door_sound_atten = float(sc.get("door_sound_atten", 0.7));
        s.max_sound_walls = static_cast<uint32_t>(std::max<int32_t>(0, sc.get("max_sound_walls", 3)));
        s.bush_reveal_distance = float(sc.get("bush_reveal_distance", 96.0));
        s.fire_reveal_ms = static_cast<uint32_t>(std::max<int32_t>(0, sc.get("fire_reveal_ms", 1000)));
        s.last_known_marker_ms = static_cast<uint32_t>(std::max<int32_t>(0, sc.get("last_known_marker_ms", 2000)));
        s.sound_clue_lifetime_ms = static_cast<uint32_t>(std::max<int32_t>(100, sc.get("sound_clue_lifetime_ms", 1500)));
        s.footstep_interval_ms = static_cast<uint32_t>(std::max<int32_t>(50, sc.get("footstep_interval_ms", 350)));
        s.reload_interrupt_move_threshold = float(sc.get("reload_interrupt_move_threshold", 0.9));
        s.swap_ms = static_cast<uint32_t>(std::max<int32_t>(0, sc.get("swap_ms", 300)));
        s.armor_max = float(sc.get("armor_max", 50.0));
        s.armor_absorb = float(sc.get("armor_absorb", 0.5));
        s.aim_assist_deg = float(sc.get("aim_assist_deg", 8.0));
        s.auto_fire_deg = float(sc.get("auto_fire_deg", 5.0));
        s.hero_hp_per_level = float(sc.get("hero_hp_per_level", 3.0));
        s.weapon_dmg_per_level = float(sc.get("weapon_dmg_per_level", 0.02));
        s.interact_radius = float(sc.get("interact_radius", 48.0));
        s.pickup_radius = float(sc.get("pickup_radius", 22.0));
        s.extraction_radius = float(sc.get("extraction_radius", 64.0));
        s.relay_hold_ms = static_cast<uint32_t>(std::max<int32_t>(500, sc.get("relay_hold_ms", 3000)));
        s.wave_intermission_ms = static_cast<uint32_t>(std::max<int32_t>(500, sc.get("wave_intermission_ms", 5000)));
        s.intro_duration_ms = static_cast<uint32_t>(std::max<int32_t>(0, sc.get("intro_duration_ms", 3000)));
    }

    // Weapons
    const godot::Array weapons = dict.get("weapons", godot::Array());
    if (weapons.size() == 0 || weapons.size() > static_cast<int>(kMaxWeapons)) {
        out_error = "weapons array empty or exceeds capacity";
        return false;
    }
    out_setup.weapon_count = static_cast<uint16_t>(weapons.size());
    for (int i = 0; i < weapons.size(); ++i) {
        const godot::Dictionary w = weapons[i];
        WeaponDef& wd = out_setup.weapons[i];
        copy_cstr(wd.id, sizeof(wd.id), w.get("id", ""));
        wd.family = parse_weapon_family(w.get("family", "assault"));
        wd.fire_mode = parse_fire_mode(w.get("fire_mode", "auto"));
        wd.base_damage = float(w.get("base_damage", 10.0));
        wd.fire_interval_ms = static_cast<uint32_t>(std::max<int32_t>(16, w.get("fire_interval_ms", 120)));
        wd.magazine_size = static_cast<uint16_t>(std::max<int32_t>(1, w.get("magazine_size", 30)));
        wd.reserve_capacity = static_cast<uint16_t>(std::max<int32_t>(0, w.get("reserve_capacity", 120)));
        wd.reload_ms = static_cast<uint32_t>(std::max<int32_t>(100, w.get("reload_ms", 1800)));
        wd.projectile_speed = float(w.get("projectile_speed", 1600.0));
        wd.effective_range = float(w.get("effective_range", 600.0));
        wd.spread_min_rad = float(w.get("spread_min", 1.5)) * kDegToRad;
        wd.spread_max_rad = float(w.get("spread_max", 6.0)) * kDegToRad;
        wd.recoil_rad = float(w.get("recoil", 0.5)) * kDegToRad;
        wd.sound_intensity = float(w.get("sound_intensity", 60.0));
        const int32_t pellets = w.get("pellets", 1);
        if (pellets < 1 || pellets > static_cast<int32_t>(kMaxPellets)) {
            out_error = "Weapon pellets out of range 1..12";
            return false;
        }
        wd.pellets = static_cast<uint8_t>(pellets);
        wd.move_speed_multiplier = float(w.get("move_speed_multiplier", 1.0));
        wd.reload_interrupt = parse_reload_interrupt(w.get("reload_interrupt_policy", "move"));
        wd.pickup_ammo = static_cast<uint16_t>(std::max<int32_t>(1, w.get("pickup_ammo", 30)));
        wd.muzzle_offset = float(w.get("muzzle_offset", 18.0));
    }

    // Abilities
    const godot::Array abilities = dict.get("abilities", godot::Array());
    if (abilities.size() == 0 || abilities.size() > static_cast<int>(kMaxAbilities)) {
        out_error = "abilities array empty or exceeds capacity";
        return false;
    }
    out_setup.ability_count = static_cast<uint16_t>(abilities.size());
    for (int i = 0; i < abilities.size(); ++i) {
        const godot::Dictionary a = abilities[i];
        AbilityDef& ad = out_setup.abilities[i];
        copy_cstr(ad.id, sizeof(ad.id), a.get("id", ""));
        ad.duration_ms = static_cast<uint32_t>(std::max<int32_t>(100, a.get("duration_ms", 4000)));
        ad.cooldown_ms = static_cast<uint32_t>(std::max<int32_t>(500, a.get("cooldown_ms", 18000)));
        ad.effect_type = parse_ability_effect(a.get("effect_type", "hearing_boost"));
        ad.effect_magnitude = float(a.get("effect_magnitude", 1.5));
        ad.sound_intensity = float(a.get("sound_intensity", 15.0));
        ad.visibility_effect = bool(a.get("visibility_effect", false));
        ad.cancel_policy = parse_cancel_policy(a.get("cancel_policy", "none"));
    }

    // Heroes
    const godot::Array heroes = dict.get("heroes", godot::Array());
    if (heroes.size() == 0 || heroes.size() > static_cast<int>(kMaxHeroes)) {
        out_error = "heroes array empty or exceeds capacity";
        return false;
    }
    out_setup.hero_count = static_cast<uint16_t>(heroes.size());
    for (int i = 0; i < heroes.size(); ++i) {
        const godot::Dictionary h = heroes[i];
        HeroDef& hd = out_setup.heroes[i];
        copy_cstr(hd.id, sizeof(hd.id), h.get("id", ""));
        hd.base_hp = float(h.get("base_hp", 100.0));
        hd.movement_speed = float(h.get("movement_speed", 210.0));
        hd.fov_radians = float(h.get("fov_degrees", 90.0)) * kDegToRad;
        hd.vision_range = float(h.get("vision_range", 600.0));
        hd.noise_multiplier = float(h.get("noise_multiplier", 1.0));
        hd.armor_value = float(h.get("armor_value", 0.0));
        hd.primary_weapon_index = static_cast<uint16_t>(clampi(h.get("primary_weapon_index", 0), 0, out_setup.weapon_count - 1));
        hd.alternate_weapon_index = static_cast<uint16_t>(clampi(h.get("alternate_weapon_index", 0), 0, out_setup.weapon_count - 1));
        hd.ability_index = static_cast<uint16_t>(clampi(h.get("ability_index", 0), 0, out_setup.ability_count - 1));
        hd.upgrade_cap = static_cast<uint16_t>(std::max<int32_t>(1, h.get("upgrade_cap", 5)));
    }

    // AI profiles
    const godot::Array ai_profs = dict.get("ai_profiles", godot::Array());
    if (ai_profs.size() == 0 || ai_profs.size() > static_cast<int>(kMaxAiProfiles)) {
        out_error = "ai_profiles array empty or exceeds capacity";
        return false;
    }
    out_setup.ai_profile_count = static_cast<uint16_t>(ai_profs.size());
    for (int i = 0; i < ai_profs.size(); ++i) {
        const godot::Dictionary p = ai_profs[i];
        AIProfileDef& pd = out_setup.ai_profiles[i];
        copy_cstr(pd.id, sizeof(pd.id), p.get("id", ""));
        pd.decision_interval_ms = static_cast<uint32_t>(std::max<int32_t>(50, p.get("decision_interval_ms", 200)));
        pd.aim_error_rad = float(p.get("aim_error_degrees", 5.0)) * kDegToRad;
        pd.hearing_multiplier = float(p.get("hearing_multiplier", 1.0));
        pd.memory_duration_ms = static_cast<uint32_t>(std::max<int32_t>(500, p.get("memory_duration_ms", 6000)));
        pd.search_duration_ms = static_cast<uint32_t>(std::max<int32_t>(500, p.get("search_duration_ms", 8000)));
        pd.cover_preference = float(p.get("cover_preference", 0.4));
        pd.aggression = float(p.get("aggression", 0.6));
        pd.loot_priority = float(p.get("loot_priority", 0.5));
        pd.reaction_time_ms = static_cast<uint32_t>(std::max<int32_t>(0, p.get("reaction_time_ms", 300)));
        pd.sound_precision_px = float(p.get("sound_precision_px", 110.0));
    }

    // Zone phases
    const godot::Array zphases = dict.get("zone_phases", godot::Array());
    out_setup.zone_phase_count = static_cast<uint16_t>(std::min<int>(zphases.size(), static_cast<int>(kMaxZonePhases)));
    for (int i = 0; i < out_setup.zone_phase_count; ++i) {
        const godot::Dictionary z = zphases[i];
        ZonePhaseDef& zd = out_setup.zone_phases[i];
        zd.phase_index = static_cast<uint16_t>(int32_t(z.get("phase_index", i)));
        zd.wait_ms = static_cast<uint32_t>(std::max<int32_t>(0, z.get("wait_ms", 30000)));
        zd.shrink_ms = static_cast<uint32_t>(std::max<int32_t>(1000, z.get("shrink_ms", 20000)));
        const godot::Variant tc = z.get("target_center", godot::Variant());
        if (tc.get_type() == godot::Variant::VECTOR2) {
            const godot::Vector2 v = tc;
            zd.has_target_center = true;
            zd.target_center = {v.x, v.y};
        } else {
            zd.has_target_center = false;
        }
        zd.target_radius = float(z.get("target_radius", 600.0));
        zd.damage_per_second = float(z.get("damage_per_second", 2.0));
    }

    // Loot table
    const godot::Array loot = dict.get("loot_table", godot::Array());
    out_setup.loot_table_count = static_cast<uint16_t>(std::min<int>(loot.size(), static_cast<int>(kMaxLootTableEntries)));
    uint32_t total_weight = 0;
    for (int i = 0; i < out_setup.loot_table_count; ++i) {
        const godot::Dictionary l = loot[i];
        LootTableEntry& le = out_setup.loot_table[i];
        le.kind = parse_loot_kind(l.get("kind", "ammo"));
        le.def_index = static_cast<uint16_t>(std::max<int32_t>(0, l.get("def_index", 0)));
        le.amount = static_cast<uint16_t>(std::max<int32_t>(0, l.get("amount", 0)));
        le.weight = static_cast<uint32_t>(std::max<int32_t>(1, l.get("weight", 10)));
        total_weight += le.weight;
    }
    out_setup.loot_total_weight = total_weight;

    // Waves
    const godot::Array waves = dict.get("waves", godot::Array());
    out_setup.wave_count = static_cast<uint16_t>(std::min<int>(waves.size(), static_cast<int>(kMaxWaves)));
    for (int i = 0; i < out_setup.wave_count; ++i) {
        const godot::Dictionary w = waves[i];
        out_setup.waves[i].bot_count = static_cast<uint16_t>(clampi(w.get("bot_count", 3), 1, static_cast<int32_t>(kMaxBots)));
        out_setup.waves[i].ai_profile_index = static_cast<uint16_t>(clampi(w.get("ai_profile_index", 0), 0, out_setup.ai_profile_count - 1));
    }

    // Map rows
    const godot::Array rows = dict.get("map_rows", godot::Array());
    if (rows.size() == 0 || rows.size() > static_cast<int>(kMaxGridH)) {
        out_error = "map_rows empty or exceeds max height 128";
        return false;
    }
    const godot::String first_row = rows[0];
    const int col_count = first_row.length();
    if (col_count == 0 || col_count > static_cast<int>(kMaxGridW)) {
        out_error = "map_rows width invalid or exceeds 128";
        return false;
    }
    out_map_rows.reserve(static_cast<size_t>(rows.size()));
    for (int i = 0; i < rows.size(); ++i) {
        const godot::String r = rows[i];
        if (r.length() != col_count) {
            out_error = "map_rows have inconsistent widths";
            return false;
        }
        const godot::CharString u = r.utf8();
        out_map_rows.emplace_back(u.get_data() ? u.get_data() : "");
    }

    return true;
}

}  // namespace ashline
