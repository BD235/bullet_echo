#pragma once

#include <cstdint>

namespace ashline {

constexpr uint32_t kProtocolVersion = 1;

constexpr uint32_t kTickRate = 60;
constexpr float kFixedDt = 1.0f / 60.0f;
constexpr float kFixedDtMs = 1000.0f / 60.0f;
constexpr float kMaxFrameDelta = 0.25f;
constexpr uint32_t kMaxStepsPerCall = 8;

constexpr uint32_t kMaxActors = 17;         // 1 player + 16 bots
constexpr uint32_t kMaxBots = 16;
constexpr uint32_t kMaxProjectiles = 256;
constexpr uint32_t kMaxSounds = 128;        // ring buffer capacity
constexpr uint32_t kMaxLoot = 64;
constexpr uint32_t kMaxPathRequests = 16;
constexpr uint32_t kMaxPathNodes = 96;
constexpr uint32_t kMaxFovRays = 512;
constexpr uint32_t kMaxFovPolygonVerts = 520;
constexpr uint32_t kMaxEvents = 512;
constexpr uint32_t kMaxSoundClues = 8;

constexpr uint32_t kMaxGridW = 128;
constexpr uint32_t kMaxGridH = 128;
constexpr uint32_t kMaxGridCells = kMaxGridW * kMaxGridH;

constexpr uint32_t kMaxDoors = 64;
constexpr uint32_t kMaxDoorCells = 16;
constexpr uint32_t kMaxContainers = 64;
constexpr uint32_t kMaxSpawnPoints = 64;
constexpr uint32_t kMaxLootPoints = 64;
constexpr uint32_t kMaxPatrolNodes = 64;
constexpr uint32_t kMaxObjectives = 16;

constexpr uint32_t kMaxFactions = 20;
constexpr uint32_t kMaxWeapons = 32;
constexpr uint32_t kMaxHeroes = 16;
constexpr uint32_t kMaxAbilities = 16;
constexpr uint32_t kMaxAiProfiles = 8;
constexpr uint32_t kMaxZonePhases = 12;
constexpr uint32_t kMaxWaves = 32;
constexpr uint32_t kMaxLootTableEntries = 64;
constexpr uint32_t kMaxPellets = 12;

constexpr uint32_t kPathMaxExpansions = 2000;
constexpr uint32_t kPathBudgetPerTick = 4;

// Snapshot strides (must match docs/PROTOCOL.md)
constexpr uint32_t kActorStride = 20;
constexpr uint32_t kProjectileStride = 6;
constexpr uint32_t kLootStride = 5;
constexpr uint32_t kSoundClueStride = 4;
constexpr uint32_t kEventStride = 6;

// Player input button bitmask
constexpr uint32_t kBtnFire = 1u << 0;
constexpr uint32_t kBtnReload = 1u << 1;
constexpr uint32_t kBtnAbility = 1u << 2;
constexpr uint32_t kBtnInteract = 1u << 3;
constexpr uint32_t kBtnSwap = 1u << 4;

// Entity ID helpers: bits 0..7 = slot, bits 8..22 = generation (1..32767)
// Always < 2^23 so every ID fits losslessly in IEEE-754 float32.
inline constexpr uint32_t make_entity_id(uint32_t slot, uint16_t generation) {
    const uint32_t g = (generation == 0) ? 1u : (static_cast<uint32_t>(generation) & 0x7FFFu);
    return (g << 8) | (slot & 0xFFu);
}

inline constexpr uint32_t entity_slot(uint32_t id) {
    return id & 0xFFu;
}

inline constexpr uint16_t entity_gen(uint32_t id) {
    return static_cast<uint16_t>((id >> 8) & 0x7FFFu);
}

inline constexpr uint32_t ms_to_ticks(uint32_t ms, uint32_t tick_rate = kTickRate) {
    return (ms == 0) ? 0u : ((ms * tick_rate + 999u) / 1000u);
}

}  // namespace ashline
