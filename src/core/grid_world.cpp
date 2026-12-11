#include "core/grid_world.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <vector>

namespace ashline {

void GridWorld::reset(uint16_t width, uint16_t height, float cell_size) {
    width_ = width;
    height_ = height;
    cell_size_ = (cell_size > 1.0f) ? cell_size : 32.0f;
    inv_cell_size_ = 1.0f / cell_size_;
    map_version_ = 1;

    const size_t n = static_cast<size_t>(width_) * static_cast<size_t>(height_);
    if (n <= kMaxGridCells) {
        std::fill_n(flags_.begin(), n, uint8_t{0});
        std::fill_n(materials_.begin(), n, SurfaceMaterial::Concrete);
        std::fill_n(chars_.begin(), n, '.');
    }

    door_count_ = 0;
    container_count_ = 0;
    spawn_count_ = 0;
    loot_point_count_ = 0;
    patrol_node_count_ = 0;
    has_relay_ = false;
    has_cache_ = false;
    has_extraction_ = false;
}

bool GridWorld::build_from_ascii(const char* const* rows, uint16_t row_count, uint16_t col_count, float cell_size) {
    if (!rows || row_count == 0 || col_count == 0 || row_count > kMaxGridH || col_count > kMaxGridW) {
        return false;
    }

    reset(col_count, row_count, cell_size);

    for (uint16_t y = 0; y < row_count; ++y) {
        const char* row = rows[y];
        if (!row) {
            return false;
        }
        const size_t len = std::strlen(row);
        if (len < col_count) {
            return false;
        }
        for (uint16_t x = 0; x < col_count; ++x) {
            const size_t idx = static_cast<size_t>(y) * width_ + static_cast<size_t>(x);
            const char ch = row[x];
            chars_[idx] = ch;
            uint8_t f = 0;
            SurfaceMaterial mat = SurfaceMaterial::Concrete;
            const Vec2 center = cell_center(x, y);

            switch (ch) {
                case '#':
                    f = kCellBlockMove | kCellBlockVision | kCellBlockProjectile;
                    mat = SurfaceMaterial::Concrete;
                    break;
                case 'M':
                    f = kCellBlockMove | kCellBlockVision | kCellBlockProjectile;
                    mat = SurfaceMaterial::Metal;
                    break;
                case 'D':
                    f = kCellDoor | kCellBlockMove | kCellBlockVision | kCellBlockProjectile;
                    mat = SurfaceMaterial::Metal;
                    break;
                case 'd':
                    f = kCellDoor;
                    mat = SurfaceMaterial::Metal;
                    break;
                case 'c':
                    f = kCellBlockMove | kCellBlockProjectile;
                    mat = SurfaceMaterial::Concrete;
                    break;
                case 's':
                    f = kCellBlockMove | kCellBlockProjectile;
                    mat = SurfaceMaterial::Dirt;
                    break;
                case 'b':
                    f = kCellConceal;
                    mat = SurfaceMaterial::Dirt;
                    break;
                case 'L':
                    f = kCellContainer | kCellBlockMove | kCellBlockProjectile;
                    mat = SurfaceMaterial::Metal;
                    if (container_count_ < kMaxContainers) {
                        containers_[container_count_++] = {{static_cast<int16_t>(x), static_cast<int16_t>(y)}, center, false};
                    }
                    break;
                case ',':
                    mat = SurfaceMaterial::Dirt;
                    break;
                case ':':
                    mat = SurfaceMaterial::Asphalt;
                    break;
                case '=':
                    mat = SurfaceMaterial::Metal;
                    break;
                case 'S':
                    if (spawn_count_ < kMaxSpawnPoints) {
                        spawn_points_[spawn_count_++] = center;
                    }
                    break;
                case 'l':
                    if (loot_point_count_ < kMaxLootPoints) {
                        loot_points_[loot_point_count_++] = center;
                    }
                    break;
                case 'P':
                    if (patrol_node_count_ < kMaxPatrolNodes) {
                        patrol_nodes_[patrol_node_count_++] = center;
                    }
                    break;
                case 'R':
                    has_relay_ = true;
                    relay_pos_ = center;
                    break;
                case 'C':
                    has_cache_ = true;
                    cache_pos_ = center;
                    break;
                case 'X':
                    has_extraction_ = true;
                    extraction_pos_ = center;
                    break;
                case '.':
                default:
                    mat = SurfaceMaterial::Concrete;
                    break;
            }
            flags_[idx] = f;
            materials_[idx] = mat;
        }
    }

    // Group adjacent door cells via iterative flood fill (4-connected).
    std::vector<uint8_t> visited(static_cast<size_t>(width_) * height_, 0);
    std::array<CellCoord, kMaxDoorCells> stack{};

    for (uint16_t y = 0; y < height_; ++y) {
        for (uint16_t x = 0; x < width_; ++x) {
            const size_t idx = static_cast<size_t>(y) * width_ + static_cast<size_t>(x);
            if ((flags_[idx] & kCellDoor) == 0 || visited[idx] != 0) {
                continue;
            }
            if (door_count_ >= kMaxDoors) {
                break;
            }
            DoorGroup grp{};
            grp.open = (chars_[idx] == 'd');
            uint32_t stack_top = 0;
            stack[stack_top++] = {static_cast<int16_t>(x), static_cast<int16_t>(y)};
            visited[idx] = 1;

            Vec2 sum{};
            while (stack_top > 0) {
                const CellCoord cur = stack[--stack_top];
                if (grp.cell_count < kMaxDoorCells) {
                    grp.cells[grp.cell_count++] = cur;
                    sum += cell_center(cur.x, cur.y);
                }
                const int32_t dx[4] = {1, -1, 0, 0};
                const int32_t dy[4] = {0, 0, 1, -1};
                for (int d = 0; d < 4; ++d) {
                    const int32_t nx = static_cast<int32_t>(cur.x) + dx[d];
                    const int32_t ny = static_cast<int32_t>(cur.y) + dy[d];
                    if (!in_bounds(nx, ny)) {
                        continue;
                    }
                    const size_t nidx = static_cast<size_t>(ny) * width_ + static_cast<size_t>(nx);
                    if ((flags_[nidx] & kCellDoor) != 0 && visited[nidx] == 0) {
                        visited[nidx] = 1;
                        if (stack_top < kMaxDoorCells) {
                            stack[stack_top++] = {static_cast<int16_t>(nx), static_cast<int16_t>(ny)};
                        }
                    }
                }
            }
            if (grp.cell_count > 0) {
                grp.center = sum / static_cast<float>(grp.cell_count);
                doors_[door_count_++] = grp;
            }
        }
    }

    return true;
}

SurfaceMaterial GridWorld::material_at_world(Vec2 p) const {
    const CellCoord c = world_to_cell(p);
    return cell_material(c.x, c.y);
}

bool GridWorld::is_concealed_at(Vec2 p) const {
    const CellCoord c = world_to_cell(p);
    return (cell_flags(c.x, c.y) & kCellConceal) != 0;
}

RayHit GridWorld::raycast(Vec2 from, Vec2 to, uint8_t block_mask) const {
    RayHit result{};
    const Vec2 delta = to - from;
    const float dist_sq = length_sq(delta);

    const CellCoord start = world_to_cell(from);
    if ((cell_flags(start.x, start.y) & block_mask) != 0) {
        result.hit = true;
        result.t = 0.0f;
        result.point = from;
        result.cell_x = start.x;
        result.cell_y = start.y;
        return result;
    }

    if (dist_sq <= 1e-10f) {
        result.hit = false;
        result.t = 1.0f;
        result.point = to;
        return result;
    }

    int32_t cx = start.x;
    int32_t cy = start.y;
    const CellCoord end = world_to_cell(to);

    const int32_t step_x = (delta.x > 0.0f) ? 1 : ((delta.x < 0.0f) ? -1 : 0);
    const int32_t step_y = (delta.y > 0.0f) ? 1 : ((delta.y < 0.0f) ? -1 : 0);

    const float inf = 1e30f;
    float t_max_x = inf;
    float t_delta_x = inf;
    if (step_x != 0) {
        const float next_boundary_x = static_cast<float>(cx + (step_x > 0 ? 1 : 0)) * cell_size_;
        t_max_x = (next_boundary_x - from.x) / delta.x;
        t_delta_x = (static_cast<float>(step_x) * cell_size_) / delta.x;
        if (t_max_x < 0.0f) t_max_x = 0.0f;
    }

    float t_max_y = inf;
    float t_delta_y = inf;
    if (step_y != 0) {
        const float next_boundary_y = static_cast<float>(cy + (step_y > 0 ? 1 : 0)) * cell_size_;
        t_max_y = (next_boundary_y - from.y) / delta.y;
        t_delta_y = (static_cast<float>(step_y) * cell_size_) / delta.y;
        if (t_max_y < 0.0f) t_max_y = 0.0f;
    }

    // Bound iterations safely
    const int32_t max_steps = static_cast<int32_t>(width_ + height_) * 2 + 8;
    for (int32_t i = 0; i < max_steps; ++i) {
        if (cx == end.x && cy == end.y) {
            break;
        }
        float t_enter = 0.0f;
        if (t_max_x < t_max_y) {
            if (t_max_x > 1.0f) {
                break;
            }
            t_enter = t_max_x;
            cx += step_x;
            t_max_x += t_delta_x;
        } else {
            if (t_max_y > 1.0f) {
                break;
            }
            t_enter = t_max_y;
            cy += step_y;
            t_max_y += t_delta_y;
        }

        if ((cell_flags(cx, cy) & block_mask) != 0) {
            result.hit = true;
            result.t = clampf(t_enter, 0.0f, 1.0f);
            result.point = from + delta * result.t;
            result.cell_x = static_cast<int16_t>(cx);
            result.cell_y = static_cast<int16_t>(cy);
            return result;
        }
    }

    result.hit = false;
    result.t = 1.0f;
    result.point = to;
    return result;
}

void GridWorld::walls_between(Vec2 a, Vec2 b, uint32_t max_walls, uint32_t& out_walls, uint32_t& out_doors) const {
    out_walls = 0;
    out_doors = 0;
    const Vec2 delta = b - a;
    if (length_sq(delta) <= 1e-10f) {
        return;
    }

    const CellCoord start = world_to_cell(a);
    const CellCoord end = world_to_cell(b);
    int32_t cx = start.x;
    int32_t cy = start.y;

    const int32_t step_x = (delta.x > 0.0f) ? 1 : ((delta.x < 0.0f) ? -1 : 0);
    const int32_t step_y = (delta.y > 0.0f) ? 1 : ((delta.y < 0.0f) ? -1 : 0);

    const float inf = 1e30f;
    float t_max_x = inf, t_delta_x = inf;
    if (step_x != 0) {
        const float nb = static_cast<float>(cx + (step_x > 0 ? 1 : 0)) * cell_size_;
        t_max_x = std::max(0.0f, (nb - a.x) / delta.x);
        t_delta_x = (static_cast<float>(step_x) * cell_size_) / delta.x;
    }
    float t_max_y = inf, t_delta_y = inf;
    if (step_y != 0) {
        const float nb = static_cast<float>(cy + (step_y > 0 ? 1 : 0)) * cell_size_;
        t_max_y = std::max(0.0f, (nb - a.y) / delta.y);
        t_delta_y = (static_cast<float>(step_y) * cell_size_) / delta.y;
    }

    uint8_t prev_block = cell_flags(cx, cy) & (kCellBlockVision | kCellDoor);
    const int32_t max_steps = static_cast<int32_t>(width_ + height_) * 2 + 8;
    for (int32_t i = 0; i < max_steps; ++i) {
        if (cx == end.x && cy == end.y) {
            break;
        }
        if (t_max_x < t_max_y) {
            if (t_max_x > 1.0f) break;
            cx += step_x;
            t_max_x += t_delta_x;
        } else {
            if (t_max_y > 1.0f) break;
            cy += step_y;
            t_max_y += t_delta_y;
        }

        const uint8_t f = cell_flags(cx, cy);
        const uint8_t cur_block = f & kCellBlockVision;
        if (cur_block != 0 && (prev_block & kCellBlockVision) == 0) {
            if ((f & kCellDoor) != 0) {
                ++out_doors;
            } else {
                ++out_walls;
            }
            if (out_walls + out_doors >= max_walls) {
                break;
            }
        }
        prev_block = cur_block;
    }
}

void GridWorld::resolve_circle(Vec2& pos, float radius) const {
    for (int iter = 0; iter < 2; ++iter) {
        const int32_t min_cx = static_cast<int32_t>(std::floor((pos.x - radius - 1.0f) * inv_cell_size_));
        const int32_t max_cx = static_cast<int32_t>(std::floor((pos.x + radius + 1.0f) * inv_cell_size_));
        const int32_t min_cy = static_cast<int32_t>(std::floor((pos.y - radius - 1.0f) * inv_cell_size_));
        const int32_t max_cy = static_cast<int32_t>(std::floor((pos.y + radius + 1.0f) * inv_cell_size_));

        for (int32_t cy = min_cy; cy <= max_cy; ++cy) {
            for (int32_t cx = min_cx; cx <= max_cx; ++cx) {
                if ((cell_flags(cx, cy) & kCellBlockMove) == 0) {
                    continue;
                }
                const float x0 = static_cast<float>(cx) * cell_size_;
                const float y0 = static_cast<float>(cy) * cell_size_;
                const float x1 = x0 + cell_size_;
                const float y1 = y0 + cell_size_;

                const float qx = clampf(pos.x, x0, x1);
                const float qy = clampf(pos.y, y0, y1);
                const float dx = pos.x - qx;
                const float dy = pos.y - qy;
                const float d_sq = dx * dx + dy * dy;

                if (d_sq < radius * radius) {
                    if (d_sq > 1e-8f) {
                        const float d = std::sqrt(d_sq);
                        const float push = radius - d;
                        pos.x += (dx / d) * push;
                        pos.y += (dy / d) * push;
                    } else {
                        // Circle center is inside cell; push out along minimum penetration axis
                        const float left_pen = (pos.x - x0) + radius;
                        const float right_pen = (x1 - pos.x) + radius;
                        const float top_pen = (pos.y - y0) + radius;
                        const float bot_pen = (y1 - pos.y) + radius;
                        const float min_pen = std::min(std::min(left_pen, right_pen), std::min(top_pen, bot_pen));
                        if (min_pen == left_pen) pos.x = x0 - radius;
                        else if (min_pen == right_pen) pos.x = x1 + radius;
                        else if (min_pen == top_pen) pos.y = y0 - radius;
                        else pos.y = y1 + radius;
                    }
                }
            }
        }
    }

    // Clamp to world bounds with actor radius margin
    pos.x = clampf(pos.x, radius, world_width() - radius);
    pos.y = clampf(pos.y, radius, world_height() - radius);
}

int32_t GridWorld::find_nearest_door(Vec2 pos, float max_dist) const {
    int32_t best = -1;
    float best_sq = max_dist * max_dist;
    for (uint16_t i = 0; i < door_count_; ++i) {
        const float d_sq = distance_sq(pos, doors_[i].center);
        if (d_sq <= best_sq) {
            best_sq = d_sq;
            best = static_cast<int32_t>(i);
        }
    }
    return best;
}

void GridWorld::set_door_open(uint16_t idx, bool open) {
    if (idx >= door_count_) {
        return;
    }
    DoorGroup& grp = doors_[idx];
    if (grp.open == open) {
        return;
    }
    grp.open = open;
    for (uint8_t i = 0; i < grp.cell_count; ++i) {
        const CellCoord c = grp.cells[i];
        const size_t cidx = static_cast<size_t>(c.y) * width_ + static_cast<size_t>(c.x);
        if (open) {
            flags_[cidx] = kCellDoor;
            chars_[cidx] = 'd';
        } else {
            flags_[cidx] = kCellDoor | kCellBlockMove | kCellBlockVision | kCellBlockProjectile;
            chars_[cidx] = 'D';
        }
    }
    ++map_version_;
}

int32_t GridWorld::find_nearest_unopened_container(Vec2 pos, float max_dist) const {
    int32_t best = -1;
    float best_sq = max_dist * max_dist;
    for (uint16_t i = 0; i < container_count_; ++i) {
        if (containers_[i].opened) {
            continue;
        }
        const float d_sq = distance_sq(pos, containers_[i].center);
        if (d_sq <= best_sq) {
            best_sq = d_sq;
            best = static_cast<int32_t>(i);
        }
    }
    return best;
}

void GridWorld::mark_container_opened(uint16_t idx) {
    if (idx < container_count_) {
        containers_[idx].opened = true;
    }
}

}  // namespace ashline
