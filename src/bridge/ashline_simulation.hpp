#pragma once

#include "core/world.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <string>

namespace godot {

class AshlineSimulation : public RefCounted {
    GDCLASS(AshlineSimulation, RefCounted)

protected:
    static void _bind_methods();

public:
    AshlineSimulation() = default;
    ~AshlineSimulation() override = default;

    bool setup(const Dictionary& cfg);
    String get_last_error() const;

    void set_player_input(Vector2 move, Vector2 aim, bool aim_active, int32_t buttons_bitmask);
    int32_t step(double delta);
    float get_interpolation_alpha() const;

    Dictionary get_protocol() const;
    PackedFloat32Array get_actor_snapshot();
    PackedFloat32Array get_projectile_snapshot();
    PackedFloat32Array get_loot_snapshot();
    PackedVector2Array get_player_fov_polygon();
    PackedFloat32Array get_sound_clues();
    PackedFloat32Array get_hud_state();
    PackedFloat32Array drain_events();

    Dictionary get_match_result() const;
    Dictionary get_perf_counters() const;
    int64_t get_state_hash() const;
    Array get_debug_bot_states() const;

    bool debug_force_spawn_projectile(Vector2 pos, Vector2 vel, float damage, float range);
    void debug_set_ai_enabled(bool enabled);
    void debug_refill_player();
    void debug_prepare_player_reload();
    void debug_set_player_loadout(int32_t primary_weapon_idx, int32_t alt_weapon_idx, int32_t cosmetic_idx);
    void debug_set_player_hero(int32_t hero_idx);
    void debug_apply_player_tuning(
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
        bool instant_ability);
    PackedVector2Array get_debug_actor_fov_polygon(int32_t slot_idx);
    PackedFloat32Array get_debug_active_sounds();
    Dictionary get_debug_player_metrics() const;

private:
    ashline::SimulationWorld world_{};
    std::string last_error_{};

    // Reused snapshot buffers (avoid per-frame allocations)
    PackedFloat32Array actor_snapshot_{};
    PackedFloat32Array projectile_snapshot_{};
    PackedFloat32Array loot_snapshot_{};
    PackedVector2Array fov_polygon_{};
    PackedFloat32Array sound_clues_{};
    PackedFloat32Array hud_state_{};
    PackedFloat32Array events_out_{};
    PackedVector2Array debug_fov_polygon_{};
    PackedFloat32Array debug_active_sounds_{};
    ashline::FovCache scratch_fov_cache_{};
};

}  // namespace godot
