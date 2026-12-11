#pragma once

#include "core/constants.hpp"

#include <array>
#include <cstdint>

namespace ashline {

enum class SimEventType : uint16_t {
    Shot = 0,
    HitActor = 1,
    HitWall = 2,
    Death = 3,
    ReloadStart = 4,
    ReloadEnd = 5,
    Empty = 6,
    Pickup = 7,
    Door = 8,
    Ability = 9,
    ZonePhase = 10,
    WaveStart = 11,
    Objective = 12,
    Footstep = 13,
    LostSight = 14,
    MatchEnd = 15
};

struct SimEvent {
    SimEventType type = SimEventType::Shot;
    float x = 0.0f;
    float y = 0.0f;
    float a = 0.0f;
    float b = 0.0f;
    float c = 0.0f;
};

class EventQueue {
public:
    void clear() {
        count_ = 0;
        overflow_count_ = 0;
    }

    void push(SimEventType type, float x, float y, float a = 0.0f, float b = 0.0f, float c = 0.0f) {
        if (count_ >= kMaxEvents) {
            ++overflow_count_;
            return;
        }
        events_[count_++] = {type, x, y, a, b, c};
    }

    uint32_t count() const { return count_; }
    uint32_t overflow_count() const { return overflow_count_; }
    const SimEvent* data() const { return events_.data(); }

    void reset_read() { count_ = 0; }

private:
    std::array<SimEvent, kMaxEvents> events_{};
    uint32_t count_ = 0;
    uint32_t overflow_count_ = 0;
};

}  // namespace ashline
