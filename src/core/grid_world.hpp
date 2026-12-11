#pragma once

#include "core/constants.hpp"
#include "core/math.hpp"

#include <array>
#include <cstdint>

namespace ashline {

enum CellFlag : uint8_t {
    kCellBlockMove = 1u << 0,
    kCellBlockVision = 1u << 1,
    kCellBlockProjectile = 1u << 2,
    kCellConceal = 1u << 3,
    kCellDoor = 1u << 4,
    kCellContainer = 1u << 5
};

enum class SurfaceMaterial : uint8_t {
    Concrete = 0,
    Dirt = 1,
    Asphalt = 2,
    Metal = 3
};

struct CellCoord {
    int16_t x = 0;
    int16_t y = 0;
};

struct DoorGroup {
    std::array<CellCoord, kMaxDoorCells> cells{};
    uint8_t cell_count = 0;
    Vec2 center{};
    bool open = false;
};

struct ContainerState {
    CellCoord cell{};
    Vec2 center{};
    bool opened = false;
};

struct RayHit {
    bool hit = false;
    float t = 1.0f;
    Vec2 point{};
    int16_t cell_x = -1;
    int16_t cell_y = -1;
};

class GridWorld {
public:
    void reset(uint16_t width, uint16_t height, float cell_size);
    bool build_from_ascii(const char* const* rows, uint16_t row_count, uint16_t col_count, float cell_size);

    uint16_t width() const { return width_; }
    uint16_t height() const { return height_; }
    float cell_size() const { return cell_size_; }
    float inv_cell_size() const { return inv_cell_size_; }
    float world_width() const { return static_cast<float>(width_) * cell_size_; }
    float world_height() const { return static_cast<float>(height_) * cell_size_; }
    uint32_t map_version() const { return map_version_; }

    bool in_bounds(int32_t cx, int32_t cy) const {
        return cx >= 0 && cy >= 0 && cx < static_cast<int32_t>(width_) && cy < static_cast<int32_t>(height_);
    }

    uint8_t cell_flags(int32_t cx, int32_t cy) const {
        if (!in_bounds(cx, cy)) {
            return kCellBlockMove | kCellBlockVision | kCellBlockProjectile;
        }
        return flags_[static_cast<size_t>(cy) * width_ + static_cast<size_t>(cx)];
    }

    char cell_char(int32_t cx, int32_t cy) const {
        if (!in_bounds(cx, cy)) {
            return '#';
        }
        return chars_[static_cast<size_t>(cy) * width_ + static_cast<size_t>(cx)];
    }

    SurfaceMaterial cell_material(int32_t cx, int32_t cy) const {
        if (!in_bounds(cx, cy)) {
            return SurfaceMaterial::Concrete;
        }
        return materials_[static_cast<size_t>(cy) * width_ + static_cast<size_t>(cx)];
    }

    SurfaceMaterial material_at_world(Vec2 p) const;
    bool is_concealed_at(Vec2 p) const;
    bool is_walkable(int32_t cx, int32_t cy) const {
        return in_bounds(cx, cy) && (cell_flags(cx, cy) & kCellBlockMove) == 0;
    }

    Vec2 cell_center(int32_t cx, int32_t cy) const {
        return {(static_cast<float>(cx) + 0.5f) * cell_size_, (static_cast<float>(cy) + 0.5f) * cell_size_};
    }

    CellCoord world_to_cell(Vec2 p) const {
        return {
            static_cast<int16_t>(std::floor(p.x * inv_cell_size_)),
            static_cast<int16_t>(std::floor(p.y * inv_cell_size_))
        };
    }

    RayHit raycast(Vec2 from, Vec2 to, uint8_t block_mask) const;
    void walls_between(Vec2 a, Vec2 b, uint32_t max_walls, uint32_t& out_walls, uint32_t& out_doors) const;
    void resolve_circle(Vec2& pos, float radius) const;

    // Doors & containers
    uint16_t door_count() const { return door_count_; }
    const DoorGroup& door(uint16_t idx) const { return doors_[idx]; }
    int32_t find_nearest_door(Vec2 pos, float max_dist) const;
    void set_door_open(uint16_t idx, bool open);

    uint16_t container_count() const { return container_count_; }
    const ContainerState& container(uint16_t idx) const { return containers_[idx]; }
    int32_t find_nearest_unopened_container(Vec2 pos, float max_dist) const;
    void mark_container_opened(uint16_t idx);

    // Authored map markers
    uint16_t spawn_count() const { return spawn_count_; }
    Vec2 spawn_point(uint16_t idx) const { return spawn_points_[idx]; }

    uint16_t loot_point_count() const { return loot_point_count_; }
    Vec2 loot_point(uint16_t idx) const { return loot_points_[idx]; }

    uint16_t patrol_node_count() const { return patrol_node_count_; }
    Vec2 patrol_node(uint16_t idx) const { return patrol_nodes_[idx]; }

    bool has_relay() const { return has_relay_; }
    Vec2 relay_pos() const { return relay_pos_; }

    bool has_cache() const { return has_cache_; }
    Vec2 cache_pos() const { return cache_pos_; }

    bool has_extraction() const { return has_extraction_; }
    Vec2 extraction_pos() const { return extraction_pos_; }

private:
    uint16_t width_ = 0;
    uint16_t height_ = 0;
    float cell_size_ = 32.0f;
    float inv_cell_size_ = 1.0f / 32.0f;
    uint32_t map_version_ = 1;

    std::array<uint8_t, kMaxGridCells> flags_{};
    std::array<SurfaceMaterial, kMaxGridCells> materials_{};
    std::array<char, kMaxGridCells> chars_{};

    std::array<DoorGroup, kMaxDoors> doors_{};
    uint16_t door_count_ = 0;

    std::array<ContainerState, kMaxContainers> containers_{};
    uint16_t container_count_ = 0;

    std::array<Vec2, kMaxSpawnPoints> spawn_points_{};
    uint16_t spawn_count_ = 0;

    std::array<Vec2, kMaxLootPoints> loot_points_{};
    uint16_t loot_point_count_ = 0;

    std::array<Vec2, kMaxPatrolNodes> patrol_nodes_{};
    uint16_t patrol_node_count_ = 0;

    bool has_relay_ = false;
    Vec2 relay_pos_{};
    bool has_cache_ = false;
    Vec2 cache_pos_{};
    bool has_extraction_ = false;
    Vec2 extraction_pos_{};
};

}  // namespace ashline
