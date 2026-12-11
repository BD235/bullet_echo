#include "ai/pathfinding.hpp"
#include "core/constants.hpp"
#include "core/content.hpp"
#include "core/grid_world.hpp"
#include "core/world.hpp"
#include "systems/damage_system.hpp"
#include "systems/visibility_system.hpp"

#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

using namespace ashline;

static int g_failures = 0;

#define CHECK(cond, msg)                                                       \
    do {                                                                       \
        if (!(cond)) {                                                         \
            std::printf("  [FAIL] %s:%d: %s\n", __FILE__, __LINE__, (msg));    \
            ++g_failures;                                                      \
            return false;                                                      \
        }                                                                      \
    } while (0)

#define CHECK_NEAR(a, b, eps, msg) CHECK(std::fabs((a) - (b)) <= (eps), (msg))

static void warmup(SimulationWorld& w) {
    w.set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, false, 0);
    w.tick();
}

static MatchSetup make_base_setup(uint64_t seed = 42, GameMode mode = GameMode::BattleRoyale, uint16_t bots = 1) {
    MatchSetup cfg{};
    cfg.seed = seed;
    cfg.mode = mode;
    cfg.bot_count = bots;
    cfg.default_ai_profile = 1;
    cfg.zone_enabled = (mode == GameMode::BattleRoyale);
    cfg.zone_start_radius = 1200.0f;
    cfg.aim_assist = false;
    cfg.auto_fire = false;

    // Weapons: 0 = assault, 1 = smg, 2 = shotgun
    cfg.weapon_count = 3;
    std::snprintf(cfg.weapons[0].id, 48, "weapon_rifle_01");
    cfg.weapons[0].family = WeaponFamily::Assault;
    cfg.weapons[0].fire_mode = FireMode::Auto;
    cfg.weapons[0].base_damage = 20.0f;
    cfg.weapons[0].fire_interval_ms = 100;
    cfg.weapons[0].magazine_size = 10;
    cfg.weapons[0].reserve_capacity = 30;
    cfg.weapons[0].reload_ms = 500;
    cfg.weapons[0].projectile_speed = 1800.0f;
    cfg.weapons[0].effective_range = 650.0f;
    cfg.weapons[0].spread_min_rad = 0.0f;
    cfg.weapons[0].spread_max_rad = 0.02f;
    cfg.weapons[0].recoil_rad = 0.0f;
    cfg.weapons[0].sound_intensity = 60.0f;
    cfg.weapons[0].pellets = 1;
    cfg.weapons[0].move_speed_multiplier = 1.0f;
    cfg.weapons[0].reload_interrupt = ReloadInterruptPolicy::Move;
    cfg.weapons[0].pickup_ammo = 10;

    std::snprintf(cfg.weapons[1].id, 48, "weapon_smg_01");
    cfg.weapons[1].family = WeaponFamily::Smg;
    cfg.weapons[1].base_damage = 10.0f;
    cfg.weapons[1].fire_interval_ms = 70;
    cfg.weapons[1].magazine_size = 20;
    cfg.weapons[1].reserve_capacity = 60;
    cfg.weapons[1].reload_ms = 500;
    cfg.weapons[1].projectile_speed = 1600.0f;
    cfg.weapons[1].effective_range = 420.0f;
    cfg.weapons[1].pellets = 1;

    std::snprintf(cfg.weapons[2].id, 48, "weapon_shotgun_01");
    cfg.weapons[2].family = WeaponFamily::Shotgun;
    cfg.weapons[2].fire_mode = FireMode::Semi;
    cfg.weapons[2].base_damage = 9.0f;
    cfg.weapons[2].fire_interval_ms = 500;
    cfg.weapons[2].magazine_size = 6;
    cfg.weapons[2].reserve_capacity = 18;
    cfg.weapons[2].reload_ms = 1000;
    cfg.weapons[2].projectile_speed = 1400.0f;
    cfg.weapons[2].effective_range = 300.0f;
    cfg.weapons[2].pellets = 8;

    // Abilities: 0 = echo, 1 = ghost_hush (on_fire cancel)
    cfg.ability_count = 2;
    std::snprintf(cfg.abilities[0].id, 48, "ability_scout_echo");
    cfg.abilities[0].duration_ms = 2000;
    cfg.abilities[0].cooldown_ms = 5000;
    cfg.abilities[0].effect_type = AbilityEffectType::HearingBoost;
    cfg.abilities[0].effect_magnitude = 1.6f;

    std::snprintf(cfg.abilities[1].id, 48, "ability_ghost_hush");
    cfg.abilities[1].duration_ms = 2000;
    cfg.abilities[1].cooldown_ms = 5000;
    cfg.abilities[1].effect_type = AbilityEffectType::StealthNoise;
    cfg.abilities[1].effect_magnitude = 0.25f;
    cfg.abilities[1].cancel_policy = AbilityCancelPolicy::OnFire;

    // Heroes
    cfg.hero_count = 2;
    std::snprintf(cfg.heroes[0].id, 48, "hero_scout");
    cfg.heroes[0].base_hp = 100.0f;
    cfg.heroes[0].movement_speed = 200.0f;
    cfg.heroes[0].fov_radians = 90.0f * kDegToRad;
    cfg.heroes[0].vision_range = 600.0f;
    cfg.heroes[0].noise_multiplier = 1.0f;
    cfg.heroes[0].armor_value = 0.0f;
    cfg.heroes[0].primary_weapon_index = 0;
    cfg.heroes[0].alternate_weapon_index = 1;
    cfg.heroes[0].ability_index = 0;

    std::snprintf(cfg.heroes[1].id, 48, "hero_ghost");
    cfg.heroes[1].base_hp = 100.0f;
    cfg.heroes[1].movement_speed = 200.0f;
    cfg.heroes[1].fov_radians = 90.0f * kDegToRad;
    cfg.heroes[1].vision_range = 600.0f;
    cfg.heroes[1].noise_multiplier = 0.85f;
    cfg.heroes[1].armor_value = 20.0f;
    cfg.heroes[1].primary_weapon_index = 0;
    cfg.heroes[1].alternate_weapon_index = 1;
    cfg.heroes[1].ability_index = 1;

    // AI profiles: 0 easy, 1 normal, 2 hard
    cfg.ai_profile_count = 3;
    std::snprintf(cfg.ai_profiles[0].id, 32, "easy");
    cfg.ai_profiles[0].decision_interval_ms = 300;
    cfg.ai_profiles[0].aim_error_rad = 9.0f * kDegToRad;
    cfg.ai_profiles[0].hearing_multiplier = 0.8f;
    cfg.ai_profiles[0].memory_duration_ms = 2000;
    cfg.ai_profiles[0].search_duration_ms = 1000;

    std::snprintf(cfg.ai_profiles[1].id, 32, "normal");
    cfg.ai_profiles[1].decision_interval_ms = 100;
    cfg.ai_profiles[1].aim_error_rad = 2.0f * kDegToRad;
    cfg.ai_profiles[1].hearing_multiplier = 1.0f;
    cfg.ai_profiles[1].memory_duration_ms = 3000;
    cfg.ai_profiles[1].search_duration_ms = 1000;
    cfg.ai_profiles[1].reaction_time_ms = 100;

    std::snprintf(cfg.ai_profiles[2].id, 32, "hard");
    cfg.ai_profiles[2].decision_interval_ms = 100;
    cfg.ai_profiles[2].aim_error_rad = 1.5f * kDegToRad;
    cfg.ai_profiles[2].hearing_multiplier = 1.2f;
    cfg.ai_profiles[2].memory_duration_ms = 5000;
    cfg.ai_profiles[2].search_duration_ms = 1500;
    cfg.ai_profiles[2].reaction_time_ms = 50;

    cfg.zone_phase_count = 1;
    cfg.zone_phases[0].phase_index = 0;
    cfg.zone_phases[0].wait_ms = 1000;
    cfg.zone_phases[0].shrink_ms = 1000;
    cfg.zone_phases[0].has_target_center = true;
    cfg.zone_phases[0].target_center = {320.0f, 320.0f};
    cfg.zone_phases[0].target_radius = 128.0f;
    cfg.zone_phases[0].damage_per_second = 10.0f;

    cfg.loot_table_count = 2;
    cfg.loot_table[0] = {LootKind::Health, 0, 35, 50};
    cfg.loot_table[1] = {LootKind::Armor, 0, 25, 50};
    cfg.loot_total_weight = 100;

    cfg.sim.intro_duration_ms = 0;
    return cfg;
}

static const char* kArenaMap[16] = {
    "########################",
    "#S....S..........S....S#",
    "#..l................l..#",
    "#.......####...........#",
    "#.......#..#.....b.....#",
    "#.......#..#...........#",
    "#.......#DD#...........#",
    "#......................#",
    "#..P.......P.......P...#",
    "#......................#",
    "#......................#",
    "#......c....s..........#",
    "#......................#",
    "#S....S..........S....S#",
    "#l....................l#",
    "########################"
};

static bool test_movement_and_collision() {
    auto cfg = make_base_setup(1, GameMode::BattleRoyale, 1);
    auto w = std::make_unique<SimulationWorld>();
    std::string err;
    CHECK(w->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    w->debug_set_ai_enabled(false);
    warmup(*w);

    // MOV-001: Cardinal east for 1 second (60 ticks) at 200 px/s -> +200 px
    w->debug_set_actor_pos(0, {384.0f, 300.0f}, 0.0f);
    const Vec2 p0 = w->actors()[0].position;
    w->set_player_input({1.0f, 0.0f}, {1.0f, 0.0f}, true, 0);
    for (int i = 0; i < 60; ++i) w->tick();
    const Vec2 p1 = w->actors()[0].position;
    CHECK_NEAR(p1.x - p0.x, 200.0f, 1.0f, "MOV-001 cardinal speed");
    CHECK_NEAR(p1.y - p0.y, 0.0f, 0.5f, "MOV-001 no Y drift");

    // MOV-002: Diagonal (1, 1) normalized -> distance ~200 px over 1s
    w->debug_set_actor_pos(0, {384.0f, 300.0f}, 0.0f);
    w->set_player_input({1.0f, 1.0f}, {1.0f, 0.0f}, true, 0);
    for (int i = 0; i < 60; ++i) w->tick();
    const float diag_dist = distance({384.0f, 300.0f}, w->actors()[0].position);
    CHECK_NEAR(diag_dist, 200.0f, 1.5f, "MOV-002 diagonal normalized");

    // MOV-003: Move straight north into top border wall (row 0)
    w->debug_set_actor_pos(0, {160.0f, 64.0f}, 0.0f);
    w->set_player_input({0.0f, -1.0f}, {0.0f, -1.0f}, true, 0);
    for (int i = 0; i < 60; ++i) w->tick();
    CHECK(w->actors()[0].position.y >= 32.0f + cfg.sim.actor_radius - 0.1f, "MOV-003 wall collision");
    return true;
}

static bool test_fov_and_doors() {
    auto cfg = make_base_setup(2, GameMode::BattleRoyale, 1);
    auto w = std::make_unique<SimulationWorld>();
    std::string err;
    CHECK(w->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    w->debug_set_ai_enabled(false);
    warmup(*w);

    // FOV-001: Bot inside cone and range, clear LOS (row 8)
    w->debug_set_actor_pos(0, {160.0f, 272.0f}, 0.0f);
    w->debug_set_actor_pos(1, {360.0f, 272.0f}, kPi);
    CHECK(VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "FOV-001 clear");

    // FOV-BOUNDARY: 45 degrees is exact edge of 90-degree FoV (inclusive)
    w->debug_set_actor_pos(1, {260.0f, 372.0f}, kPi);
    CHECK(VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "FOV-BOUNDARY inclusive");

    // Outside 90-deg cone -> not visible
    w->debug_set_actor_pos(1, {220.0f, 372.0f}, kPi);
    CHECK(!VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "FOV outside cone");

    // FOV-003: Outside vision range (600 px) -> not visible
    w->debug_set_actor_pos(0, {64.0f, 272.0f}, 0.0f);
    w->debug_set_actor_pos(1, {680.0f, 272.0f}, kPi);
    CHECK(!VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "FOV-003 out of range");

    // FOV-002: Wall between player and bot inside room
    w->debug_set_actor_pos(0, {176.0f, 144.0f}, 0.0f);
    w->debug_set_actor_pos(1, {304.0f, 144.0f}, kPi);
    CHECK(!VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "FOV-002 blocked by wall");

    // FOV-004: Closed door at row 6 cols 9-10 (y=208, x=304) blocks; open door reveals
    w->debug_set_actor_pos(0, {304.0f, 240.0f}, -kPi * 0.5f);
    w->debug_set_actor_pos(1, {304.0f, 144.0f}, kPi * 0.5f);
    CHECK(!VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "FOV-004 closed door blocks");

    w->set_player_input({0.0f, 0.0f}, {0.0f, -1.0f}, true, kBtnInteract);
    w->tick();
    CHECK(VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "FOV-004 open door reveals");

    // Bush concealment: 'b' at row 4 col 17 -> (560, 144)
    w->debug_set_actor_pos(0, {400.0f, 144.0f}, 0.0f);
    w->debug_set_actor_pos(1, {560.0f, 144.0f}, kPi);
    CHECK(!VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "Bush conceals beyond 96 px");
    w->debug_set_actor_pos(0, {480.0f, 144.0f}, 0.0f);
    CHECK(VisibilitySystem::is_target_visible(w->grid(), w->setup_cfg(), w->tick_count(), w->actors()[0], w->actors()[1]), "Bush reveals within 96 px");

    return true;
}

static bool test_combat_and_pool() {
    auto cfg = make_base_setup(3, GameMode::BattleRoyale, 2);
    auto w = std::make_unique<SimulationWorld>();
    std::string err;
    CHECK(w->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    w->debug_set_ai_enabled(false);
    warmup(*w);

    w->debug_set_actor_pos(0, {160.0f, 272.0f}, 0.0f);
    w->debug_set_actor_pos(1, {360.0f, 272.0f}, kPi);
    w->debug_set_actor_pos(2, {700.0f, 440.0f}, 0.0f);
    const float bot_pool_before = w->actors()[1].hp + w->actors()[1].armor;

    // COM-001: Fire 1 shot -> mag 10 -> 9, projectile spawned
    w->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnFire);
    w->tick();
    CHECK(w->actors()[0].slots[0].mag_ammo == 9, "COM-001 mag decremented");
    CHECK(w->projectiles().active_count() >= 1, "COM-001 projectile active");

    // COM-005: Advance until projectile hits bot
    w->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, 0);
    for (int i = 0; i < 15; ++i) w->tick();
    const float bot_pool_after = w->actors()[1].hp + w->actors()[1].armor;
    CHECK_NEAR(bot_pool_before - bot_pool_after, 20.0f, 0.01f, "COM-005 damage applied exactly once");

    // Armor absorption test (D-018: 50% absorbed by armor)
    ActorRuntime armored{};
    armored.active = true;
    armored.flags = kActorFlagAlive;
    armored.hp = 100.0f;
    armored.max_hp = 100.0f;
    armored.armor = 20.0f;
    EventQueue eq;
    DamageSystem::apply_damage(armored, nullptr, 30.0f, 1.0f, 1.0f, 1, cfg.sim, eq);
    CHECK_NEAR(armored.armor, 5.0f, 0.01f, "Armor absorbed 15");
    CHECK_NEAR(armored.hp, 85.0f, 0.01f, "HP took 15");

    // COM-003: Reload refills from reserve without creating ammo
    for (int shot = 0; shot < 9; ++shot) {
        w->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnFire);
        w->tick();
        w->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, 0);
        for (int t = 0; t < 6; ++t) w->tick();
    }
    CHECK(w->actors()[0].slots[0].mag_ammo == 0, "Empty mag after 10 shots");
    w->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnReload);
    w->tick();
    w->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, 0);
    for (int t = 0; t < 40; ++t) w->tick();
    CHECK(w->actors()[0].slots[0].mag_ammo == 10 && w->actors()[0].slots[0].reserve_ammo == 20, "COM-003 reload conserved total ammo");

    // COM-002: Fire with empty mag & 0 reserve emits Empty
    auto we = std::make_unique<SimulationWorld>();
    CHECK(we->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    we->debug_set_ai_enabled(false);
    warmup(*we);
    we->debug_set_actor_pos(0, {160.0f, 272.0f}, 0.0f);
    we->debug_set_actor_pos(1, {600.0f, 272.0f}, kPi);
    we->debug_set_actor_pos(2, {700.0f, 440.0f}, 0.0f);
    // Spend all 40 rounds (10 mag + 30 reserve)
    for (int r = 0; r < 4; ++r) {
        for (int s = 0; s < 10; ++s) {
            we->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnFire);
            we->tick();
            we->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, 0);
            for (int t = 0; t < 6; ++t) we->tick();
        }
        if (r < 3) {
            we->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnReload);
            we->tick();
            we->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, 0);
            for (int t = 0; t < 35; ++t) we->tick();
        }
    }
    we->events().reset_read();
    we->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnFire);
    we->tick();
    bool saw_empty = false;
    for (uint32_t i = 0; i < we->events().count(); ++i) {
        if (we->events().data()[i].type == SimEventType::Empty) saw_empty = true;
    }
    CHECK(saw_empty, "COM-002 empty-ammo event emitted");

    // COM-004: Fresh world so bot is alive; wall blocks projectile
    auto w4 = std::make_unique<SimulationWorld>();
    CHECK(w4->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    w4->debug_set_ai_enabled(false);
    warmup(*w4);
    w4->debug_set_actor_pos(0, {176.0f, 144.0f}, 0.0f);
    w4->debug_set_actor_pos(1, {304.0f, 144.0f}, kPi);
    w4->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnFire);
    w4->tick();
    w4->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, 0);
    for (int t = 0; t < 20; ++t) w4->tick();
    CHECK_NEAR(w4->actors()[1].hp, 100.0f, 0.01f, "COM-004 wall blocked bullet");

    // POOL-OVERFLOW: Force spawn 260 projectiles -> 256 active, 4 overflow
    auto wp = std::make_unique<SimulationWorld>();
    CHECK(wp->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    wp->debug_set_ai_enabled(false);
    warmup(*wp);
    int spawned = 0;
    for (int i = 0; i < 260; ++i) {
        if (wp->debug_force_spawn_projectile({100.0f, 272.0f}, {100.0f, 0.0f}, 5.0f, 500.0f)) {
            ++spawned;
        }
    }
    CHECK(spawned == 256, "Pool capped at 256");
    CHECK(wp->projectiles().overflow_count() == 4, "Pool overflow counted safely");

    return true;
}

static bool test_sound_and_ai() {
    auto cfg = make_base_setup(7, GameMode::BattleRoyale, 1);
    cfg.default_ai_profile = 2;  // hard
    cfg.ai_profiles[2].loot_priority = 0.0f;
    auto w = std::make_unique<SimulationWorld>();
    std::string err;
    CHECK(w->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    warmup(*w);

    // AI-004: Hard bot far away behind walls with no perception does NOT know player pos
    w->debug_set_actor_pos(0, {128.0f, 144.0f}, 0.0f);
    w->debug_set_actor_pos(1, {640.0f, 400.0f}, 0.0f);
    for (int i = 0; i < 20; ++i) w->tick();
    CHECK(!w->bot_ai()[0].has_target_sight && !w->bot_ai()[0].has_memory, "AI-004 hard bot has no omniscience");

    // SND-001 / AI-001: Player fires within sound radius
    w->debug_set_actor_pos(0, {160.0f, 272.0f}, -kPi * 0.5f);
    w->debug_set_actor_pos(1, {520.0f, 272.0f}, 0.0f);
    w->set_player_input({0.0f, 0.0f}, {0.0f, -1.0f}, true, kBtnFire);
    w->tick();
    w->set_player_input({0.0f, 0.0f}, {0.0f, -1.0f}, true, 0);
    for (int i = 0; i < 12; ++i) w->tick();
    CHECK(w->bot_ai()[0].state == AIState::InvestigateSound || w->bot_ai()[0].state == AIState::Engage, "AI-001 bot investigates sound");

    // SND-002 & SND-003: Radius & wall attenuation math check
    SoundSystem snd;
    snd.reset();
    snd.emit(1, 0, {176.0f, 144.0f}, 40.0f, SoundType::Fire, 0, cfg.sim);  // base radius = 480 px
    float eff_rad = 0.0f, dist = 0.0f;
    CHECK(!snd.can_hear(snd.events()[0], {700.0f, 144.0f}, 1.0f, w->grid(), cfg.sim, eff_rad, dist), "SND-002 beyond radius silent");
    CHECK(snd.can_hear(snd.events()[0], {304.0f, 144.0f}, 1.0f, w->grid(), cfg.sim, eff_rad, dist), "SND-003 attenuated close heard");
    CHECK(!snd.can_hear(snd.events()[0], {460.0f, 144.0f}, 1.0f, w->grid(), cfg.sim, eff_rad, dist), "SND-003 wall attenuation blocks far");

    // AI-002 / AI-003: Bot sees player, then player steps behind wall -> Chase to LKP, then SearchLastKnown -> Explore
    auto w2 = std::make_unique<SimulationWorld>();
    CHECK(w2->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    warmup(*w2);
    w2->debug_set_actor_pos(0, {220.0f, 144.0f}, kPi);
    w2->debug_set_actor_pos(1, {120.0f, 144.0f}, 0.0f);
    for (int i = 0; i < 10; ++i) w2->tick();
    CHECK(w2->bot_ai()[0].state == AIState::Engage, "Bot enters Engage on sight");

    // Place player inside sealed room behind closed door DD (304, 144) so bot cannot re-spot during explore
    w2->debug_set_actor_pos(0, {304.0f, 144.0f}, 0.0f);
    for (int i = 0; i < 15; ++i) w2->tick();
    CHECK(w2->bot_ai()[0].state == AIState::Chase || w2->bot_ai()[0].state == AIState::SearchLastKnown, "AI-002 lost sight -> Chase/Search LKP");
    CHECK(distance(w2->bot_ai()[0].last_known_position, {220.0f, 144.0f}) < 36.0f, "AI-002 LKP not updated to hidden pos");

    for (int i = 0; i < 200; ++i) w2->tick();
    if (w2->bot_ai()[0].state != AIState::Explore && w2->bot_ai()[0].state != AIState::Patrol) {
        std::printf("  [DEBUG] AI-003 state=%d\n", static_cast<int>(w2->bot_ai()[0].state));
    }
    CHECK(w2->bot_ai()[0].state == AIState::Explore || w2->bot_ai()[0].state == AIState::Patrol, "AI-003 returns to Explore after search timeout");

    return true;
}

static bool test_zone_astar_ability_determinism() {
    // ZON-001 & ZON-002
    auto cfg = make_base_setup(11, GameMode::BattleRoyale, 1);
    cfg.zone_start_radius = 128.0f;
    cfg.zone_phases[0].damage_per_second = 20.0f;
    auto wz = std::make_unique<SimulationWorld>();
    std::string err;
    CHECK(wz->setup(cfg, kArenaMap, 16, 24, err), err.c_str());
    wz->debug_set_ai_enabled(false);
    warmup(*wz);
    wz->debug_set_actor_pos(0, {64.0f, 256.0f}, 0.0f);
    wz->debug_set_actor_pos(1, {384.0f, 256.0f}, 0.0f);
    for (int i = 0; i < 60; ++i) wz->tick();
    CHECK_NEAR(wz->actors()[0].hp, 80.0f, 1.0f, "ZON-001 outside zone took ~20 dmg in 1s");
    CHECK_NEAR(wz->actors()[1].hp, 100.0f, 0.01f, "ZON-002 inside zone took 0 dmg");

    // A* pathfinding
    auto pf = std::make_unique<PathfindingSystem>();
    pf->reset();
    std::array<Vec2, kMaxPathNodes> path{};
    uint16_t pcount = 0;
    CHECK(pf->find_path_sync(wz->grid(), {176.0f, 144.0f}, {420.0f, 144.0f}, path, pcount), "ASTAR finds path around wall");
    CHECK(pcount >= 1, "ASTAR non-empty path");

    // Ability cooldown & Ghost OnFire cancel
    auto cfg_ab = make_base_setup(12, GameMode::BattleRoyale, 1);
    cfg_ab.player_hero_index = 1;  // Ghost
    auto wa = std::make_unique<SimulationWorld>();
    CHECK(wa->setup(cfg_ab, kArenaMap, 16, 24, err), err.c_str());
    wa->debug_set_ai_enabled(false);
    warmup(*wa);
    wa->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnAbility);
    wa->tick();
    CHECK(wa->actors()[0].ability_active, "Ability activated");
    CHECK(wa->actors()[0].ability_ready_tick > wa->tick_count(), "Ability cooldown started on activation");
    wa->set_player_input({0.0f, 0.0f}, {1.0f, 0.0f}, true, kBtnFire);
    wa->tick();
    CHECK(!wa->actors()[0].ability_active, "Ghost stealth canceled on fire");

    // Determinism: 2 identical worlds, 3600 ticks -> identical state hash
    auto cfg_det = make_base_setup(999, GameMode::BattleRoyale, 6);
    auto w_a = std::make_unique<SimulationWorld>();
    auto w_b = std::make_unique<SimulationWorld>();
    CHECK(w_a->setup(cfg_det, kArenaMap, 16, 24, err), err.c_str());
    CHECK(w_b->setup(cfg_det, kArenaMap, 16, 24, err), err.c_str());
    for (int t = 0; t < 3600; ++t) {
        const float ang = static_cast<float>(t) * 0.03f;
        const Vec2 mv = {std::cos(ang), std::sin(ang)};
        const uint32_t btns = (t % 20 == 0) ? kBtnFire : ((t % 120 == 0) ? kBtnReload : 0u);
        w_a->set_player_input(mv, mv, true, btns);
        w_b->set_player_input(mv, mv, true, btns);
        w_a->tick();
        w_b->tick();
    }
    CHECK(w_a->get_state_hash() == w_b->get_state_hash(), "DETERMINISM-001 3600 ticks hash match");

    return true;
}

static bool test_stress_16_actors() {
    static const char* kStressMap40[22] = {
        "########################################",
        "#S...S...S...S...S....S...S...S...S...S#",
        "#..l...l...l...l........l...l...l...l..#",
        "#......####............####............#",
        "#..S...#..#....b.......#..#....b....S..#",
        "#......#DD#............#DD#............#",
        "#......................................#",
        "#..P.......P......P.......P.......P....#",
        "#......................................#",
        "#......c.......s..........c.......s....#",
        "#......................................#",
        "#..S....................S..............#",
        "#......................................#",
        "#......####............####............#",
        "#......#..#............#..#............#",
        "#......#DD#............#DD#............#",
        "#......................................#",
        "#..P.......P......P.......P.......P....#",
        "#......................................#",
        "#..l.......l......l.......l.......l....#",
        "#S...S...S............................S#",
        "########################################"
    };

    auto cfg = make_base_setup(2026, GameMode::BattleRoyale, 15);
    auto ws = std::make_unique<SimulationWorld>();
    std::string err;
    CHECK(ws->setup(cfg, kStressMap40, 22, 40, err), err.c_str());
    warmup(*ws);

    const auto t0 = std::chrono::steady_clock::now();
    for (int t = 0; t < 600; ++t) {
        if (ws->projectiles().active_count() < 200) {
            for (int p = 0; p < 16; ++p) {
                ws->debug_force_spawn_projectile({200.0f + p * 30.0f, 320.0f}, {800.0f, 200.0f}, 1.0f, 600.0f);
            }
        }
        ws->set_player_input({0.5f, 0.2f}, {1.0f, 0.0f}, true, 0);
        ws->tick();
    }
    const auto t1 = std::chrono::steady_clock::now();
    const double total_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();
    std::printf("  [INFO] Desktop-only 16-actor stress (600 ticks): total=%.2f ms, avg=%.4f ms/tick, max=%.4f ms\n",
                total_ms, total_ms / 600.0, ws->perf().max_tick_ms);
    return true;
}

int main() {
    std::setvbuf(stdout, nullptr, _IONBF, 0);
    struct TestCase {
        const char* name;
        bool (*fn)();
    };
    const TestCase tests[] = {
        {"MOV-001..003 Movement & Collision", test_movement_and_collision},
        {"FOV-001..004 FoV, Doors & Bush", test_fov_and_doors},
        {"COM-001..005 & Pool Overflow", test_combat_and_pool},
        {"SND-001..003 & AI-001..004", test_sound_and_ai},
        {"ZON, A*, Ability & Determinism", test_zone_astar_ability_determinism},
        {"16-Actor Stress (Desktop)", test_stress_16_actors}
    };

    int passed = 0;
    const int total = static_cast<int>(sizeof(tests) / sizeof(tests[0]));
    for (const auto& tc : tests) {
        std::printf("[RUN] %s\n", tc.name);
        if (tc.fn()) {
            std::printf("[PASS] %s\n", tc.name);
            ++passed;
        } else {
            std::printf("[FAIL] %s\n", tc.name);
        }
    }
    std::printf("=== Native Tests: %d / %d passed ===\n", passed, total);
    return (passed == total && g_failures == 0) ? 0 : 1;
}
