#include "ai/pathfinding.hpp"

#include <algorithm>
#include <cmath>

namespace ashline {

void PathfindingSystem::reset() {
    for (auto& q : queue_) {
        q = PathRequest{};
    }
    stamp_.assign(kMaxGridCells, 0u);
    closed_.assign(kMaxGridCells, 0u);
    g_score_.assign(kMaxGridCells, 0.0f);
    parent_.assign(kMaxGridCells, -1);
    heap_.resize(kMaxGridCells);
    scratch_cells_.resize(kMaxGridCells);
    current_stamp_ = 1;
    heap_size_ = 0;
}

void PathfindingSystem::enqueue_request(uint16_t bot_slot, Vec2 start, Vec2 goal, PathPriority priority) {
    // Update existing request for same bot
    for (uint32_t i = 0; i < kMaxPathRequests; ++i) {
        if (queue_[i].active && queue_[i].bot_slot == bot_slot) {
            queue_[i].start = start;
            queue_[i].goal = goal;
            queue_[i].priority = priority;
            return;
        }
    }
    // Find free slot
    for (uint32_t i = 0; i < kMaxPathRequests; ++i) {
        if (!queue_[i].active) {
            queue_[i] = {bot_slot, start, goal, priority, true};
            return;
        }
    }
    // Queue full: replace lowest-priority entry if incoming has strictly higher priority
    uint32_t lowest_idx = 0;
    for (uint32_t i = 1; i < kMaxPathRequests; ++i) {
        if (static_cast<uint8_t>(queue_[i].priority) < static_cast<uint8_t>(queue_[lowest_idx].priority)) {
            lowest_idx = i;
        }
    }
    if (static_cast<uint8_t>(priority) > static_cast<uint8_t>(queue_[lowest_idx].priority)) {
        queue_[lowest_idx] = {bot_slot, start, goal, priority, true};
    }
}

uint32_t PathfindingSystem::process_budget(
    const GridWorld& grid,
    std::array<BotAIState, kMaxBots>& bot_ai,
    uint32_t budget) {
    uint32_t done = 0;
    while (done < budget) {
        int32_t best_q = -1;
        for (uint32_t i = 0; i < kMaxPathRequests; ++i) {
            if (!queue_[i].active) {
                continue;
            }
            if (best_q < 0 ||
                static_cast<uint8_t>(queue_[i].priority) > static_cast<uint8_t>(queue_[best_q].priority)) {
                best_q = static_cast<int32_t>(i);
            }
        }
        if (best_q < 0) {
            break;
        }

        PathRequest req = queue_[static_cast<size_t>(best_q)];
        queue_[static_cast<size_t>(best_q)].active = false;

        if (req.bot_slot < kMaxBots) {
            BotAIState& ai = bot_ai[req.bot_slot];
            ai.path_pending = false;
            if (find_path_sync(grid, req.start, req.goal, ai.path_points, ai.path_count)) {
                ai.path_cursor = 0;
                ai.path_goal_cached = req.goal;
                ai.path_map_version = grid.map_version();
            } else {
                ai.path_count = 0;
                ai.path_cursor = 0;
            }
        }
        ++done;
    }
    return done;
}

void PathfindingSystem::heap_push(uint16_t cell_idx, float f_score) {
    if (heap_size_ >= kMaxGridCells) {
        return;
    }
    uint32_t idx = heap_size_++;
    heap_[idx] = {cell_idx, f_score};
    while (idx > 0) {
        const uint32_t parent = (idx - 1u) >> 1u;
        if (heap_[parent].f_score <= heap_[idx].f_score) {
            break;
        }
        std::swap(heap_[parent], heap_[idx]);
        idx = parent;
    }
}

PathfindingSystem::HeapNode PathfindingSystem::heap_pop() {
    const HeapNode top = heap_[0];
    heap_[0] = heap_[--heap_size_];
    uint32_t idx = 0;
    for (;;) {
        const uint32_t left = (idx << 1u) + 1u;
        const uint32_t right = left + 1u;
        uint32_t smallest = idx;
        if (left < heap_size_ && heap_[left].f_score < heap_[smallest].f_score) {
            smallest = left;
        }
        if (right < heap_size_ && heap_[right].f_score < heap_[smallest].f_score) {
            smallest = right;
        }
        if (smallest == idx) {
            break;
        }
        std::swap(heap_[idx], heap_[smallest]);
        idx = smallest;
    }
    return top;
}

CellCoord PathfindingSystem::find_nearest_walkable(const GridWorld& grid, CellCoord c) const {
    if (grid.is_walkable(c.x, c.y)) {
        return c;
    }
    for (int32_t r = 1; r <= 3; ++r) {
        for (int32_t dy = -r; dy <= r; ++dy) {
            for (int32_t dx = -r; dx <= r; ++dx) {
                const int32_t nx = c.x + dx;
                const int32_t ny = c.y + dy;
                if (grid.is_walkable(nx, ny)) {
                    return {static_cast<int16_t>(nx), static_cast<int16_t>(ny)};
                }
            }
        }
    }
    return c;
}

bool PathfindingSystem::has_wide_los(const GridWorld& grid, Vec2 a, Vec2 b, float half_width) {
    const Vec2 d = b - a;
    const float len = length(d);
    if (len <= 1e-3f) {
        return true;
    }
    const Vec2 perp = {-d.y / len * half_width, d.x / len * half_width};
    if (grid.raycast(a, b, kCellBlockMove).hit) return false;
    if (grid.raycast(a + perp, b + perp, kCellBlockMove).hit) return false;
    if (grid.raycast(a - perp, b - perp, kCellBlockMove).hit) return false;
    return true;
}

static inline float octile_h(int32_t x0, int32_t y0, int32_t x1, int32_t y1) {
    const float dx = static_cast<float>(std::abs(x1 - x0));
    const float dy = static_cast<float>(std::abs(y1 - y0));
    const float mn = std::min(dx, dy);
    const float mx = std::max(dx, dy);
    return (mx - mn) + 1.41421356f * mn;
}

bool PathfindingSystem::find_path_sync(
    const GridWorld& grid,
    Vec2 start,
    Vec2 goal,
    std::array<Vec2, kMaxPathNodes>& out_points,
    uint16_t& out_count) {
    out_count = 0;
    const uint16_t w = grid.width();
    const uint16_t h = grid.height();
    if (w == 0 || h == 0 || static_cast<uint32_t>(w) * h > kMaxGridCells) {
        return false;
    }

    CellCoord sc = find_nearest_walkable(grid, grid.world_to_cell(start));
    CellCoord gc = find_nearest_walkable(grid, grid.world_to_cell(goal));
    if (!grid.is_walkable(sc.x, sc.y) || !grid.is_walkable(gc.x, gc.y)) {
        return false;
    }

    if (sc.x == gc.x && sc.y == gc.y) {
        out_points[0] = grid.cell_center(gc.x, gc.y);
        out_count = 1;
        return true;
    }

    // Fast path: direct wide LOS
    const Vec2 goal_center = grid.cell_center(gc.x, gc.y);
    if (has_wide_los(grid, start, goal_center, 11.0f)) {
        out_points[0] = goal_center;
        out_count = 1;
        return true;
    }

    ++current_stamp_;
    if (current_stamp_ == 0) {
        std::fill(stamp_.begin(), stamp_.end(), 0u);
        current_stamp_ = 1;
    }
    heap_size_ = 0;

    const uint16_t start_idx = static_cast<uint16_t>(sc.y * w + sc.x);
    const uint16_t goal_idx = static_cast<uint16_t>(gc.y * w + gc.x);

    stamp_[start_idx] = current_stamp_;
    closed_[start_idx] = 0;
    g_score_[start_idx] = 0.0f;
    parent_[start_idx] = -1;
    heap_push(start_idx, octile_h(sc.x, sc.y, gc.x, gc.y));

    const int32_t dx[8] = {1, -1, 0, 0, 1, 1, -1, -1};
    const int32_t dy[8] = {0, 0, 1, -1, 1, -1, 1, -1};
    const float cost[8] = {1.0f, 1.0f, 1.0f, 1.0f, 1.41421356f, 1.41421356f, 1.41421356f, 1.41421356f};

    bool found = false;
    uint32_t expansions = 0;

    while (heap_size_ > 0 && expansions < kPathMaxExpansions) {
        const HeapNode cur = heap_pop();
        if (closed_[cur.cell_idx] != 0) {
            continue;
        }
        closed_[cur.cell_idx] = 1;
        ++expansions;

        if (cur.cell_idx == goal_idx) {
            found = true;
            break;
        }

        const int32_t cx = cur.cell_idx % w;
        const int32_t cy = cur.cell_idx / w;
        const float cur_g = g_score_[cur.cell_idx];

        for (int dir = 0; dir < 8; ++dir) {
            const int32_t nx = cx + dx[dir];
            const int32_t ny = cy + dy[dir];
            if (!grid.is_walkable(nx, ny)) {
                continue;
            }
            // Prevent corner cutting on diagonals
            if (dir >= 4) {
                if (!grid.is_walkable(cx + dx[dir], cy) || !grid.is_walkable(cx, cy + dy[dir])) {
                    continue;
                }
            }
            const uint16_t nidx = static_cast<uint16_t>(ny * w + nx);
            if (stamp_[nidx] == current_stamp_ && closed_[nidx] != 0) {
                continue;
            }
            const float tent_g = cur_g + cost[dir];
            if (stamp_[nidx] != current_stamp_ || tent_g < g_score_[nidx]) {
                stamp_[nidx] = current_stamp_;
                closed_[nidx] = 0;
                g_score_[nidx] = tent_g;
                parent_[nidx] = static_cast<int32_t>(cur.cell_idx);
                const float f = tent_g + octile_h(nx, ny, gc.x, gc.y) * 1.001f;
                heap_push(nidx, f);
            }
        }
    }

    if (!found) {
        return false;
    }

    // Reconstruct cell chain in reverse
    uint32_t raw_count = 0;
    int32_t walk = static_cast<int32_t>(goal_idx);
    while (walk >= 0 && raw_count < kMaxGridCells) {
        scratch_cells_[raw_count++] = {static_cast<int16_t>(walk % w), static_cast<int16_t>(walk / w)};
        if (walk == static_cast<int32_t>(start_idx)) {
            break;
        }
        walk = parent_[walk];
    }

    if (raw_count == 0) {
        return false;
    }

    // Reverse into forward world points in out_points (or apply string-pulling directly)
    // scratch_cells_[raw_count-1] is start, scratch_cells_[0] is goal.
    Vec2 anchor = start;
    int32_t idx = static_cast<int32_t>(raw_count) - 2;
    while (idx >= 0 && out_count < kMaxPathNodes) {
        int32_t furthest = idx;
        for (int32_t probe = idx - 1; probe >= 0; --probe) {
            const Vec2 cand = grid.cell_center(scratch_cells_[probe].x, scratch_cells_[probe].y);
            if (has_wide_los(grid, anchor, cand, 11.0f)) {
                furthest = probe;
            }
        }
        const Vec2 wp = grid.cell_center(scratch_cells_[furthest].x, scratch_cells_[furthest].y);
        out_points[out_count++] = wp;
        anchor = wp;
        idx = furthest - 1;
    }

    return out_count > 0;
}

}  // namespace ashline
