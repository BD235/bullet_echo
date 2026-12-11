# Ashline — Post-Apocalyptic Tactical Arena (Godot 4.7.2 + C++ GDExtension)

Offline-first, 2D top-down tactical stealth shooter built for **Godot 4.7.2-stable** with a data-oriented **C++17 GDExtension** simulation core (`godot-cpp 10.0.0-stable`), GDScript UI/orchestration, ThorVG SVG sprites, procedural QOA audio, and illustrated menu/hero art.

## Quick Start (Open & Play in Godot 4.7.2)

Prebuilt Windows `x86_64` GDExtension libraries (`template_debug` and `template_release`) are already included under `game/bin/windows/`.

1. Open **Godot 4.7.2-stable**.
2. Import `game/project.godot`.
3. Press **F5** to launch (`Boot` -> `MainMenu` -> `Match`).

## Controls (Desktop & Touch)

- **Move:** `WASD` / Arrow keys (hold `Shift` to sneak quietly) or Left floating joystick on touchscreens
- **Aim:** Mouse cursor or Right floating joystick on touchscreens
- **Fire:** `Left Mouse Button` / `Space` or Fire button
- **Reload:** `R`
- **Hero Ability:** `Q`
- **Interact (Doors / Loot Crates / Weapon Swap / Mission Relay & Cache):** `E`
- **Swap Weapon:** `Tab`
- **Pause:** `Esc`
- **Debug Overlay (debug builds):** `F3`

## Project Structure

- `src/` — Pure C++17 fixed-step (60 Hz) simulation (`core/`, `systems/`, `ai/`) and `godot-cpp` bridge (`bridge/AshlineSimulation`)
- `tests_native/` — Standalone C++ unit, determinism, and stress tests
- `game/` — Godot 4.7.2 project (`data/`, `assets/`, `scenes/`, `scripts/`, `tests/`, `bin/`)
- `tools/` — Toolchain installer, native build script, procedural WAV generator, and test runner
- `docs/` — GDD, TDD, Data Schema, Protocol, Build Guide, Asset Analysis, Test Report, and Decision Log

## Rebuild & Run Automated Tests (Windows)

```powershell
# Rebuild C++ unit tests and Windows debug/release GDExtension DLLs
powershell -NoProfile -ExecutionPolicy Bypass -File tools\build_native.ps1

# Run C++ native tests + Godot GDScript test suite + desktop stress benchmark
powershell -NoProfile -ExecutionPolicy Bypass -File tools\run_tests.ps1
```

For Android (`arm64-v8a`) build instructions and pinned dependencies, see [`docs/BUILD.md`](docs/BUILD.md).
