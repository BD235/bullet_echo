# Test & Verification Report ("Ashline")

- **Date:** 2026-12-08
- **Engine / Toolchain:** Godot `4.7.2-stable` (Windows x86_64), `godot-cpp 10.0.0-stable` (`api_version=4.7`), `clang++ 23.1.7` (`llvm-mingw 20261202-ucrt-x86_64`), `SCons 4.9.1`.

---

## 1. Automated Test Commands & Exact Results

### 1.1 Native Build & C++ Unit/Determinism Tests
Command:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\build_native.ps1
```
Results:
- `build\native_tests.exe` (**6 / 6 passed**):
  - `MOV-001..003 Movement & Collision` — **PASS**
  - `FOV-001..004 FoV, Doors & Bush` — **PASS**
  - `COM-001..005 & Pool Overflow` — **PASS**
  - `SND-001..003 & AI-001..004` — **PASS**
  - `ZON, A*, Ability & Determinism` — **PASS** (3600-tick identical FNV-1a state hash across independent worlds)
  - `16-Actor Stress (Desktop)` — **PASS** (600 ticks: `total=2.42 ms`, `avg=0.0040 ms/tick`, `max=0.1386 ms`)
- GDExtension DLLs built:
  - `game/bin/windows/libashline.windows.template_debug.x86_64.dll`
  - `game/bin/windows/libashline.windows.template_release.x86_64.dll`
- `llvm-objdump -p` dependency check on both DLLs: imports **only** `KERNEL32.dll` and `api-ms-win-crt-*.dll` (no external `libc++` or `libunwind` DLL required).

### 1.2 Godot Headless Import & GDExtension Verification
Commands:
```powershell
.\.toolchain\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path game --import
.\.toolchain\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path game -s res://tests/verify_extension.gd
```
Results:
- Exit code `0`, zero `SCRIPT ERROR`, `Parse Error`, or `Failed` import messages.
- `AshlineSimulation exists: true`, `Protocol version: 1`, `Actor stride: 20`.

### 1.3 Full Test Runner (`tools/run_tests.ps1`)
Command:
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\run_tests.ps1
```
Results:
- **Native C++ Tests:** `6 / 6 passed`
- **GDScript Test Suite (`tests/run_tests.gd`):** **8 passed, 0 failed**, zero script errors, zero leaked `ObjectDB` instances:
  1. `CONTENT & MAP CONNECTIVITY` — **PASS** (all JSON schemas, `72×54` border sealed, sightlines `maxH=24, maxV=23 <= 28`, flood-fill reachability, plus `36×26` `map_proving_ground` validation)
  2. `SAVE-001..003, MIGRATION & ATOMICITY` — **PASS** (save/reload, corrupt primary recovery from backup, future `schema_version=99` read-only protection, sequential `v1->v2->v3` migration test, atomic temp write, `save_v1_valid.json` fixture)
  3. `ECONOMY, REWARDS & ADS-001..003` — **PASS** (reward caps, invalid purchase rejection without coin loss, `NullAdProvider`, canceled ad = 0 bonus, completed ad = 1x bonus with idempotent token)
  4. `SCENE SMOKE TEST` — **PASS** (all 9 `.tscn` scenes including `character_sandbox.tscn` loaded & instantiated cleanly)
  5. `BRIDGE INTEGRATION (120s, 15 BOTS)` — **PASS** (7200 ticks on `map_ashline_yard`, capacities respected, `hud_state.size() == 37`, all HPs `>= 0`)
  6. `MATCH FLOW (BR / SURVIVAL / MISSION)` — **PASS** (BR fast-forward up to 600s, Survival 60s, Mission 60s)
  7. `DETERMINISM (1800 TICKS HASH)` — **PASS** (identical `get_state_hash()` across two independent bridges)
  8. `CHARACTER RIG 2D & SANDBOX HELPERS` — **PASS** (`CharacterRig2D` 2-bone IK + 6 world-space IK joint queries, `map_proving_ground` `>= 9` spawns, live `debug_apply_player_tuning`, `debug_set_player_hero`, `get_debug_actor_fov_polygon`, `get_debug_active_sounds`, `get_debug_player_metrics`, 4-stage reload mag visibility, Echo Sense aura, downed restore)
- **Desktop Headless Stress Benchmark (`tests/performance/stress_benchmark.gd`):**
  - Scenario: 1 player + 15 bots + 256 active projectiles sustained over 1200 ticks.
  - **NOTE:** *Desktop headless measurement ONLY — NOT physical Android device evidence.*
  - `Sim step ms`: `p50=0.1360 ms`, `p95=1.2310 ms`, `p99=1.5550 ms`, `max_native=1.7829 ms`
  - `Overflows (proj/loot/ev)`: `862 / 0 / 0` (safe pool rejection under forced saturation)

### 1.4 Windowed Visual Verification (OpenGL 3.3)
Command:
```powershell
.\.toolchain\godot\Godot_v4.7.2-stable_win64_console.exe --path game --rendering-driver opengl3 -s res://tests/visual/capture_screens.gd
```
Results:
- Rendered on `OpenGL API 3.3.0 Core Profile Context 26.1.1.251211 - Compatibility - AMD Radeon(TM) Graphics` with **zero** errors or script warnings after fixing `MatchController`/`UILayer` `_ready()` ordering and `PanelContainer` padding.
- Inspected `01_main_menu.png`, `02_collection.png`, `03_match_hud.png`, `04_pause_menu.png`, `05_sandbox_overview.png`, `06_sandbox_closeup_stride.png`, and `07_sandbox_closeup_reload.png` at `1280×720`: verified crisp SVGs, 4-tab live Sandbox Inspector, all visual overlays (`Player FoV`, `Bot FoV + AI states`, `Aim/Spread laser`, `Acoustic Sound Waves`, `Colliders + 2-Bone IK skeleton`, `32px Grid`), 1:1 multi-part articulated `CharacterRig2D` up to `3.4×` HD close-up zoom, FoV visibility polygon, zone ring, directional sound clue chevron, last-known marker, and readable HUD contrast.

---

## 2. Code Audit Findings Fixed
An independent read-only audit of `src/` and `game/scripts/` verified perception fairness, ammo conservation, pool overflow safety, save atomicity, and thread safety, and identified 5 defects that were fixed and re-tested:
1. **Multi-touch button/joystick overlap** (`hud.tscn`, `touch_action_button.gd`, `virtual_joystick.gd`): reordered action buttons ahead of joysticks, added `is_visible_in_tree()` and `get_viewport().set_input_as_handled()`.
2. **Newly dead visible bot fade** (`actor_view.gd`, `match_controller.gd`): tracked `was_visible_alive` so killing-blow hit puff and downed fade play for visible bots without revealing hidden bots.
3. **Optional missing `missions`/`ads` save keys** (`save_codec.gd`, `save_service.gd`): replaced direct `["..."]` access with `.get(..., [])` and switched to `JSON.new()` for clean error handling.
4. **Per-frame redraw guards** (`fov_renderer.gd`, `sound_clue_layer.gd`): skipped redundant `queue_redraw()` when polygon/clues are unchanged and preallocated `_tri_pts`.
5. **Projectile wall/actor tie-break** (`projectile_system.cpp`): `t_actor < best_t` ensures wall wins on exact distance tie.

---

## 3. Explicitly Untested / Deferred Items
The following require physical Android hardware and external SDK credentials not present in this desktop environment:
1. **Android `arm64-v8a` Native Build & APK Export:** Requires NDK `r28b`, SDK 35, OpenJDK 17, and Godot 4.7.2 export templates (see `docs/BUILD.md`).
2. **Physical Android Device Performance & Thermal Soak:** 20-minute stress run, GPU frame time, RAM/VRAM usage, battery/thermal throttling, and 16:9 / 20:9 / 21:9 touchscreen multi-touch ergonomics on actual low/mid-range Android devices.
3. **Live Android Ad Provider SDK (`AshlineAds`):** Currently uses `NullAdProvider` by default; `MockAdProvider` verified reward policy logic (`ADS-001..003`).
