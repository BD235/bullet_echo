#pragma once

#include <cmath>
#include <cstdint>

namespace ashline {

constexpr float kPi = 3.14159265358979323846f;
constexpr float kTwoPi = 6.28318530717958647692f;
constexpr float kDegToRad = kPi / 180.0f;
constexpr float kRadToDeg = 180.0f / kPi;

struct Vec2 {
    float x = 0.0f;
    float y = 0.0f;

    constexpr Vec2() = default;
    constexpr Vec2(float px, float py) : x(px), y(py) {}

    constexpr Vec2 operator+(const Vec2& o) const { return {x + o.x, y + o.y}; }
    constexpr Vec2 operator-(const Vec2& o) const { return {x - o.x, y - o.y}; }
    constexpr Vec2 operator*(float s) const { return {x * s, y * s}; }
    constexpr Vec2 operator/(float s) const { return {x / s, y / s}; }
    Vec2& operator+=(const Vec2& o) { x += o.x; y += o.y; return *this; }
    Vec2& operator-=(const Vec2& o) { x -= o.x; y -= o.y; return *this; }
    Vec2& operator*=(float s) { x *= s; y *= s; return *this; }
};

inline constexpr float dot(Vec2 a, Vec2 b) {
    return a.x * b.x + a.y * b.y;
}

inline constexpr float length_sq(Vec2 v) {
    return v.x * v.x + v.y * v.y;
}

inline float length(Vec2 v) {
    return std::sqrt(length_sq(v));
}

inline float distance_sq(Vec2 a, Vec2 b) {
    return length_sq(b - a);
}

inline float distance(Vec2 a, Vec2 b) {
    return std::sqrt(distance_sq(a, b));
}

inline Vec2 normalized(Vec2 v) {
    const float len_sq = length_sq(v);
    if (len_sq <= 1e-12f) {
        return {0.0f, 0.0f};
    }
    const float inv = 1.0f / std::sqrt(len_sq);
    return {v.x * inv, v.y * inv};
}

inline constexpr float clampf(float v, float lo, float hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

inline constexpr int32_t clampi(int32_t v, int32_t lo, int32_t hi) {
    return (v < lo) ? lo : ((v > hi) ? hi : v);
}

inline float wrap_angle(float a) {
    float r = std::fmod(a + kPi, kTwoPi);
    if (r < 0.0f) {
        r += kTwoPi;
    }
    return r - kPi;
}

inline float angle_diff(float from, float to) {
    return wrap_angle(to - from);
}

inline float rotate_toward(float current, float target, float max_step) {
    const float diff = angle_diff(current, target);
    if (std::fabs(diff) <= max_step) {
        return wrap_angle(target);
    }
    return wrap_angle(current + (diff > 0.0f ? max_step : -max_step));
}

inline Vec2 from_angle(float rad) {
    return {std::cos(rad), std::sin(rad)};
}

// Segment p0->p1 vs circle (center, radius). Returns true if hit with earliest t in [0, 1].
inline bool segment_circle_intersect(Vec2 p0, Vec2 p1, Vec2 center, float radius, float& out_t) {
    const Vec2 d = p1 - p0;
    const Vec2 f = p0 - center;
    const float a = dot(d, d);
    const float r_sq = radius * radius;
    if (a <= 1e-10f) {
        if (length_sq(f) <= r_sq) {
            out_t = 0.0f;
            return true;
        }
        return false;
    }
    const float b = 2.0f * dot(f, d);
    const float c = dot(f, f) - r_sq;
    if (c <= 0.0f) {
        out_t = 0.0f;
        return true;
    }
    const float disc = b * b - 4.0f * a * c;
    if (disc < 0.0f) {
        return false;
    }
    const float sqrt_disc = std::sqrt(disc);
    const float t = (-b - sqrt_disc) / (2.0f * a);
    if (t >= 0.0f && t <= 1.0f) {
        out_t = t;
        return true;
    }
    return false;
}

}  // namespace ashline
