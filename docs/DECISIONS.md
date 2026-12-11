# Architecture and Design Decision Log

This log records accepted decisions. Update it whenever a material design or technical decision changes.

## D-001 — Offline-first single-player
- **Status:** Accepted baseline
- **Decision:** Core gameplay, progression, and saving work without internet.
- **Reason:** Reliability, simpler initial architecture, no multiplayer server dependency.
- **Consequences:** Local saves are not tamper-proof; cloud sync is deferred.

## D-002 — Original post-apocalyptic identity
- **Status:** Accepted baseline
- **Decision:** Use broad tactical-stealth genre inspiration, but create original setting, characters, assets, maps, audio, names, and UI.
- **Reason:** Distinct product identity and IP risk reduction.

## D-003 — Godot 4 with C++ GDExtension
- **Status:** Accepted, exact versions pending
- **Decision:** C++ handles performance-sensitive simulation; GDScript handles UI/orchestration; Kotlin/Java handles Android platform services.
- **Reason:** Balance performance and iteration speed.
- **Open item:** Pin exact Godot, godot-cpp, SDK/NDK, JDK, and build versions.

## D-004 — Compatibility Renderer
- **Status:** Provisional pending device validation
- **Decision:** Start with Compatibility Renderer.
- **Reason:** Target broad mobile support.
- **Risk:** Actual OpenGL ES requirements depend on pinned Godot version/device. Validate before locking support claims.

## D-005 — Fixed-step simulation
- **Status:** Accepted baseline
- **Decision:** 60 Hz simulation target with independent rendering and safe frame-delta handling.
- **Reason:** Consistent movement/combat and testability.

## D-006 — Dual joystick plus explicit fire controls
- **Status:** Accepted baseline
- **Decision:** Left joystick moves, right joystick aims; explicit fire, reload, ability, and interact controls. Optional aim-assist/auto-fire is a setting.
- **Reason:** More controllable mobile combat and clearer player agency.

## D-007 — DDA grid visibility
- **Status:** Accepted baseline
- **Decision:** Grid DDA provides LOS/occlusion queries; FoV polygon is presentation derived from the same visibility rules.
- **Reason:** Gameplay and visual consistency.

## D-008 — Bounded entity pools
- **Status:** Accepted baseline
- **Decision:** Initial stress ceilings: 16 bots and 256 projectiles; pool overflow is explicit and safe.
- **Reason:** Predictable memory and profiling.
- **Caveat:** These are targets to validate, not proven device limits.

## D-009 — MultiMesh for repeated visuals only
- **Status:** Accepted baseline
- **Decision:** MultiMesh batches compatible rendering; simulation and collision remain separate.
- **Reason:** Avoid confusing draw-call batching with gameplay optimization.

## D-010 — AI perception fairness
- **Status:** Accepted baseline
- **Decision:** Bots use FoV/LOS, sound events, and expiring memory. Difficulty does not grant hidden player coordinates.
- **Reason:** Fair and legible stealth gameplay.

## D-011 — JSON save for initial implementation
- **Status:** Accepted baseline
- **Decision:** Versioned JSON with validation, backup, atomic replacement, and migration interface.
- **Reason:** Inspectability and low development complexity.
- **Future:** Replace/augment codec only if profiling demonstrates a need.

## D-012 — Optional advertising
- **Status:** Accepted baseline
- **Decision:** Rewarded ads are user-initiated; interstitials are limited and post-match only. Offline play and normal rewards are unaffected.
- **Reason:** Monetization must not gate the core game.

## D-013 — One authored map first
- **Status:** Accepted baseline
- **Decision:** Build one compact manually authored map, with seeded variation for eligible loot/spawns/decor.
- **Reason:** Validate gameplay before content expansion.

## D-014 — Manual-fire semantics and aim-assist/auto-fire defaults
- **Status:** Accepted baseline
- **Decision:** Pressing fire discharges the weapon along facing ± spread even without an active target inside the reticle (allowing suppression, bush checks, and noise baiting). Optional aim-assist (default ON, 8° snap strictly on visible hostiles) and auto-fire (default OFF, 5° clear-LOS trigger strictly on visible hostiles) are configurable settings.
- **Reason:** Preserves tactical agency while supporting mobile accessibility.

## D-015 — Auto-pickup consumables vs interact-to-swap weapons
- **Status:** Accepted baseline
- **Decision:** Ammo (matching an owned weapon family with reserve space), medkits, armor plates, and coins auto-pickup on overlap. Weapons on the ground require explicit Interact (`E` / Interact button) to swap into the active slot and drop the replaced weapon with its remaining ammo.
- **Reason:** Prevents accidental weapon swaps mid-firefight while keeping looting fast.

## D-016 — Low cover and bush concealment rules
- **Status:** Accepted baseline
- **Decision:** Low cover (`c` crate, `s` sandbag) blocks movement and projectiles but NOT line of sight. Bushes (`b`) do not block movement or bullets, and conceal actors from distant observers unless within `bush_reveal_distance` (96 px) or having fired within `fire_reveal_ms` (1000 ms).
- **Reason:** Provides clear tactical counterplay without opaque renderer-driven stealth.

## D-017 — Reload movement interruption threshold
- **Status:** Accepted baseline
- **Decision:** For weapons with `reload_interrupt_policy == "move"`, reloading is canceled when movement magnitude reaches `>= 0.9` (`reload_interrupt_move_threshold`), allowing slow sneaking/walking while reloading and canceling on full sprint. Firing input during reload does not interrupt reload.
- **Reason:** Balances tactical commitment with mobile thumbstick control.

## D-018 — Armor absorption pool model
- **Status:** Accepted baseline
- **Decision:** Actors have an armor pool capped at `armor_max` (`50.0`). While `armor > 0`, incoming combat damage is split by `armor_absorb` (`50%` absorbed by armor up to remaining armor, remainder applied to HP). Safe-zone damage bypasses armor directly to HP.
- **Reason:** Gives tank/armored heroes durable front-loaded trades while keeping zone pressure lethal.

## D-019 — Grid cell size, noise radius scale, and map dimensions
- **Status:** Accepted baseline
- **Decision:** Fixed grid cell size `32 px`, `noise_radius_scale = 12 px` per noise unit (wall attenuation `0.5`, door attenuation `0.7`, max `3` walls), and initial settlement map `map_ashline_yard` at `72×54` cells (`2304×1728 px`, max uninterrupted sightline `<= 28` cells).
- **Reason:** Matches mobile 720p viewport readability and bounded A* pathfinding budgets.

## D-020 — godot-cpp 10.0.0 (`api_version=4.7`) and llvm-mingw static dev builds
- **Status:** Accepted baseline
- **Decision:** Pin Godot `4.7.2-stable`, `godot-cpp 10.0.0-stable` targeting `api_version=4.7` (`compatibility_minimum="4.7"`), and `llvm-mingw` UCRT `x86_64` with static C++ runtime linking for desktop development; `kMaxFactions = 20` so Battle Royale free-for-all gives each actor (up to 17 total) a unique faction index.
- **Reason:** Reproducible Windows desktop builds without MSVC/extra runtime DLL dependencies, and unified faction matrix across modes.

## D-021 — ThorVG-compatible 2× SVG sprites and QOA compressed WAV audio
- **Status:** Accepted baseline
- **Decision:** Author vector sprites/icons/atlases as clean ThorVG-compatible SVGs at 2× display density (scaled `0.5` on `TileMapLayer` / sprites), synthesize procedural audio to WAV with QOA (`compress/mode=2`) import compression, and use high-res PNG (`1920×1080` / `512×512`) for menu key art and hero portraits.
- **Reason:** Crisp mobile scaling, minimal APK/PCK footprint, zero external asset licensing ambiguity.

## D-022 — NullAdProvider default and strict reward isolation
- **Status:** Accepted baseline
- **Decision:** Desktop and offline builds default to `NullAdProvider`; Android wraps optional `AshlineAds` behind `AdProvider`. Normal rewards are always computed and saved before any ad prompt, and rewarded bonuses require consent, daily cap check, idempotent match token, and verified `reward_earned` callback.
- **Reason:** Guarantees 100% offline playability and prevents ad failures from blocking progression.

## Open decisions

- Exact working title and final IP/brand review.
- Exact Godot/godot-cpp/toolchain versions.
- Minimum Android version and actual minimum test device.
- Final hero/weapon numeric balance.
- Final map dimensions and movement speed.
- Final zone schedule.
- Economy costs/reward values.
- Ad provider and consent implementation.
