#pragma once

#include "core/constants.hpp"
#include "core/grid_world.hpp"
#include "core/types.hpp"

#include <array>
#include <cstdint>
#include <vector>

namespace ashline {

enum class PathPriority : uint8_t {
    Explore = 0,
    Investigate = 1,
    Combat = 2
};

struct PathRequest {
    uint16_t bot_slot = 0;
    Vec2 start{};
    Vec2 goal{};
    PathPriority priority = PathPriority::Explore;
    bool active = false;
};

class PathfindingSystem {
public:
    void reset();

    void enqueue_request(uint16_t bot_slot, Vec2 start, Vec2 goal, PathPriority priority);

    uint32_t process_budget(
        const GridWorld& grid,
        std::array<BotAIState, kMaxBots>& bot_ai,
        uint32_t budget = kPathBudgetPerTick);

    bool find_path_sync(
        const GridWorld& grid,
        Vec2 start,
        Vec2 goal,
        std::array<Vec2, kMaxPathNodes>& out_points,
        uint16_t& out_count);

private:
    struct HeapNode {
        uint16_t cell_idx = 0;
        float f_score = 0.0f;
    };

    void heap_push(uint16_t cell_idx, float f_score);
    HeapNode heap_pop();
    CellCoord find_nearest_walkable(const GridWorld& grid, CellCoord c) const;
    static bool has_wide_los(const GridWorld& grid, Vec2 a, Vec2 b, float half_width);

    std::array<PathRequest, kMaxPathRequests> queue_{};
    std::vector<uint32_t> stamp_{};
    std::vector<uint8_t> closed_{};
    std::vector<float> g_score_{};
    std::vector<int32_t> parent_{};
    std::vector<HeapNode> heap_{};
    std::vector<CellCoord> scratch_cells_{};
    uint32_t current_stamp_ = 1;
    uint32_t heap_size_ = 0;
};

}  // namespace ashline
