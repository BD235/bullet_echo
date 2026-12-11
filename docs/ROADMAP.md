# Development Roadmap
## Milestones, micro-tasks, dependencies, and acceptance criteria

- **Document status:** Draft v0.1
- **Planning rule:** a milestone is complete only when its acceptance criteria pass on a reproducible build.
- **Do not start all phases in parallel.** Keep the project playable and testable at each milestone.

---

## Phase 0 — Pre-production and technical validation

### Goal
Finalize the game rules, pin the toolchain, and prove the highest-risk technical assumptions before large-scale implementation.

### Tasks
- [ ] Create Git repository and baseline folder structure.
- [ ] Pin Godot stable version and matching `godot-cpp` commit.
- [ ] Pin SCons, compiler, Android SDK/NDK, JDK, export templates.
- [ ] Create a minimal C++ GDExtension class and register it.
- [ ] Build and launch a minimal Android arm64 test app.
- [ ] Verify Compatibility Renderer on representative devices.
- [ ] Create one test scene with a player marker and static walls.
- [ ] Prototype DDA ray traversal and FoV polygon generation.
- [ ] Create a basic performance overlay.
- [ ] Confirm documentation baseline and decision process.

### Deliverables
- Reproducible desktop and Android build.
- Toolchain version manifest.
- Minimal GDExtension proof.
- FoV prototype.
- Initial device test matrix.

### Acceptance criteria
- Clean checkout can build using documented steps.
- Android app launches on at least one physical ARM64 device.
- C++ extension loads without errors.
- FoV does not reveal targets through solid test walls.
- Frame-time data can be captured.

---

## Phase 1 — Core movement and visibility prototype

### Goal
Prove the primary control and visibility experience.

### Tasks
- [ ] Implement player runtime data.
- [ ] Implement fixed-step simulation coordinator.
- [ ] Implement movement input adapter.
- [ ] Implement left joystick.
- [ ] Implement right aim joystick.
- [ ] Implement independent movement and aiming.
- [ ] Implement camera follow and safe-area-aware HUD.
- [ ] Implement grid collision for walls.
- [ ] Implement grid cell flags for movement and vision.
- [ ] Implement DDA ray traversal.
- [ ] Implement FoV sampling and polygon output.
- [ ] Implement target visibility query.
- [ ] Add 16:9, 20:9, and 21:9 layout tests.
- [ ] Build and test on physical Android device.

### Deliverables
- One controllable character.
- One test arena.
- Working FoV/LOS.
- Debug overlay for position, facing, ray count, and frame time.

### Acceptance criteria
- Movement and aim are independent.
- Player cannot move through solid walls.
- Solid walls block FoV.
- FoV visualization and gameplay visibility agree.
- No critical input or orientation bug on tested aspect ratios.
- Performance baseline is recorded.

---

## Phase 2 — Combat foundation

### Goal
Deliver a complete, testable combat loop with one weapon.

### Tasks
- [ ] Implement weapon data definition.
- [ ] Implement fire input.
- [ ] Implement fire interval/cooldown.
- [ ] Implement magazine and reserve ammunition.
- [ ] Implement reload state.
- [ ] Implement projectile pool.
- [ ] Implement projectile movement.
- [ ] Implement swept collision/anti-tunneling.
- [ ] Implement wall and actor hit detection.
- [ ] Implement damage and death.
- [ ] Implement hit feedback and HUD updates.
- [ ] Implement optional aim-assist/auto-fire behind a setting.
- [ ] Add deterministic combat unit tests.

### Deliverables
- One weapon playable against a target dummy.
- Ammo/reload HUD.
- Damage and death flow.
- Combat tests.

### Acceptance criteria
- Shots cannot pass through solid walls.
- Reload cannot create ammunition.
- Fire interval is enforced.
- Projectile pool overflow is safe.
- Damage is applied once per valid hit.
- Combat behavior is reproducible from test inputs.

---

## Phase 3 — Sound and AI MVP

### Goal
Make opponents perceive and react to the world fairly.

### Tasks
- [ ] Implement sound event ring buffer.
- [ ] Emit footstep, reload, and weapon-fire events.
- [ ] Implement distance and wall attenuation.
- [ ] Implement AI perception using FoV/LOS.
- [ ] Implement AI hearing.
- [ ] Implement state machine: Idle, Patrol, InvestigateSound, Search, Engage, Retreat, Dead.
- [ ] Implement last-known-position memory with decay.
- [ ] Implement grid A* pathfinding.
- [ ] Add time-sliced decision scheduling.
- [ ] Add bot difficulty profiles.
- [ ] Add faction relationship matrix.
- [ ] Stress test 15 bots.
- [ ] Add AI state visualization for debug builds.

### Deliverables
- Bots patrol, hear, investigate, see, engage, and lose the player.
- AI debug panel.
- AI unit/integration tests.

### Acceptance criteria
- Bots do not know hidden player coordinates without perception.
- Sound clues are approximate and attenuated.
- Bots can lose the player after LOS breaks.
- Path requests do not block the main thread for unacceptable durations.
- 15 bots run in the defined stress scene within measured budget.

---

## Phase 4 — Arena, loot, and match rules

### Goal
Create one complete playable arena and a complete Battle Royale match.

### Tasks
- [ ] Author first compact map.
- [ ] Add navigation and spawn points.
- [ ] Add walls, doors, cover, vegetation, and loot containers.
- [ ] Add loot spawn tables with deterministic seed.
- [ ] Add weapon and ammo pickups.
- [ ] Implement Battle Royale rules.
- [ ] Implement safe-zone phases.
- [ ] Implement outside-zone damage.
- [ ] Implement victory/defeat.
- [ ] Implement result summary.
- [ ] Add match restart and return-to-menu flow.

### Deliverables
- Complete Battle Royale match against 15 bots.
- One arena.
- Loot and zone systems.

### Acceptance criteria
- A match can start, progress, and end without manual debug intervention.
- Win/loss conditions are correct.
- Zone damage uses elapsed simulation time.
- No spawn point places actors inside blocked geometry.
- Match seed reproduces spawn/loot variation.

---

## Phase 5 — Heroes, weapons, and additional modes

### Goal
Expand content without destabilizing core simulation.

### Tasks
- [ ] Finalize five hero definitions.
- [ ] Implement hero abilities and cooldowns.
- [ ] Add five weapon families and tune initial stats.
- [ ] Add weapon switching and alternate loadout.
- [ ] Implement Survival wave manager.
- [ ] Implement Mission objective framework.
- [ ] Add faction/ally behavior as configured.
- [ ] Add balance telemetry and match summaries.

### Deliverables
- Five hero archetypes.
- Five weapon families.
- Survival and Mission playable prototypes.

### Acceptance criteria
- Every hero ability has duration/cooldown and test coverage.
- Weapon stats are data-driven.
- No hero or weapon is unusable due to a critical balance defect.
- Each mode has clear win/loss and result rules.

---

## Phase 6 — UI, progression, and persistence

### Goal
Deliver a complete offline player journey.

### Tasks
- [ ] Implement splash and main menu.
- [ ] Implement mode selection.
- [ ] Implement hero/loadout selection.
- [ ] Implement upgrade/collection UI.
- [ ] Implement settings and control customization.
- [ ] Implement coin reward calculation.
- [ ] Implement purchase/unlock validation.
- [ ] Implement versioned save codec.
- [ ] Implement backup and recovery.
- [ ] Implement save migrations and fixture tests.
- [ ] Test airplane mode and cold start.

### Deliverables
- Complete offline menu-to-match-to-reward-to-upgrade loop.
- Versioned local save.
- Recovery flow.

### Acceptance criteria
- All core game modes can be launched offline.
- Progress persists across app restarts.
- Corrupt primary save can recover from backup.
- Invalid purchase/unlock cannot spend coins incorrectly.
- Old schema fixtures migrate correctly.

---

## Phase 7 — Art, audio, and polish

### Goal
Replace prototype presentation with coherent original game assets.

### Tasks
- [ ] Finalize art guide and asset naming rules.
- [ ] Produce original player/bot sprites.
- [ ] Produce weapon and prop sprites.
- [ ] Produce map tiles and environment atlas.
- [ ] Implement character animation states.
- [ ] Add sound effects and audio buses.
- [ ] Add sound ripple and visibility effects.
- [ ] Add hit, muzzle, reload, and death effects.
- [ ] Add localization-ready UI strings.
- [ ] Review readability at actual mobile resolution.

### Deliverables
- Coherent visual/audio vertical slice.
- Asset inventory and import settings.

### Acceptance criteria
- Critical gameplay elements are readable at 720p logical resolution.
- No missing assets or texture bleeding.
- Audio levels are balanced and user settings persist.
- All visual/audio assets are original or properly licensed.

---

## Phase 8 — Optimization, QA, and Android release

### Goal
Prove stability, performance, privacy, and release readiness.

### Tasks
- [ ] Build release APK/AAB for arm64-v8a.
- [ ] Run 20-minute stress/soak tests.
- [ ] Profile CPU, GPU, memory, draw calls, and frame time.
- [ ] Test 60 FPS target and 30 FPS fallback.
- [ ] Test low-memory and app-resume behavior.
- [ ] Test save corruption/recovery.
- [ ] Test airplane mode and intermittent connectivity.
- [ ] Integrate selected ad provider behind interface.
- [ ] Implement consent/privacy flow.
- [ ] Test rewarded-ad success, failure, no-fill, and cancellation.
- [ ] Verify normal rewards are independent of ads.
- [ ] Review permissions, privacy disclosures, and store requirements.
- [ ] Fix all blocker/critical defects.
- [ ] Create release notes and build manifest.

### Deliverables
- Release candidate.
- QA report.
- Performance report.
- Store-ready package and documentation.

### Acceptance criteria
- No blocker/critical bugs remain.
- Offline gameplay and progression work without network.
- Ads never block gameplay or normal rewards.
- Rewarded bonus is granted only after successful provider callback.
- Target-device performance report meets agreed thresholds or documents fallback.
- Clean build is reproducible from the pinned toolchain.

---

## 9. Cross-Phase Rules

- Every task must identify dependencies, changed files, test cases, and acceptance criteria.
- Keep the game runnable after every milestone.
- Do not add a new feature to a phase without recording its scope and impact.
- Do not optimize based only on assumptions; profile first.
- Update GDD/TDD/DATA_SCHEMA when behavior or architecture changes.
- Record material changes in `DECISIONS.md`.
- A task is not complete because code was generated; it is complete when tests and acceptance criteria pass.

## 10. Risk Register

| Risk | Impact | Mitigation |
|---|---|---|
| GDExtension/toolchain mismatch | Build failure | Pin versions and validate in Phase 0 |
| Renderer unsupported on target | Startup/render failure | Test actual devices early |
| FoV ray count too high | CPU cost | Grid DDA, staggered updates, profiling |
| AI pathfinding spikes | Frame-time spikes | Request budgets, caching, time-slicing |
| Thread safety mistakes | Crashes/data races | Plain-data worker boundary |
| MultiMesh mistaken for collision optimization | CPU bottleneck | Separate simulation and rendering |
| Save corruption | Progress loss | Atomic writes, backup, migration tests |
| Offline/ads coupling | Gameplay blocked | Provider abstraction and offline fallback |
| Feature creep | Schedule expansion | MVP gate and decision log |
| Content imbalance | Poor retention | Telemetry and controlled playtests |

## 11. Milestone Status Template

For each task record:
- Status: Not started / In progress / Blocked / Done
- Owner:
- Dependencies:
- Files changed:
- Tests run:
- Results:
- Performance impact:
- Known issues:
- Documentation updated:
