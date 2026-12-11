#pragma once

#include <cstdint>

namespace ashline {

// Deterministic PCG32 PRNG (O'Neill, 2014). Zero heap allocation, fast, portable.
struct Pcg32 {
    uint64_t state = 0x853c49e6748fea9bULL;
    uint64_t inc = 0xda3e39cb94b95bdbULL;

    void seed(uint64_t init_state, uint64_t stream_id = 1ULL) {
        state = 0ULL;
        inc = (stream_id << 1u) | 1ULL;
        next_u32();
        state += init_state;
        next_u32();
    }

    uint32_t next_u32() {
        const uint64_t oldstate = state;
        state = oldstate * 6364136223846793005ULL + inc;
        const uint32_t xorshifted = static_cast<uint32_t>(((oldstate >> 18u) ^ oldstate) >> 27u);
        const uint32_t rot = static_cast<uint32_t>(oldstate >> 59u);
        return (xorshifted >> rot) | (xorshifted << ((-rot) & 31u));
    }

    // Returns uniform float in [0.0f, 1.0f)
    float next_float01() {
        return static_cast<float>(next_u32() >> 8) * (1.0f / 16777216.0f);
    }

    // Returns uniform float in [lo, hi]
    float range_float(float lo, float hi) {
        return lo + (hi - lo) * next_float01();
    }

    // Returns uniform integer in [0, bound)
    uint32_t next_bounded(uint32_t bound) {
        if (bound <= 1u) {
            return 0u;
        }
        const uint32_t threshold = (~bound + 1u) % bound;
        for (;;) {
            const uint32_t r = next_u32();
            if (r >= threshold) {
                return r % bound;
            }
        }
    }

    int32_t range_int(int32_t lo, int32_t hi) {
        if (hi <= lo) {
            return lo;
        }
        const uint32_t span = static_cast<uint32_t>(hi - lo) + 1u;
        return lo + static_cast<int32_t>(next_bounded(span));
    }
};

}  // namespace ashline
