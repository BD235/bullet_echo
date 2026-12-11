#include "bridge/ashline_simulation.hpp"

#include "bridge/setup_parser.hpp"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <vector>

namespace godot {

void AshlineSimulation::_bind_methods() {
    ClassDB::bind_method(D_METHOD("setup", "cfg"), &AshlineSimulation::setup);
    ClassDB::bind_method(D_METHOD("get_last_error"), &AshlineSimulation::get_last_error);
    ClassDB::bind_method(D_METHOD("set_player_input", "move", "aim", "aim_active", "buttons_bitmask"), &AshlineSimulation::set_player_input);
    ClassDB::bind_method(D_METHOD("step", "delta"), &AshlineSimulation::step);
    ClassDB::bind_method(D_METHOD("get_interpolation_alpha"), &AshlineSimulation::get_interpolation_alpha);
    ClassDB::bind_method(D_METHOD("get_protocol"), &AshlineSimulation::get_protocol);
    ClassDB::bind_method(D_METHOD("get_actor_snapshot"), &AshlineSimulation::get_actor_snapshot);
    ClassDB::bind_method(D_METHOD("get_projectile_snapshot"), &AshlineSimulation::get_projectile_snapshot);
    ClassDB::bind_method(D_METHOD("get_loot_snapshot"), &AshlineSimulation::get_loot_snapshot);
    ClassDB::bind_method(D_METHOD("get_player_fov_polygon"), &AshlineSimulation::get_player_fov_polygon);
    ClassDB::bind_method(D_METHOD("get_sound_clues"), &AshlineSimulation::get_sound_clues);
    ClassDB::bind_method(D_METHOD("get_hud_state"), &AshlineSimulation::get_hud_state);
    ClassDB::bind_method(D_METHOD("drain_events"), &AshlineSimulation::drain_events);
    ClassDB::bind_method(D_METHOD("get_match_result"), &AshlineSimulation::get_match_result);
    ClassDB::bind_method(D_METHOD("get_perf_counters"), &AshlineSimulation::get_perf_counters);
    ClassDB::bind_method(D_METHOD("get_state_hash"), &AshlineSimulation::get_state_hash);
    ClassDB::bind_method(D_METHOD("get_debug_bot_states"), &AshlineSimulation::get_debug_bot_states);
    ClassDB::bind_method(D_METHOD("debug_force_spawn_projectile", "pos", "vel", "damage", "range"), &AshlineSimulation::debug_force_spawn_projectile);
    ClassDB::bind_method(D_METHOD("debug_set_ai_enabled", "enabled"), &AshlineSimulation::debug_set_ai_enabled);
    ClassDB::bind_method(D_METHOD("debug_refill_player"), &AshlineSimulation::debug_refill_player);
    ClassDB::bind_method(D_METHOD("debug_prepare_player_reload"), &AshlineSimulation::debug_prepare_player_reload);
    ClassDB::bind_method(D_METHOD("debug_set_player_loadout", "primary_weapon_idx", "alt_weapon_idx", "cosmetic_idx"), &AshlineSimulation::debug_set_player_loadout);
    ClassDB::bind_method(D_METHOD("debug_set_player_hero", "hero_idx"), &AshlineSimulation::debug_set_player_hero);
    ClassDB::bind_method(D_METHOD("debug_apply_player_tuning", "move_speed", "fov_deg", "vision_range", "noise_mult", "max_hp", "max_armor", "fire_rate_mult", "reload_speed_mult", "spread_mult", "projectile_speed", "aim_assist", "auto_fire", "god_mode", "infinite_ammo", "instant_ability"), &AshlineSimulation::debug_apply_player_tuning);
    ClassDB::bind_method(D_METHOD("get_debug_actor_fov_polygon", "slot_idx"), &AshlineSimulation::get_debug_actor_fov_polygon);
    ClassDB::bind_method(D_METHOD("get_debug_active_sounds"), &AshlineSimulation::get_debug_active_sounds);
    ClassDB::bind_method(D_METHOD("get_debug_player_metrics"), &AshlineSimulation::get_debug_player_metrics);
}

bool AshlineSimulation::setup(const Dictionary& cfg) {
    ashline::MatchSetup parsed{};
    std::vector<std::string> rows_storage;
    std::string err;
    if (!ashline::parse_match_setup(cfg, parsed, rows_storage, err)) {
        last_error_ = err;
        return false;
    }
    std::vector<const char*> row_ptrs;
    row_ptrs.reserve(rows_storage.size());
    for (const auto& s : rows_storage) {
        row_ptrs.push_back(s.c_str());
    }
    const uint16_t h = static_cast<uint16_t>(row_ptrs.size());
    const uint16_t w = static_cast<uint16_t>(rows_storage[0].size());
    if (!world_.setup(parsed, row_ptrs.data(), h, w, err)) {
        last_error_ = err;
        return false;
    }
    last_error_.clear();
    hud_state_.resize(37);
    return true;
}

String AshlineSimulation::get_last_error() const {
    return String::utf8(last_error_.c_str());
}

void AshlineSimulation::set_player_input(Vector2 move, Vector2 aim, bool aim_active, int32_t buttons_bitmask) {
    world_.set_player_input({move.x, move.y}, {aim.x, aim.y}, aim_active, static_cast<uint32_t>(buttons_bitmask));
}

int32_t AshlineSimulation::step(double delta) {
    return static_cast<int32_t>(world_.step(static_cast<float>(delta)));
}

float AshlineSimulation::get_interpolation_alpha() const {
    return world_.get_interpolation_alpha();
}

Dictionary AshlineSimulation::get_protocol() const {
    Dictionary proto;
    proto["protocol_version"] = static_cast<int32_t>(ashline::kProtocolVersion);
    proto["actor_stride"] = static_cast<int32_t>(ashline::kActorStride);
    proto["projectile_stride"] = static_cast<int32_t>(ashline::kProjectileStride);
    proto["loot_stride"] = static_cast<int32_t>(ashline::kLootStride);
    proto["sound_clue_stride"] = static_cast<int32_t>(ashline::kSoundClueStride);
    proto["event_stride"] = static_cast<int32_t>(ashline::kEventStride);

    Dictionary af;
    af["id"] = 0; af["kind"] = 1; af["x"] = 2; af["y"] = 3;
    af["prev_x"] = 4; af["prev_y"] = 5; af["facing"] = 6; af["move_angle"] = 7;
    af["move_ratio"] = 8; af["hp"] = 9; af["max_hp"] = 10; af["armor"] = 11;
    af["flags"] = 12; af["hero_index"] = 13; af["weapon_index"] = 14; af["ai_state"] = 15;
    af["faction"] = 16; af["reload_progress"] = 17; af["cosmetic_index"] = 18; af["reserved"] = 19;
    proto["actor_fields"] = af;

    Dictionary hf;
    hf["hp"] = 0; hf["max_hp"] = 1; hf["armor"] = 2; hf["max_armor"] = 3;
    hf["active_slot"] = 4; hf["weapon_index"] = 5; hf["alt_weapon_index"] = 6;
    hf["mag_ammo"] = 7; hf["reserve_ammo"] = 8; hf["is_reloading"] = 9;
    hf["reload_progress"] = 10; hf["ability_ready"] = 11; hf["ability_active"] = 12;
    hf["ability_cd_remaining"] = 13; hf["ability_cd_total"] = 14;
    hf["alive_count"] = 15; hf["eliminations"] = 16;
    hf["zone_enabled"] = 17; hf["zone_stage"] = 18; hf["zone_phase"] = 19;
    hf["zone_time_remaining"] = 20; hf["zone_radius"] = 21;
    hf["zone_center_x"] = 22; hf["zone_center_y"] = 23;
    hf["zone_next_radius"] = 24; hf["zone_next_x"] = 25; hf["zone_next_y"] = 26;
    hf["outside_zone"] = 27; hf["wave_current"] = 28; hf["wave_total"] = 29;
    hf["objective_index"] = 30; hf["objective_total"] = 31; hf["objective_progress"] = 32;
    hf["interact_hint"] = 33; hf["match_time_sec"] = 34; hf["match_phase"] = 35;
    hf["coins_picked"] = 36;
    proto["hud_fields"] = hf;

    Dictionary et;
    et["SHOT"] = 0; et["HIT_ACTOR"] = 1; et["HIT_WALL"] = 2; et["DEATH"] = 3;
    et["RELOAD_START"] = 4; et["RELOAD_END"] = 5; et["EMPTY"] = 6; et["PICKUP"] = 7;
    et["DOOR"] = 8; et["ABILITY"] = 9; et["ZONE_PHASE"] = 10; et["WAVE_START"] = 11;
    et["OBJECTIVE"] = 12; et["FOOTSTEP"] = 13; et["LOST_SIGHT"] = 14; et["MATCH_END"] = 15;
    proto["event_types"] = et;

    Dictionary fl;
    fl["ALIVE"] = static_cast<int32_t>(ashline::kActorFlagAlive);
    fl["VISIBLE_TO_PLAYER"] = static_cast<int32_t>(ashline::kActorFlagVisibleToPlayer);
    fl["RELOADING"] = static_cast<int32_t>(ashline::kActorFlagReloading);
    fl["IN_BUSH"] = static_cast<int32_t>(ashline::kActorFlagInBush);
    fl["ABILITY_ACTIVE"] = static_cast<int32_t>(ashline::kActorFlagAbilityActive);
    fl["IS_PLAYER"] = static_cast<int32_t>(ashline::kActorFlagIsPlayer);
    proto["flags"] = fl;

    Dictionary ais;
    ais["IDLE"] = 0; ais["PATROL"] = 1; ais["EXPLORE"] = 2; ais["INVESTIGATE_SOUND"] = 3;
    ais["SEARCH_LAST_KNOWN"] = 4; ais["CHASE"] = 5; ais["ENGAGE"] = 6;
    ais["TAKE_COVER"] = 7; ais["RETREAT"] = 8; ais["LOOT"] = 9; ais["DEAD"] = 10;
    proto["ai_states"] = ais;

    Dictionary btns;
    btns["FIRE"] = static_cast<int32_t>(ashline::kBtnFire);
    btns["RELOAD"] = static_cast<int32_t>(ashline::kBtnReload);
    btns["ABILITY"] = static_cast<int32_t>(ashline::kBtnAbility);
    btns["INTERACT"] = static_cast<int32_t>(ashline::kBtnInteract);
    btns["SWAP"] = static_cast<int32_t>(ashline::kBtnSwap);
    proto["buttons"] = btns;

    return proto;
}

PackedFloat32Array AshlineSimulation::get_actor_snapshot() {
    const uint32_t n = world_.actor_count();
    actor_snapshot_.resize(static_cast<int64_t>(n * ashline::kActorStride));
    float* dst = actor_snapshot_.ptrw();
    const auto& actors = world_.actors();
    const auto& bots = world_.bot_ai();
    const uint32_t tick = world_.tick_count();

    for (uint32_t i = 0; i < n; ++i) {
        const ashline::ActorRuntime& a = actors[i];
        float* row = dst + i * ashline::kActorStride;
        row[0] = static_cast<float>(a.entity_id);
        row[1] = static_cast<float>(a.kind);
        row[2] = a.position.x;
        row[3] = a.position.y;
        row[4] = a.prev_position.x;
        row[5] = a.prev_position.y;
        row[6] = a.facing_radians;
        row[7] = a.move_angle;
        row[8] = a.move_ratio;
        row[9] = a.hp;
        row[10] = a.max_hp;
        row[11] = a.armor;
        row[12] = static_cast<float>(a.flags);
        row[13] = static_cast<float>(a.hero_index);
        row[14] = static_cast<float>(a.slots[a.active_slot].weapon_index);
        row[15] = (i > 0 && (i - 1u) < ashline::kMaxBots) ? static_cast<float>(bots[i - 1u].state) : 0.0f;
        row[16] = static_cast<float>(a.faction_id);

        float rel_prog = 0.0f;
        if (a.is_reloading && a.reload_end_tick > a.reload_start_tick) {
            rel_prog = ashline::clampf(
                static_cast<float>(tick - a.reload_start_tick) / static_cast<float>(a.reload_end_tick - a.reload_start_tick),
                0.0f,
                1.0f);
        }
        row[17] = rel_prog;
        row[18] = static_cast<float>(a.cosmetic_index);
        row[19] = 0.0f;
    }
    return actor_snapshot_;
}

PackedFloat32Array AshlineSimulation::get_projectile_snapshot() {
    const auto& bullets = world_.projectiles().bullets();
    const uint32_t active_n = world_.projectiles().active_count();
    projectile_snapshot_.resize(static_cast<int64_t>(active_n * ashline::kProjectileStride));
    float* dst = projectile_snapshot_.ptrw();
    uint32_t written = 0;
    for (uint32_t i = 0; i < ashline::kMaxProjectiles && written < active_n; ++i) {
        if (!bullets[i].active) continue;
        float* row = dst + written * ashline::kProjectileStride;
        row[0] = bullets[i].position.x;
        row[1] = bullets[i].position.y;
        row[2] = bullets[i].prev_position.x;
        row[3] = bullets[i].prev_position.y;
        row[4] = bullets[i].angle;
        row[5] = static_cast<float>(bullets[i].family);
        ++written;
    }
    if (written < active_n) {
        projectile_snapshot_.resize(static_cast<int64_t>(written * ashline::kProjectileStride));
    }
    return projectile_snapshot_;
}

PackedFloat32Array AshlineSimulation::get_loot_snapshot() {
    const auto& items = world_.loot().items();
    const uint32_t active_n = world_.loot().active_count();
    loot_snapshot_.resize(static_cast<int64_t>(active_n * ashline::kLootStride));
    float* dst = loot_snapshot_.ptrw();
    uint32_t written = 0;
    for (uint32_t i = 0; i < ashline::kMaxLoot && written < active_n; ++i) {
        if (!items[i].active) continue;
        float* row = dst + written * ashline::kLootStride;
        row[0] = static_cast<float>(items[i].entity_id);
        row[1] = static_cast<float>(items[i].kind);
        row[2] = static_cast<float>(items[i].def_index);
        row[3] = items[i].position.x;
        row[4] = items[i].position.y;
        ++written;
    }
    if (written < active_n) {
        loot_snapshot_.resize(static_cast<int64_t>(written * ashline::kLootStride));
    }
    return loot_snapshot_;
}

PackedVector2Array AshlineSimulation::get_player_fov_polygon() {
    const auto& fov = world_.fov_cache();
    fov_polygon_.resize(static_cast<int64_t>(fov.point_count));
    Vector2* dst = fov_polygon_.ptrw();
    for (uint32_t i = 0; i < fov.point_count; ++i) {
        dst[i] = Vector2(fov.points[i].x, fov.points[i].y);
    }
    return fov_polygon_;
}

PackedFloat32Array AshlineSimulation::get_sound_clues() {
    const uint32_t n = world_.sounds().clue_count();
    const auto& clues = world_.sounds().clues();
    sound_clues_.resize(static_cast<int64_t>(n * ashline::kSoundClueStride));
    float* dst = sound_clues_.ptrw();
    for (uint32_t i = 0; i < n; ++i) {
        float* row = dst + i * ashline::kSoundClueStride;
        row[0] = clues[i].dir_x;
        row[1] = clues[i].dir_y;
        row[2] = clues[i].intensity01;
        row[3] = clues[i].age01;
    }
    return sound_clues_;
}

PackedFloat32Array AshlineSimulation::get_hud_state() {
    if (hud_state_.size() != 37) {
        hud_state_.resize(37);
    }
    float* d = hud_state_.ptrw();
    if (!world_.is_initialized() || world_.actor_count() == 0) {
        std::fill_n(d, 37, 0.0f);
        return hud_state_;
    }

    const ashline::ActorRuntime& p = world_.actors()[0];
    const ashline::MatchSetup& scfg = world_.setup_cfg();
    const uint32_t tick = world_.tick_count();
    const uint32_t tr = std::max(1u, scfg.sim.tick_rate);

    d[0] = p.hp;
    d[1] = p.max_hp;
    d[2] = p.armor;
    d[3] = p.max_armor;
    d[4] = static_cast<float>(p.active_slot);
    d[5] = static_cast<float>(p.slots[p.active_slot].weapon_index);
    const uint8_t alt_s = 1u - p.active_slot;
    d[6] = p.slots[alt_s].valid ? static_cast<float>(p.slots[alt_s].weapon_index) : -1.0f;
    d[7] = static_cast<float>(p.slots[p.active_slot].mag_ammo);
    d[8] = static_cast<float>(p.slots[p.active_slot].reserve_ammo);
    d[9] = p.is_reloading ? 1.0f : 0.0f;
    d[10] = (p.is_reloading && p.reload_end_tick > p.reload_start_tick)
                ? ashline::clampf(static_cast<float>(tick - p.reload_start_tick) / static_cast<float>(p.reload_end_tick - p.reload_start_tick), 0.0f, 1.0f)
                : 0.0f;

    const bool ab_ready = (!p.ability_active && tick >= p.ability_ready_tick);
    d[11] = ab_ready ? 1.0f : 0.0f;
    d[12] = p.ability_active ? 1.0f : 0.0f;
    d[13] = (tick < p.ability_ready_tick) ? static_cast<float>(p.ability_ready_tick - tick) / static_cast<float>(tr) : 0.0f;
    const uint16_t ab_idx = (p.hero_index < scfg.hero_count) ? scfg.heroes[p.hero_index].ability_index : 0;
    d[14] = (ab_idx < scfg.ability_count) ? static_cast<float>(scfg.abilities[ab_idx].cooldown_ms) / 1000.0f : 18.0f;

    const auto& mr = world_.match_rules();
    d[15] = static_cast<float>(mr.alive_count());
    d[16] = static_cast<float>(p.eliminations);

    const auto& zn = world_.zone();
    d[17] = zn.enabled() ? 1.0f : 0.0f;
    d[18] = static_cast<float>(zn.stage());
    d[19] = static_cast<float>(zn.phase_index());
    d[20] = zn.stage_time_remaining_sec(tick, tr);
    d[21] = zn.current_radius();
    d[22] = zn.current_center().x;
    d[23] = zn.current_center().y;
    d[24] = zn.target_radius();
    d[25] = zn.target_center().x;
    d[26] = zn.target_center().y;
    d[27] = (zn.enabled() && !zn.is_inside_safe(p.position)) ? 1.0f : 0.0f;

    d[28] = static_cast<float>(mr.current_wave());
    d[29] = static_cast<float>(mr.total_waves());
    d[30] = static_cast<float>(mr.active_objective_index());
    d[31] = static_cast<float>(mr.objective_count());
    d[32] = mr.active_objective() ? mr.active_objective()->progress : 1.0f;
    d[33] = static_cast<float>(world_.player_interact_hint());
    d[34] = static_cast<float>(world_.match_time_ms()) / 1000.0f;
    d[35] = static_cast<float>(mr.phase());
    d[36] = static_cast<float>(p.coins_picked);
    return hud_state_;
}

PackedFloat32Array AshlineSimulation::drain_events() {
    auto& eq = world_.events();
    const uint32_t n = eq.count();
    events_out_.resize(static_cast<int64_t>(n * ashline::kEventStride));
    float* dst = events_out_.ptrw();
    const ashline::SimEvent* src = eq.data();
    for (uint32_t i = 0; i < n; ++i) {
        float* row = dst + i * ashline::kEventStride;
        row[0] = static_cast<float>(src[i].type);
        row[1] = src[i].x;
        row[2] = src[i].y;
        row[3] = src[i].a;
        row[4] = src[i].b;
        row[5] = src[i].c;
    }
    eq.reset_read();
    return events_out_;
}

Dictionary AshlineSimulation::get_match_result() const {
    Dictionary res;
    if (!world_.is_initialized() || world_.actor_count() == 0) {
        return res;
    }
    const ashline::ActorRuntime& p = world_.actors()[0];
    const auto& mr = world_.match_rules();
    const ashline::MatchPhase ph = mr.phase();
    String outcome = "ongoing";
    if (ph == ashline::MatchPhase::Victory) outcome = "victory";
    else if (ph == ashline::MatchPhase::Defeat) outcome = "defeat";

    res["outcome"] = outcome;
    res["rank"] = static_cast<int32_t>(mr.player_rank());
    res["eliminations"] = static_cast<int32_t>(p.eliminations);
    res["damage_dealt"] = p.damage_dealt;
    res["survival_time_ms"] = static_cast<int64_t>(world_.survival_time_ms());
    res["waves_cleared"] = static_cast<int32_t>((ph == ashline::MatchPhase::Victory) ? mr.total_waves() : (mr.current_wave() > 0 ? mr.current_wave() - 1 : 0));
    res["objectives_completed"] = static_cast<int32_t>(mr.active_objective_index());
    res["coins_picked"] = static_cast<int32_t>(p.coins_picked);
    res["seed"] = static_cast<int64_t>(world_.setup_cfg().seed);
    return res;
}

Dictionary AshlineSimulation::get_perf_counters() const {
    Dictionary d;
    const auto& pc = world_.perf();
    d["total_ticks"] = static_cast<int64_t>(pc.total_ticks);
    d["last_tick_ms"] = pc.last_tick_ms;
    d["max_tick_ms"] = pc.max_tick_ms;
    d["last_ai_ms"] = pc.last_ai_ms;
    d["last_path_ms"] = pc.last_path_ms;
    d["last_fov_ms"] = pc.last_fov_ms;
    d["active_actors"] = static_cast<int32_t>(pc.active_actors);
    d["active_projectiles"] = static_cast<int32_t>(pc.active_projectiles);
    d["active_loot"] = static_cast<int32_t>(pc.active_loot);
    d["active_sounds"] = static_cast<int32_t>(pc.active_sounds);
    d["fov_ray_count"] = static_cast<int32_t>(pc.fov_ray_count);
    d["path_searches_last_tick"] = static_cast<int32_t>(pc.path_searches_last_tick);
    d["projectile_overflow_count"] = static_cast<int32_t>(pc.projectile_overflow_count);
    d["loot_overflow_count"] = static_cast<int32_t>(pc.loot_overflow_count);
    d["event_overflow_count"] = static_cast<int32_t>(pc.event_overflow_count);
    d["dropped_time_events"] = static_cast<int32_t>(pc.dropped_time_events);
    return d;
}

int64_t AshlineSimulation::get_state_hash() const {
    return static_cast<int64_t>(world_.get_state_hash());
}

Array AshlineSimulation::get_debug_bot_states() const {
    Array arr;
    const uint32_t n = world_.actor_count();
    const auto& actors = world_.actors();
    const auto& bots = world_.bot_ai();
    for (uint32_t i = 1; i < n; ++i) {
        Dictionary d;
        d["entity_id"] = static_cast<int32_t>(actors[i].entity_id);
        d["x"] = actors[i].position.x;
        d["y"] = actors[i].position.y;
        d["hp"] = actors[i].hp;
        d["ai_state"] = static_cast<int32_t>(bots[i - 1u].state);
        d["confidence"] = bots[i - 1u].perception_confidence;
        d["visible"] = (actors[i].flags & ashline::kActorFlagVisibleToPlayer) != 0;
        arr.push_back(d);
    }
    return arr;
}

bool AshlineSimulation::debug_force_spawn_projectile(Vector2 pos, Vector2 vel, float damage, float range) {
    return world_.debug_force_spawn_projectile({pos.x, pos.y}, {vel.x, vel.y}, damage, range);
}

void AshlineSimulation::debug_set_ai_enabled(bool enabled) {
    world_.debug_set_ai_enabled(enabled);
}

void AshlineSimulation::debug_refill_player() {
    world_.debug_refill_player();
}

void AshlineSimulation::debug_prepare_player_reload() {
    world_.debug_prepare_player_reload();
}

void AshlineSimulation::debug_set_player_loadout(int32_t primary_weapon_idx, int32_t alt_weapon_idx, int32_t cosmetic_idx) {
    world_.debug_set_player_loadout(primary_weapon_idx, alt_weapon_idx, cosmetic_idx);
}

void AshlineSimulation::debug_set_player_hero(int32_t hero_idx) {
    world_.debug_set_player_hero(hero_idx);
}

void AshlineSimulation::debug_apply_player_tuning(
    float move_speed,
    float fov_deg,
    float vision_range,
    float noise_mult,
    float max_hp,
    float max_armor,
    float fire_rate_mult,
    float reload_speed_mult,
    float spread_mult,
    float projectile_speed,
    bool aim_assist,
    bool auto_fire,
    bool god_mode,
    bool infinite_ammo,
    bool instant_ability) {
    world_.debug_apply_player_tuning(
        move_speed,
        fov_deg,
        vision_range,
        noise_mult,
        max_hp,
        max_armor,
        fire_rate_mult,
        reload_speed_mult,
        spread_mult,
        projectile_speed,
        aim_assist,
        auto_fire,
        god_mode,
        infinite_ammo,
        instant_ability);
}

PackedVector2Array AshlineSimulation::get_debug_actor_fov_polygon(int32_t slot_idx) {
    if (!world_.is_initialized() || slot_idx < 0 || static_cast<uint32_t>(slot_idx) >= world_.actor_count()) {
        debug_fov_polygon_.resize(0);
        return debug_fov_polygon_;
    }
    const ashline::ActorRuntime& a = world_.actors()[static_cast<uint32_t>(slot_idx)];
    const ashline::MatchSetup& scfg = world_.setup_cfg();
    if (!a.active || (a.flags & ashline::kActorFlagAlive) == 0 || a.hero_index >= scfg.hero_count) {
        debug_fov_polygon_.resize(0);
        return debug_fov_polygon_;
    }
    const ashline::HeroDef& hd = scfg.heroes[a.hero_index];
    scratch_fov_cache_.valid = false;
    ashline::VisibilitySystem::update_player_fov_polygon(
        world_.grid(),
        a.position,
        a.facing_radians,
        hd.fov_radians,
        hd.vision_range * a.modifiers.vision_range_mult,
        world_.grid().map_version(),
        scratch_fov_cache_);

    debug_fov_polygon_.resize(static_cast<int64_t>(scratch_fov_cache_.point_count));
    Vector2* dst = debug_fov_polygon_.ptrw();
    for (uint32_t i = 0; i < scratch_fov_cache_.point_count; ++i) {
        dst[i] = Vector2(scratch_fov_cache_.points[i].x, scratch_fov_cache_.points[i].y);
    }
    return debug_fov_polygon_;
}

PackedFloat32Array AshlineSimulation::get_debug_active_sounds() {
    if (!world_.is_initialized()) {
        debug_active_sounds_.resize(0);
        return debug_active_sounds_;
    }
    const ashline::MatchSetup& scfg = world_.setup_cfg();
    const uint32_t life_ticks = ashline::ms_to_ticks(scfg.sim.sound_clue_lifetime_ms, scfg.sim.tick_rate);
    const uint32_t tick = world_.tick_count();
    const auto& evs = world_.sounds().events();

    uint32_t cnt = 0;
    for (uint32_t i = 0; i < ashline::kMaxSounds; ++i) {
        if (evs[i].valid && tick >= evs[i].created_tick && (tick - evs[i].created_tick) <= life_ticks) {
            ++cnt;
        }
    }
    debug_active_sounds_.resize(static_cast<int64_t>(cnt * 5u));
    float* dst = debug_active_sounds_.ptrw();
    uint32_t w = 0;
    const float inv_life = (life_ticks > 0) ? (1.0f / static_cast<float>(life_ticks)) : 1.0f;
    for (uint32_t i = 0; i < ashline::kMaxSounds && w < cnt; ++i) {
        const ashline::SoundEvent& ev = evs[i];
        if (!ev.valid || tick < ev.created_tick || (tick - ev.created_tick) > life_ticks) {
            continue;
        }
        float* row = dst + w * 5u;
        row[0] = ev.position.x;
        row[1] = ev.position.y;
        row[2] = ev.radius;
        row[3] = ashline::clampf(static_cast<float>(tick - ev.created_tick) * inv_life, 0.0f, 1.0f);
        row[4] = static_cast<float>(ev.sound_type);
        ++w;
    }
    return debug_active_sounds_;
}

Dictionary AshlineSimulation::get_debug_player_metrics() const {
    Dictionary d;
    if (!world_.is_initialized() || world_.actor_count() == 0) {
        return d;
    }
    const ashline::ActorRuntime& p = world_.actors()[0];
    const ashline::MatchSetup& scfg = world_.setup_cfg();
    if (p.hero_index >= scfg.hero_count || p.slots[p.active_slot].weapon_index >= scfg.weapon_count) {
        return d;
    }
    const ashline::HeroDef& hd = scfg.heroes[p.hero_index];
    const ashline::WeaponDef& wd = scfg.weapons[p.slots[p.active_slot].weapon_index];
    d["spread_deg"] = p.current_spread_rad * ashline::kRadToDeg;
    d["effective_range"] = wd.effective_range * p.modifiers.weapon_range_mult;
    d["fov_deg"] = hd.fov_radians * ashline::kRadToDeg;
    d["vision_range"] = hd.vision_range * p.modifiers.vision_range_mult;
    d["hearing_mult"] = p.modifiers.hearing_mult;
    d["noise_mult"] = hd.noise_multiplier * p.modifiers.noise_mult;
    d["actor_radius"] = scfg.sim.actor_radius;
    d["pickup_radius"] = scfg.sim.pickup_radius;
    d["interact_radius"] = scfg.sim.interact_radius;
    d["move_speed"] = hd.movement_speed * wd.move_speed_multiplier * p.modifiers.speed_mult;
    return d;
}

}  // namespace godot
