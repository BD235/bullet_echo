# Technical Design Document (TDD)
## Godot 4 + C++ GDExtension + Android

- **Document status:** Draft v0.1
- **Architecture principle:** data-oriented simulation core, Godot for presentation/input/scene orchestration.
- **Performance target:** 60 FPS on agreed target devices; fallback mode is allowed and must be tested.
- **Important:** pin exact Godot, godot-cpp, Android SDK/NDK, JDK, and build-tool versions in the repository before implementation. Do not use unpinned `latest` dependencies.

---

## 1. Technology Stack

| Layer | Technology | Responsibility |
|---|---|---|
| Engine | Godot 4.x stable, pinned | Scene, input, rendering, audio, export |
| Renderer | Compatibility, subject to device validation | Broad mobile compatibility |
| Native gameplay | C++ via godot-cpp GDExtension | Simulation, AI, collision, FoV, projectiles |
| UI/orchestration | GDScript | Menus, HUD, scene flow, settings |
| Android bridge | Kotlin/Java plugin | Ads, consent, connectivity status if needed |
| Build | SCons + C++ toolchain + Android SDK/NDK | Native library and Android package |
| Tests | GUT or project test harness + C++ tests | Unit/integration/regression |
| Version control | Git | Source and decision history |

Do not assume Compatibility Renderer guarantees OpenGL ES 3.0 on every device/engine version. Verify the exact renderer requirements for the pinned Godot version and test actual target devices.

## 2. Architecture Overview

### 2.1 Layers

1. **Presentation layer:** Godot scenes, sprites, UI, audio, camera.
2. **Adapter layer:** GDScript-to-C++ calls and engine-facing nodes.
3. **Simulation layer:** fixed-step C++ systems using plain data structures.
4. **Content/data layer:** weapon, hero, map, AI, zone, and economy definitions.
5. **Persistence layer:** versioned local save interface.
6. **Platform services:** Android ads/consent/connectivity behind interfaces.

### 2.2 Ownership rules

- C++ simulation owns authoritative runtime state for combat entities.
- Godot nodes present state and collect input; they do not duplicate combat truth.
- GDScript owns UI and scene transitions.
- Worker threads operate on copied or independently owned plain data, not arbitrary SceneTree objects.
- Platform plugins never own gameplay progression decisions.

### 2.3 Suggested directory layout

```text
project/
├── project.godot
├── README.md
├── docs/
├── addons/
│   └── android_services/
├── assets/
│   ├── sprites/
│   ├── maps/
│   ├── audio/
│   ├── fonts/
│   └── ui/
├── scenes/
│   ├── boot/
│   ├── menus/
│   ├── match/
│   ├── actors/
│   └── ui/
├── scripts/
│   ├── app/
│   ├── ui/
│   ├── adapters/
│   └── platform/
├── src/
│   ├── register_types.cpp
│   ├── core/
│   ├── entities/
│   ├── systems/
│   ├── ai/
│   ├── data/
│   └── persistence/
├── tests/
│   ├── unit/
│   ├── integration/
│   └── performance/
└── native/
    └── godot-cpp/
```

Keep generated build artifacts outside source-controlled directories.

---

## 3. Scene and Node Structure

Suggested scene hierarchy; node names are stable interfaces and should not be renamed casually.

```text
Boot (Node)
└── App (Node)
    ├── SceneRouter (Node)
    ├── PlatformServices (Node)
    ├── SaveService (Node)
    └── UIOverlay (CanvasLayer)

MainMenu (Control)
├── Background
├── Navigation
├── ModePanel
├── HeroPanel
└── SettingsPanel

Match (Node2D)
├── World (Node2D)
│   ├── MapRoot (Node2D)
│   │   ├── Ground (TileMapLayer or authored map nodes)
│   │   ├── CollisionRoot (StaticBody2D nodes or custom grid)
│   │   ├── Props
│   │   ├── Loot
│   │   └── SpawnPoints
│   ├── ActorPresentation (Node2D)
│   │   ├── PlayerView
│   │   └── BotViews
│   ├── ProjectileRenderer (MultiMeshInstance2D)
│   ├── EffectRenderer (MultiMeshInstance2D or pooled nodes)
│   ├── FoVRenderer (Node2D)
│   │   └── PlayerFoVPolygon (Polygon2D)
│   ├── ZoneRenderer (Node2D)
│   └── Camera2D
├── SimulationBridge (Node)
├── MatchController (Node)
└── HUD (CanvasLayer)
    ├── StatusPanel
    ├── WeaponPanel
    ├── SoundIndicators
    ├── ZonePanel
    ├── LeftJoystick
    ├── RightJoystick
    ├── FireButton
    ├── ReloadButton
    ├── AbilityButton
    ├── InteractButton
    └── PauseButton
```

The hierarchy is a proposal, not a mandate to create one Node per simulated entity. Bot and projectile views should be pooled or batch-rendered.

---

## 4. C++ Module Responsibilities

| Module | Responsibility |
|---|---|
| `SimulationWorld` | Fixed-step coordinator and entity storage |
| `EntityRegistry` | Stable entity IDs and lifecycle |
| `MovementSystem` | Player/bot movement and collision resolution |
| `GridWorld` | Navigation, occlusion, material and sound-cost queries |
| `VisibilitySystem` | FoV, range, LOS, visible target list |
| `SoundSystem` | Emit, attenuate, query sound events |
| `WeaponSystem` | Fire timing, reload, ammo, recoil/spread |
| `ProjectileSystem` | Projectile pool, movement, hit detection |
| `DamageSystem` | Damage, armor, death transitions |
| `AISystem` | State machine and decision scheduling |
| `PathfindingSystem` | A* or grid path search |
| `ZoneSystem` | Phase timing and outside-zone damage |
| `LootSystem` | Spawn, pickup, inventory |
| `MatchRules` | Mode-specific win/loss and scoring |
| `SaveCodec` | Serialize/validate versioned progression |
| `PerformanceCounters` | Frame/system timings and entity counts |

Each module should have a narrow API and unit tests for mathematical logic.

---

## 5. Simulation and Timing

### 5.1 Fixed timestep

- Target simulation tick: 60 Hz (`dt ≈ 16.667 ms`).
- Rendering is independent of simulation.
- Accumulate frame delta and run zero or more fixed simulation steps.
- Clamp extreme accumulated delta to prevent a spiral of death.
- On severe frame drops, record diagnostics; do not silently skip critical combat state.
- All timers use simulation time or monotonic time consistently.

### 5.2 Suggested update order

1. Read and normalize input.
2. Update player intent.
3. Update AI perception/decisions due this tick.
4. Apply movement intents.
5. Resolve movement/world collision.
6. Update weapon timers and fire requests.
7. Advance projectiles.
8. Resolve hits and damage.
9. Emit sound events.
10. Update zone and match rules.
11. Publish presentation snapshot.
12. Update performance counters.

The exact order must be covered by tests to avoid one-frame inconsistencies.

### 5.3 Time-slicing

Initial schedules:
- Player movement/combat: every simulation tick.
- Projectile simulation: every tick.
- AI decision: 5–10 Hz depending on difficulty and workload.
- AI perception: 5–10 Hz, staggered across bots.
- Pathfinding: on demand, budgeted per tick.
- HUD: on state changes or a lower-frequency refresh.

These are starting budgets. Profile before increasing complexity.

---

## 6. Memory and Entity Capacity

### 6.1 Initial capacities

| Entity/system | Initial capacity |
|---|---:|
| Human player | 1 |
| Bots | 16 max |
| Projectiles | 256 active |
| Sound events | 128 ring-buffer entries |
| Loot entities | 64 |
| Visual effects | 128 pooled |
| Path requests | 16 queued |

Capacity overflow behavior must be explicit:
- Projectiles: reject new projectile or recycle only expired/lowest-priority cosmetic projectile; never silently overwrite an active gameplay projectile.
- Sound events: oldest expired event is overwritten; active event handling must be safe.
- Loot: spawn fails gracefully and logs diagnostic.
- Path requests: defer lower-priority request.

### 6.2 Allocation rules

- No uncontrolled heap allocation in hot per-tick loops.
- Preallocate bounded arrays/pools during match initialization.
- `std::vector` is acceptable if capacity is reserved and no growth occurs during hot simulation.
- Avoid repeated creation/destruction of Godot Nodes during matches.
- Avoid per-frame temporary strings, arrays, dictionaries, and RefCounted allocations.
- Measure allocations using profiling/build instrumentation where possible.

Do not claim absolute “zero allocation” until instrumentation proves it.

---

## 7. Rendering and Projectile Batching

### 7.1 MultiMesh

- Use `MultiMeshInstance2D` for compatible repeated projectile visuals.
- Maintain simulation data separately from render instance data.
- Update transforms for active instances only where supported by the chosen API.
- Group by texture/material; one MultiMesh does not guarantee one draw call if materials/textures differ.
- Benchmark upload cost and draw calls on target hardware.

### 7.2 Collision

MultiMesh only batches rendering; it does not perform projectile simulation or collision.

MVP collision:
- Grid broad phase for static walls.
- Spatial hash/grid for dynamic actors if needed.
- Segment/circle or swept collision to avoid fast projectiles tunneling.
- Stable collision ordering for deterministic results.

### 7.3 Overdraw and effects

- Prefer baked/static shadows.
- Limit full-screen transparent overlays.
- Avoid many overlapping translucent particles.
- Use atlas padding and texture import settings appropriate to the chosen renderer.
- Profile GPU time separately from CPU time.

---

## 8. FoV, DDA, and Visibility

### 8.1 Grid representation

Each grid cell stores flags/costs such as:
- blocks movement,
- blocks vision,
- attenuates sound,
- material ID,
- optional cover height/type.

DDA traverses grid cells along a ray and stops at the first vision-blocking cell or maximum range.

### 8.2 FoV sampling

- Define FoV angle and max range per actor.
- Cast a configurable number of rays across the cone.
- Add boundary rays and rays around obstacle corners to reduce visual gaps.
- Use a single visibility result source for targeting and rendering.
- Cache/recompute only when actor position, facing, or relevant map state changes beyond configured thresholds.
- Do not update all bots’ FoV at 60 Hz unless profiling demonstrates it is affordable.

### 8.3 Correctness requirements

- No target is visible through a solid wall.
- A target exactly on FoV boundary follows a documented inclusive/exclusive rule.
- A target beyond range is not visible.
- Door state changes update occlusion.
- Rendered cone and gameplay visibility do not materially disagree.

---

## 9. AI and Threading

### 9.1 State machine

Implement explicit states from GDD. Each transition has:
- source state,
- condition,
- destination state,
- enter action,
- exit action,
- cooldown/debounce if needed.

### 9.2 Thread safety

- Main thread owns Godot SceneTree and rendering-facing objects.
- Worker threads receive immutable/copy snapshots or own plain simulation data.
- Workers return results through a thread-safe queue.
- Main thread applies results at a controlled simulation boundary.
- Never access arbitrary Node, Resource, RenderingServer, or PhysicsServer objects from workers unless the relevant Godot API explicitly documents that operation as thread-safe.
- Pathfinding may run on workers only if input data is safely copied/versioned.
- Discard stale path results when the map/actor request version has changed.

### 9.3 Pathfinding

- MVP: grid A* with bounded map size.
- Cache paths until blocked or goal changes materially.
- Use path request budgets.
- Avoid recalculating every bot path every tick.
- Add path smoothing only after correctness is stable.

---

## 10. Android and Platform Integration

### 10.1 Build dependencies

Pin and document:
- Godot exact stable version.
- Matching `godot-cpp` branch/commit.
- SCons version.
- C++ compiler/toolchain.
- Android SDK platform/build tools.
- Android NDK version.
- JDK version.
- Export template version.
- Gradle/plugin versions.

Version mismatch is a release blocker.

### 10.2 GDExtension

- Build shared native library for `arm64-v8a`.
- Include correct `.gdextension` configuration.
- Keep registration entry points minimal.
- Avoid exposing large internal C++ structures directly to GDScript.
- Expose stable methods for input, match start/stop, snapshots, and events.

### 10.3 Android plugin

Kotlin/Java plugin provides a narrow platform API:
- initialize ad SDK,
- request consent,
- report ad availability,
- show user-requested rewarded ad,
- report reward callback,
- optionally report connectivity status.

Gameplay must not directly depend on AdMob/Unity Ads classes. Use an interface such as `IAdProvider`.

### 10.4 Offline behavior

- No network required for boot, menus, match, progression, or save/load.
- Network status is advisory; do not block startup while checking it.
- Ad SDK initialization is asynchronous and non-blocking.
- On no network, SDK failure, no-fill, or consent denial: disable ad placement and continue normally.
- Reward is granted only after verified successful rewarded-ad callback from provider; never grant merely because the show request was made.
- Normal match rewards are saved before optional ad flow.

---

## 11. Save/Load Integration

- Persistence is handled by a dedicated service.
- Save writes occur at safe checkpoints: after match result, purchase, unlock, settings change.
- Write to temporary file, flush/close, then atomically replace primary save where supported.
- Keep a previous known-good backup.
- Validate version, required fields, ranges, and IDs on load.
- Unknown optional fields may be ignored; unknown required schema version must trigger safe recovery/migration.
- Never serialize transient pointers, Node paths as identity, or raw C++ memory layouts.

See `DATA_SCHEMA.md`.

---

## 12. Performance Budgets and Measurement

### 12.1 Targets

- Target: 60 FPS.
- Frame budget: 16.67 ms.
- Report p50, p95, p99 frame time and 1% low FPS.
- 95th percentile frame time target: ≤16.67 ms on the agreed target device in the defined stress scene.
- No sustained thermal collapse during a 20-minute test; record device temperature/throttling indicators where available.
- Fallback: 30 FPS cap or reduced effects on devices unable to sustain target.

### 12.2 Stress scenario

- 1 player + 15 bots.
- 256 active projectiles (stress ceiling, not expected average).
- Maximum configured sound events and pooled effects.
- All bots in perception/decision workload.
- FoV and collision active.
- Full HUD and audio active.

### 12.3 Required metrics

- Frame time p50/p95/p99.
- Main thread time.
- Physics/simulation time.
- AI time.
- Pathfinding time.
- Rendering/GPU time where available.
- RAM and native memory.
- Draw calls and visible instances.
- Battery/thermal behavior.
- Crash and ANR rate during soak tests.

Do not use editor FPS as release evidence. Test release builds on physical Android devices.

---

## 13. Error Handling and Diagnostics

- Log errors with subsystem, match seed, entity ID, and relevant state.
- Avoid logging every tick in release builds.
- Include a debug overlay for FPS/frame time/entity counts/system timings.
- Include reproducible random seed in bug reports.
- Gracefully handle pool exhaustion, invalid data IDs, missing assets, and save corruption.
- Critical invariant failures should stop the match safely rather than corrupt persistent progression.

---

## 14. Coding Standards

- C++ standard: select and pin a version supported by the chosen Godot toolchain; recommended C++17 unless dependency constraints require otherwise.
- Use clear ownership and RAII for non-engine resources.
- No raw owning pointers without a documented reason.
- Use stable IDs/enums for gameplay data.
- Keep simulation functions small and testable.
- Separate simulation math from Godot API wrappers.
- No gameplay constants duplicated across modules.
- Every public C++ interface has a documented contract.
- Every new system includes tests and profiling notes.
- Update `DECISIONS.md` when architecture or performance targets change.

---

## 15. Technical Definition of Done

A technical task is complete only when:
1. Code compiles for the pinned editor/native target.
2. Android build succeeds if the task affects Android/native integration.
3. Unit/integration tests pass.
4. No known regression in existing core systems.
5. Performance impact is measured for hot-path changes.
6. Documentation and data schema are updated.
7. The task is reproducible from a clean checkout/build environment.
