#include "core/world.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>

namespace ashline {

static inline void fnv1a_mix_bytes(uint64_t& h, const void* data, size_t len) {
    const uint8_t* bytes = static_cast<const uint8_t*>(data);
    for (size_t i = 0; i < len; ++i) {
        h ^= static_cast<uint64_t>(bytes[i]);
        h *= 1099511628211ULL;
    }
}

template <typename T>
static inline void fnv1a_mix(uint64_t& h, const T& v) {
    fnv1a_mix_bytes(h, &v, sizeof(T));
}

bool SimulationWorld::setup(
    const MatchSetup& cfg,
    const char* const* map_rows,
    uint16_t row_count,
    uint16_t col_count,
    std::string& out_error) {
    initialized_ = false;
    out_error.clear();

    if (cfg.weapon_count == 0 || cfg.weapon_count > kMaxWeapons) {
        out_error = "Invalid weapon_count";
        return false;
    }
    if (cfg.hero_count == 0 || cfg.hero_count > kMaxHeroes) {
        out_error = "Invalid hero_count";
        return false;
    }
    if (cfg.ability_count == 0 || cfg.ability_count > kMaxAbilities) {
        out_error = "Invalid ability_count";
        return false;
    }
    if (cfg.ai_profile_count == 0 || cfg.ai_profile_count > kMaxAiProfiles) {
        out_error = "Invalid ai_profile_count";
        return false;
    }
    if (cfg.player_hero_index >= cfg.hero_count) {
        out_error = "player_hero_index out of range";
        return false;
    }
    if (cfg.player_primary_weapon >= cfg.weapon_count || cfg.player_alt_weapon >= cfg.weapon_count) {
        out_error = "player weapon index out of range";
        return false;
    }
    if (cfg.bot_count > kMaxBots) {
        out_error = "bot_count exceeds kMaxBots (16)";
        return false;
    }
    for (uint16_t i = 0; i < cfg.weapon_count; ++i) {
        if (cfg.weapons[i].pellets == 0 || cfg.weapons[i].pellets > kMaxPellets) {
            out_error = "Weapon pellets must be in 1..12";
            return false;
        }
        if (cfg.weapons[i].projectile_speed <= 0.0f || cfg.weapons[i].effective_range <= 0.0f) {
            out_error = "Weapon speed/range must be positive";
            return false;
        }
    }
    if (row_count == 0 || col_count == 0 || row_count > kMaxGridH || col_count > kMaxGridW) {
        out_error = "Map dimensions must be in 1..128";
        return false;
    }

    setup_ = cfg;
    setup_.map_width = col_count;
    setup_.map_height = row_count;
    if (setup_.sim.tick_rate == 0) {
        setup_.sim.tick_rate = kTickRate;
    }
    base_heroes_ = setup_.heroes;
    base_weapons_ = setup_.weapons;
    debug_ai_enabled_ = true;
    debug_god_mode_ = false;
    debug_infinite_ammo_ = false;
    debug_instant_ability_ = false;

    if (!grid_.build_from_ascii(map_rows, row_count, col_count, setup_.sim.cell_size)) {
        out_error = "Failed to build GridWorld from map rows";
        return false;
    }

    const uint16_t required_spawns = (setup_.mode == GameMode::BattleRoyale)
                                         ? static_cast<uint16_t>(1 + setup_.bot_count)
                                         : 1u;
    if (grid_.spawn_count() < required_spawns) {
        out_error = "Not enough spawn points on map";
        return false;
    }

    // Seed independent deterministic RNG streams
    const uint64_t seed = (setup_.seed == 0) ? 1ULL : setup_.seed;
    ai_rng_.seed(seed, 1ULL);
    combat_rng_.seed(seed, 2ULL);
    loot_rng_.seed(seed, 3ULL);
    zone_rng_.seed(seed, 4ULL);

    // Build faction hostility matrix
    std::memset(faction_hostile_, 0, sizeof(faction_hostile_));
    if (setup_.mode == GameMode::BattleRoyale) {
        for (uint32_t i = 0; i < kMaxFactions; ++i) {
            for (uint32_t j = 0; j < kMaxFactions; ++j) {
                faction_hostile_[i][j] = (i != j) ? 1u : 0u;
            }
        }
    } else {
        faction_hostile_[0][1] = 1u;
        faction_hostile_[1][0] = 1u;
    }

    // Reset systems & state
    for (auto& a : actors_) {
        a = ActorRuntime{};
    }
    actor_count_ = 0;
    tick_ = 0;
    accumulator_ = 0.0f;
    survival_time_ms_ = 0;
    pending_move_ = {};
    pending_aim_ = {1.0f, 0.0f};
    pending_aim_active_ = false;
    current_buttons_ = 0;
    prev_buttons_ = 0;
    latched_edges_ = 0;

    projectiles_.reset();
    sounds_.reset();
    events_.clear();
    fov_cache_ = FovCache{};
    perf_ = PerfCounters{};
    pathfinder_.reset();
    ai_.reset(bot_ai_);

    zone_.reset(setup_, grid_, zone_rng_);
    loot_.reset(setup_, grid_, loot_rng_);
    match_rules_.reset(setup_, grid_);

    // Deterministic shuffled spawn indices
    std::array<uint16_t, kMaxSpawnPoints> spawn_order{};
    const uint16_t sc = grid_.spawn_count();
    for (uint16_t i = 0; i < sc; ++i) {
        spawn_order[i] = i;
    }
    for (uint16_t i = sc - 1; i > 0; --i) {
        const uint16_t j = static_cast<uint16_t>(loot_rng_.next_bounded(i + 1u));
        std::swap(spawn_order[i], spawn_order[j]);
    }

    // Spawn player at slot 0
    Vec2 p_pos = grid_.spawn_point(spawn_order[0]);
    grid_.resolve_circle(p_pos, setup_.sim.actor_radius);
    init_actor(
        0,
        ActorKind::Player,
        setup_.player_hero_index,
        setup_.player_hero_level,
        setup_.player_primary_weapon,
        setup_.player_primary_level,
        setup_.player_alt_weapon,
        setup_.player_alt_level,
        setup_.player_cosmetic_index,
        0,
        0,
        p_pos,
        0.0f);
    actor_count_ = 1;

    // Spawn initial bots (BR and Mission; Survival spawns waves dynamically)
    uint16_t initial_bots = 0;
    uint16_t prof_idx = setup_.default_ai_profile;
    if (setup_.mode == GameMode::BattleRoyale) {
        initial_bots = setup_.bot_count;
    } else if (setup_.mode == GameMode::Mission) {
        initial_bots = std::min<uint16_t>(setup_.mission_bot_count, kMaxBots);
        prof_idx = setup_.mission_ai_profile;
    }

    for (uint16_t b = 0; b < initial_bots; ++b) {
        const uint32_t slot = 1u + b;
        Vec2 b_pos{};
        if (setup_.mode == GameMode::Mission && grid_.patrol_node_count() > 0) {
            b_pos = grid_.patrol_node(b % grid_.patrol_node_count());
        } else {
            b_pos = grid_.spawn_point(spawn_order[(1u + b) % sc]);
        }
        grid_.resolve_circle(b_pos, setup_.sim.actor_radius);

        const uint16_t h_idx = static_cast<uint16_t>(ai_rng_.next_bounded(setup_.hero_count));
        const HeroDef& bh = setup_.heroes[h_idx];
        const uint16_t faction = (setup_.mode == GameMode::BattleRoyale) ? static_cast<uint16_t>(slot) : 1u;
        const float facing = ai_rng_.range_float(-kPi, kPi);

        init_actor(
            slot,
            ActorKind::Bot,
            h_idx,
            1,
            bh.primary_weapon_index,
            1,
            bh.alternate_weapon_index,
            1,
            0,
            faction,
            prof_idx,
            b_pos,
            facing);
        if (setup_.mode == GameMode::Mission) {
            bot_ai_[b].patrol_index = b;
        }
        ++actor_count_;
    }

    // Initial player visibility & FoV polygon so frame 0 renders cleanly
    VisibilitySystem::update_player_visibility_flags(grid_, setup_, tick_, actors_[0], actors_, actor_count_, events_);
    const HeroDef& ph = setup_.heroes[actors_[0].hero_index];
    VisibilitySystem::update_player_fov_polygon(
        grid_,
        actors_[0].position,
        actors_[0].facing_radians,
        ph.fov_radians,
        ph.vision_range * actors_[0].modifiers.vision_range_mult,
        grid_.map_version(),
        fov_cache_);

    initialized_ = true;
    return true;
}

void SimulationWorld::init_actor(
    uint32_t slot_idx,
    ActorKind kind,
    uint16_t hero_idx,
    uint16_t hero_level,
    uint16_t w0_idx,
    uint16_t w0_level,
    uint16_t w1_idx,
    uint16_t w1_level,
    uint16_t cosmetic_idx,
    uint16_t faction_id,
    uint16_t ai_profile,
    Vec2 pos,
    float facing) {
    ActorRuntime& a = actors_[slot_idx];
    const uint16_t gen = (a.generation == 0) ? 1 : a.generation;
    a = ActorRuntime{};
    a.generation = gen;
    a.entity_id = make_entity_id(slot_idx, gen);
    a.kind = kind;
    a.hero_index = (hero_idx < setup_.hero_count) ? hero_idx : 0;
    a.hero_level = (hero_level > 0) ? hero_level : 1;
    a.weapon_levels[0] = (w0_level > 0) ? w0_level : 1;
    a.weapon_levels[1] = (w1_level > 0) ? w1_level : 1;
    a.cosmetic_index = cosmetic_idx;
    a.faction_id = faction_id;
    a.ai_profile_index = (ai_profile < setup_.ai_profile_count) ? ai_profile : 0;

    const HeroDef& hero = setup_.heroes[a.hero_index];
    a.max_hp = hero.base_hp + setup_.sim.hero_hp_per_level * static_cast<float>(a.hero_level - 1u);
    a.hp = a.max_hp;
    a.max_armor = setup_.sim.armor_max;
    a.armor = std::min(a.max_armor, hero.armor_value);

    a.position = pos;
    a.prev_position = pos;
    a.facing_radians = facing;
    a.move_angle = facing;

    const uint16_t idx0 = (w0_idx < setup_.weapon_count) ? w0_idx : 0;
    const uint16_t idx1 = (w1_idx < setup_.weapon_count) ? w1_idx : idx0;
    a.slots[0] = {idx0, setup_.weapons[idx0].magazine_size, setup_.weapons[idx0].reserve_capacity, true};
    a.slots[1] = {idx1, setup_.weapons[idx1].magazine_size, setup_.weapons[idx1].reserve_capacity, true};
    a.active_slot = 0;
    a.current_spread_rad = setup_.weapons[idx0].spread_min_rad;

    a.flags = kActorFlagAlive | (kind == ActorKind::Player ? (kActorFlagIsPlayer | kActorFlagVisibleToPlayer) : 0u);
    a.active = true;
}

void SimulationWorld::spawn_survival_wave(uint16_t count, uint16_t ai_profile_idx) {
    const uint16_t clamped_count = std::min<uint16_t>(count, kMaxBots);
    const ActorRuntime& player = actors_[0];
    actor_count_ = 1;
    ai_.reset(bot_ai_);

    const uint16_t sc = grid_.spawn_count();
    for (uint16_t b = 0; b < clamped_count; ++b) {
        Vec2 chosen = grid_.spawn_point(b % sc);
        float best_score = -1.0f;

        // Pick a spawn point outside player LOS and >= 450 px away if possible
        for (uint16_t attempt = 0; attempt < sc; ++attempt) {
            const uint16_t idx = static_cast<uint16_t>((b * 3u + attempt + loot_rng_.next_bounded(sc)) % sc);
            const Vec2 cand = grid_.spawn_point(idx);
            const float d = distance(player.position, cand);
            if (d < 450.0f) continue;
            const bool blocked = grid_.raycast(player.position, cand, kCellBlockVision).hit;
            const float score = (blocked ? 10000.0f : 0.0f) + d;
            if (score > best_score) {
                best_score = score;
                chosen = cand;
                if (blocked) break;
            }
        }
        grid_.resolve_circle(chosen, setup_.sim.actor_radius);

        const uint16_t h_idx = static_cast<uint16_t>(ai_rng_.next_bounded(setup_.hero_count));
        const HeroDef& bh = setup_.heroes[h_idx];
        const uint32_t slot = 1u + b;
        actors_[slot].generation++;
        init_actor(
            slot,
            ActorKind::Bot,
            h_idx,
            1,
            bh.primary_weapon_index,
            1,
            bh.alternate_weapon_index,
            1,
            0,
            1,
            ai_profile_idx,
            chosen,
            ai_rng_.range_float(-kPi, kPi));

        // Coarse alert around player (+-300 px), NOT exact coordinates
        const float jitter_r = ai_rng_.range_float(80.0f, 300.0f);
        const float jitter_a = ai_rng_.range_float(-kPi, kPi);
        bot_ai_[b].investigate_position = player.position + from_angle(jitter_a) * jitter_r;
        bot_ai_[b].investigate_position.x = clampf(bot_ai_[b].investigate_position.x, 48.0f, grid_.world_width() - 48.0f);
        bot_ai_[b].investigate_position.y = clampf(bot_ai_[b].investigate_position.y, 48.0f, grid_.world_height() - 48.0f);
        bot_ai_[b].state = AIState::InvestigateSound;
        bot_ai_[b].move_goal = bot_ai_[b].investigate_position;
        bot_ai_[b].has_move_goal = true;
        ++actor_count_;
    }
}

void SimulationWorld::set_player_input(Vec2 move, Vec2 aim, bool aim_active, uint32_t buttons_bitmask) {
    pending_move_ = move;
    pending_aim_ = aim;
    pending_aim_active_ = aim_active;
    const uint32_t newly_pressed = buttons_bitmask & (~prev_buttons_);
    latched_edges_ |= newly_pressed;
    prev_buttons_ = buttons_bitmask;
    current_buttons_ = buttons_bitmask;
}

uint32_t SimulationWorld::step(float delta) {
    if (!initialized_) {
        return 0;
    }
    const float clamped = clampf(delta, 0.0f, kMaxFrameDelta);
    accumulator_ += clamped;

    const float dt = 1.0f / static_cast<float>(setup_.sim.tick_rate);
    uint32_t steps = 0;
    while (accumulator_ >= dt && steps < kMaxStepsPerCall) {
        tick();
        accumulator_ -= dt;
        ++steps;
    }
    if (accumulator_ >= dt) {
        ++perf_.dropped_time_events;
        accumulator_ = 0.0f;
    }
    return steps;
}

float SimulationWorld::get_interpolation_alpha() const {
    const float dt = 1.0f / static_cast<float>(std::max(1u, setup_.sim.tick_rate));
    return clampf(accumulator_ / dt, 0.0f, 1.0f);
}

uint32_t SimulationWorld::match_time_ms() const {
    return static_cast<uint32_t>((static_cast<uint64_t>(tick_) * 1000ULL) / std::max(1u, setup_.sim.tick_rate));
}

void SimulationWorld::tick() {
    if (!initialized_) {
        return;
    }
    using Clock = std::chrono::steady_clock;
    const auto t_start = Clock::now();
    const float dt = 1.0f / static_cast<float>(setup_.sim.tick_rate);
    const MatchPhase cur_phase = match_rules_.phase();
    const bool combat_live = (cur_phase == MatchPhase::Active);

    // 1. Apply player input
    ActorRuntime& player = actors_[0];
    if (combat_live) {
        player.input.move = pending_move_;
        player.input.aim = pending_aim_;
        player.input.aim_active = pending_aim_active_;
        player.input.fire_held = (current_buttons_ & kBtnFire) != 0;
        player.input.fire_pressed = (latched_edges_ & kBtnFire) != 0;
        player.input.reload_pressed = (latched_edges_ & kBtnReload) != 0;
        player.input.ability_pressed = (latched_edges_ & kBtnAbility) != 0;
        player.input.interact_pressed = (latched_edges_ & kBtnInteract) != 0;
        player.input.interact_held = (current_buttons_ & kBtnInteract) != 0;
        player.input.swap_pressed = (latched_edges_ & kBtnSwap) != 0;
    } else {
        player.input = ActorInput{};
    }
    latched_edges_ = 0;

    // 2. AI perception & decisions
    const auto t_ai0 = Clock::now();
    uint32_t path_done = 0;
    if (combat_live && debug_ai_enabled_) {
        ai_.step(setup_, grid_, faction_hostile_, actors_, actor_count_, bot_ai_, sounds_, loot_, zone_, pathfinder_, ai_rng_, tick_);
        const auto t_path0 = Clock::now();
        path_done = pathfinder_.process_budget(grid_, bot_ai_, kPathBudgetPerTick);
        const auto t_path1 = Clock::now();
        perf_.last_path_ms = std::chrono::duration<double, std::milli>(t_path1 - t_path0).count();
    } else {
        if (!debug_ai_enabled_) {
            for (uint32_t i = 1; i < actor_count_; ++i) {
                actors_[i].input = ActorInput{};
            }
        }
        perf_.last_path_ms = 0.0;
    }
    const auto t_ai1 = Clock::now();
    perf_.last_ai_ms = std::chrono::duration<double, std::milli>(t_ai1 - t_ai0).count();
    perf_.path_searches_last_tick = path_done;

    if (combat_live) {
        // 3. Abilities & modifiers
        for (uint32_t i = 0; i < actor_count_; ++i) {
            AbilitySystem::update_actor(actors_[i], setup_, sounds_, events_, tick_);
        }

        // 4. Movement & grid/actor collision
        for (uint32_t i = 0; i < actor_count_; ++i) {
            MovementSystem::update_actor(actors_[i], setup_, grid_, sounds_, events_, tick_, dt);
        }
        MovementSystem::resolve_actor_separations(actors_, actor_count_, grid_, setup_.sim.actor_radius);

        // Refresh player visibility right before weapon aim-assist / auto-fire
        VisibilitySystem::update_player_visibility_flags(grid_, setup_, tick_, player, actors_, actor_count_, events_);

        // 5. Weapons (timers, reload, fire)
        for (uint32_t i = 0; i < actor_count_; ++i) {
            WeaponSystem::update_actor(actors_[i], setup_, grid_, faction_hostile_, actors_, actor_count_, projectiles_, sounds_, events_, combat_rng_, tick_, dt);
        }

        // 6. Projectiles, hits, damage
        projectiles_.step(grid_, setup_, faction_hostile_, actors_, actor_count_, events_, dt);

        // 7. Loot auto-pickup & door/container/weapon interactions
        loot_.step_auto_pickups(setup_, actors_, actor_count_, events_);
        for (uint32_t i = 0; i < actor_count_; ++i) {
            ActorRuntime& a = actors_[i];
            if (!a.active || (a.flags & kActorFlagAlive) == 0 || !a.input.interact_pressed) {
                continue;
            }
            // In Mission mode, avoid toggling door if holding relay / retrieving cache took priority
            const ObjectiveState* obj = match_rules_.active_objective();
            const bool obj_near = (setup_.mode == GameMode::Mission && obj && !obj->completed &&
                                   (obj->kind == ObjectiveKind::RelayHold || obj->kind == ObjectiveKind::RetrieveCache) &&
                                   distance_sq(a.position, obj->position) <= setup_.sim.interact_radius * setup_.sim.interact_radius);
            if (!obj_near || a.kind == ActorKind::Bot) {
                loot_.try_interact_door_or_container_or_weapon(a, setup_, grid_, actors_, actor_count_, sounds_, events_, loot_rng_, tick_);
            }
        }

        // 8. Zone damage & shrink
        zone_.step(setup_, grid_, actors_, actor_count_, events_, zone_rng_, tick_, dt);

        // Sandbox god-mode / infinite-ammo / instant-ability hooks
        if ((player.flags & kActorFlagAlive) != 0) {
            if (debug_god_mode_) {
                player.hp = player.max_hp;
                player.armor = player.max_armor;
            }
            if (debug_infinite_ammo_) {
                for (int s = 0; s < 2; ++s) {
                    WeaponSlotRuntime& slot = player.slots[s];
                    if (slot.valid && slot.weapon_index < setup_.weapon_count) {
                        const WeaponDef& wd = setup_.weapons[slot.weapon_index];
                        slot.reserve_ammo = wd.reserve_capacity;
                        if (!player.is_reloading && slot.mag_ammo == 0) {
                            slot.mag_ammo = wd.magazine_size;
                        }
                    }
                }
            }
            if (debug_instant_ability_ && !player.ability_active) {
                player.ability_ready_tick = tick_;
            }
        }
    }

    // 9. Match rules (runs during Intro & Active)
    bool spawn_wave = false;
    uint16_t wave_bots = 0;
    uint16_t wave_prof = 0;
    match_rules_.step(setup_, grid_, actors_, actor_count_, sounds_, events_, tick_, dt, spawn_wave, wave_bots, wave_prof);
    if (spawn_wave) {
        spawn_survival_wave(wave_bots, wave_prof);
    }

    if ((player.flags & kActorFlagAlive) != 0 &&
        (match_rules_.phase() == MatchPhase::Active || match_rules_.phase() == MatchPhase::Intro)) {
        survival_time_ms_ = match_time_ms();
    }

    // 10. Player sound clues, visibility flags & FoV polygon
    sounds_.update_player_clues(player, actors_, actor_count_, faction_hostile_, grid_, setup_.sim, tick_);
    VisibilitySystem::update_player_visibility_flags(grid_, setup_, tick_, player, actors_, actor_count_, events_);

    const auto t_fov0 = Clock::now();
    const HeroDef& ph = setup_.heroes[player.hero_index];
    VisibilitySystem::update_player_fov_polygon(
        grid_,
        player.position,
        player.facing_radians,
        ph.fov_radians,
        ph.vision_range * player.modifiers.vision_range_mult,
        grid_.map_version(),
        fov_cache_);
    const auto t_fov1 = Clock::now();
    perf_.last_fov_ms = std::chrono::duration<double, std::milli>(t_fov1 - t_fov0).count();

    ++tick_;

    // 11. Perf counters
    const auto t_end = Clock::now();
    perf_.total_ticks = tick_;
    perf_.last_tick_ms = std::chrono::duration<double, std::milli>(t_end - t_start).count();
    if (perf_.last_tick_ms > perf_.max_tick_ms) {
        perf_.max_tick_ms = perf_.last_tick_ms;
    }
    uint32_t alive_cnt = 0;
    for (uint32_t i = 0; i < actor_count_; ++i) {
        if (actors_[i].active && (actors_[i].flags & kActorFlagAlive) != 0) ++alive_cnt;
    }
    perf_.active_actors = alive_cnt;
    perf_.active_projectiles = projectiles_.active_count();
    perf_.active_loot = loot_.active_count();
    perf_.active_sounds = sounds_.active_event_count(tick_, ms_to_ticks(setup_.sim.sound_clue_lifetime_ms, setup_.sim.tick_rate));
    perf_.fov_ray_count = fov_cache_.ray_count;
    perf_.projectile_overflow_count = projectiles_.overflow_count();
    perf_.loot_overflow_count = loot_.overflow_count();
    perf_.event_overflow_count = events_.overflow_count();
}

InteractKind SimulationWorld::player_interact_hint() const {
    if (!initialized_ || actor_count_ == 0) {
        return InteractKind::None;
    }
    return loot_.query_player_interact_hint(actors_[0], setup_, grid_, match_rules_.active_objective());
}

uint64_t SimulationWorld::get_state_hash() const {
    uint64_t h = 14695981039346656037ULL;
    fnv1a_mix(h, tick_);
    fnv1a_mix(h, actor_count_);
    for (uint32_t i = 0; i < actor_count_; ++i) {
        const ActorRuntime& a = actors_[i];
        fnv1a_mix(h, a.entity_id);
        fnv1a_mix(h, a.position.x);
        fnv1a_mix(h, a.position.y);
        fnv1a_mix(h, a.facing_radians);
        fnv1a_mix(h, a.hp);
        fnv1a_mix(h, a.armor);
        fnv1a_mix(h, a.flags);
        fnv1a_mix(h, a.slots[0].mag_ammo);
        fnv1a_mix(h, a.slots[0].reserve_ammo);
    }
    const auto& bullets = projectiles_.bullets();
    for (uint32_t i = 0; i < kMaxProjectiles; ++i) {
        if (bullets[i].active) {
            fnv1a_mix(h, bullets[i].bullet_id);
            fnv1a_mix(h, bullets[i].position.x);
            fnv1a_mix(h, bullets[i].position.y);
        }
    }
    const float zr = zone_.current_radius();
    const Vec2 zc = zone_.current_center();
    fnv1a_mix(h, zr);
    fnv1a_mix(h, zc.x);
    fnv1a_mix(h, zc.y);
    fnv1a_mix(h, ai_rng_.state);
    fnv1a_mix(h, combat_rng_.state);
    fnv1a_mix(h, loot_rng_.state);
    fnv1a_mix(h, zone_rng_.state);
    return h;
}

bool SimulationWorld::debug_force_spawn_projectile(Vec2 pos, Vec2 vel, float damage, float range) {
    return projectiles_.spawn(0, 19, 0, WeaponFamily::Assault, pos, vel, std::atan2(vel.y, vel.x), damage, range, tick_);
}

void SimulationWorld::debug_set_actor_pos(uint32_t idx, Vec2 pos, float facing) {
    if (idx < actor_count_) {
        actors_[idx].position = pos;
        actors_[idx].prev_position = pos;
        actors_[idx].facing_radians = facing;
        grid_.resolve_circle(actors_[idx].position, setup_.sim.actor_radius);
    }
}

void SimulationWorld::debug_refill_player() {
    if (!initialized_ || actor_count_ == 0 || setup_.weapon_count == 0) {
        return;
    }
    ActorRuntime& p = actors_[0];
    if ((p.flags & kActorFlagAlive) == 0) {
        return;
    }
    p.hp = p.max_hp;
    p.armor = p.max_armor;
    for (int s = 0; s < 2; ++s) {
        if (p.slots[s].valid && p.slots[s].weapon_index < setup_.weapon_count) {
            const WeaponDef& wd = setup_.weapons[p.slots[s].weapon_index];
            p.slots[s].mag_ammo = wd.magazine_size;
            p.slots[s].reserve_ammo = wd.reserve_capacity;
        }
    }
    p.is_reloading = false;
    p.flags &= ~kActorFlagReloading;
    p.ability_ready_tick = tick_;
}

void SimulationWorld::debug_prepare_player_reload() {
    if (!initialized_ || actor_count_ == 0 || setup_.weapon_count == 0) {
        return;
    }
    ActorRuntime& p = actors_[0];
    if ((p.flags & kActorFlagAlive) == 0) {
        return;
    }
    WeaponSlotRuntime& slot = p.slots[p.active_slot];
    if (!slot.valid || slot.weapon_index >= setup_.weapon_count) {
        return;
    }
    const WeaponDef& wd = setup_.weapons[slot.weapon_index];
    slot.reserve_ammo = std::max<uint16_t>(slot.reserve_ammo, wd.magazine_size);
    if (slot.mag_ammo >= wd.magazine_size && wd.magazine_size > 1) {
        slot.mag_ammo = static_cast<uint16_t>(wd.magazine_size - 1);
    }
}

void SimulationWorld::debug_set_player_loadout(int32_t primary_weapon_idx, int32_t alt_weapon_idx, int32_t cosmetic_idx) {
    if (!initialized_ || actor_count_ == 0 || setup_.weapon_count == 0) {
        return;
    }
    ActorRuntime& p = actors_[0];
    if ((p.flags & kActorFlagAlive) == 0) {
        return;
    }
    const int32_t max_w = static_cast<int32_t>(setup_.weapon_count) - 1;
    const uint16_t w0 = static_cast<uint16_t>(clampi(primary_weapon_idx, 0, max_w));
    const uint16_t w1 = static_cast<uint16_t>(clampi(alt_weapon_idx, 0, max_w));

    p.slots[0] = {w0, setup_.weapons[w0].magazine_size, setup_.weapons[w0].reserve_capacity, true};
    p.slots[1] = {w1, setup_.weapons[w1].magazine_size, setup_.weapons[w1].reserve_capacity, true};
    p.active_slot = 0;
    p.is_reloading = false;
    p.flags &= ~kActorFlagReloading;
    p.current_spread_rad = setup_.weapons[w0].spread_min_rad;
    p.cosmetic_index = static_cast<uint16_t>(std::max<int32_t>(0, cosmetic_idx));
}

void SimulationWorld::debug_set_player_hero(int32_t hero_idx) {
    if (!initialized_ || actor_count_ == 0 || setup_.hero_count == 0) {
        return;
    }
    ActorRuntime& p = actors_[0];
    const uint16_t h = static_cast<uint16_t>(clampi(hero_idx, 0, static_cast<int32_t>(setup_.hero_count) - 1));
    p.hero_index = h;
    const HeroDef& hd = setup_.heroes[h];
    p.max_hp = hd.base_hp + setup_.sim.hero_hp_per_level * static_cast<float>(p.hero_level - 1u);
    p.hp = p.max_hp;
    p.max_armor = setup_.sim.armor_max;
    p.armor = std::min(p.max_armor, hd.armor_value);
    p.ability_active = false;
    p.flags &= ~kActorFlagAbilityActive;
    p.ability_ready_tick = tick_;
    fov_cache_.valid = false;
}

void SimulationWorld::debug_apply_player_tuning(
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
    if (!initialized_ || actor_count_ == 0 || setup_.hero_count == 0 || setup_.weapon_count == 0) {
        return;
    }
    ActorRuntime& p = actors_[0];
    if (p.hero_index < setup_.hero_count) {
        HeroDef& hd = setup_.heroes[p.hero_index];
        hd = base_heroes_[p.hero_index];
        hd.movement_speed = clampf(move_speed, 40.0f, 600.0f);
        hd.fov_radians = clampf(fov_deg, 20.0f, 355.0f) * kDegToRad;
        hd.vision_range = clampf(vision_range, 100.0f, 1500.0f);
        hd.noise_multiplier = clampf(noise_mult, 0.0f, 4.0f);
    }

    p.max_hp = clampf(max_hp, 20.0f, 2000.0f);
    p.hp = std::min(p.hp, p.max_hp);
    p.max_armor = clampf(max_armor, 0.0f, 500.0f);
    p.armor = std::min(p.armor, p.max_armor);
    setup_.sim.armor_max = std::max(50.0f, p.max_armor);

    const float fr = clampf(fire_rate_mult, 0.2f, 4.0f);
    const float rr = clampf(reload_speed_mult, 0.2f, 4.0f);
    const float sp = clampf(spread_mult, 0.0f, 3.0f);

    for (uint16_t i = 0; i < setup_.weapon_count; ++i) {
        WeaponDef& wd = setup_.weapons[i];
        const WeaponDef& bw = base_weapons_[i];
        wd = bw;
        wd.fire_interval_ms = static_cast<uint32_t>(std::max<int32_t>(20, static_cast<int32_t>(std::round(static_cast<float>(bw.fire_interval_ms) / fr))));
        wd.reload_ms = static_cast<uint32_t>(std::max<int32_t>(120, static_cast<int32_t>(std::round(static_cast<float>(bw.reload_ms) / rr))));
        wd.spread_min_rad = bw.spread_min_rad * sp;
        wd.spread_max_rad = bw.spread_max_rad * sp;
        wd.recoil_rad = bw.recoil_rad * sp;
    }

    const WeaponSlotRuntime& active_slot = p.slots[p.active_slot];
    if (active_slot.valid && active_slot.weapon_index < setup_.weapon_count) {
        WeaponDef& awd = setup_.weapons[active_slot.weapon_index];
        if (projectile_speed > 50.0f) {
            awd.projectile_speed = clampf(projectile_speed, 200.0f, 5000.0f);
        }
        p.current_spread_rad = clampf(p.current_spread_rad, awd.spread_min_rad, std::max(awd.spread_min_rad, awd.spread_max_rad));
    }

    setup_.aim_assist = aim_assist;
    setup_.auto_fire = auto_fire;
    debug_god_mode_ = god_mode;
    debug_infinite_ammo_ = infinite_ammo;
    debug_instant_ability_ = instant_ability;
    fov_cache_.valid = false;
}

}  // namespace ashline
