# Asset Analysis & Mobile Implementation Verdict ("Ashline")

- **Target Resolution:** `1280×720` landscape (`canvas_items` / `expand`), `gl_compatibility` renderer
- **Verification Basis:** Measured source & `.godot/imported/` disk sizes + windowed OpenGL 3.3 visual capture (`1280×720`) + `1200`-tick headless stress test. Physical Android GPU/VRAM profiling remains **untested** and must be measured on target hardware before release.

---

## 1. Asset Inventory & Measured Footprints

| Category | Files | Source Size | Imported Size (`.godot/imported/`) | Source / Display Spec | Format & Import Policy |
|---|---:|---:|---:|---|---|
| **Heroes & Actors (SVG)** | 9 | ~28 KB (part of 43 SVGs = 104.3 KB) | `.ctex` (part of 50 `.ctex` = 3320.0 KB) | `96×96` (legs `384×96`, 4 frames); displayed at `0.42–0.45×` scale (~`40 px` diameter) | ThorVG-compatible SVG (no `<filter>`, `<mask>`, `<text>`, `<image>`), lossless `.ctex` |
| **Weapons (SVG)** | 5 | ~11 KB | `.ctex` | `96×32` centered pivot facing `+X`; displayed at `0.42×` | ThorVG SVG, crisp silhouette overlay |
| **Environment Atlas (`tiles_atlas.svg`)** | 1 | included in 104.3 KB | `.ctex` | `512×512` (`8×8` cells of `64×64`); `TileMapLayer` scaled `0.5×` -> `32×32 px` world grid | Single `TileSetAtlasSource` across 4 layers (`Ground`, `Decals`, `Shadows`, `Walls`, `Bushes`) |
| **Loot & FX Atlases + Tracers (SVG)** | 4 | included in 104.3 KB | `.ctex` | `loot_atlas.svg` (`576×64`, 9 cells), `fx_atlas.svg` (`640×64`, 10 cells), `tracer.svg` (`32×8`), `last_known.svg` (`64×64`) | Atlased `Sprite2D` regions + `MultiMeshInstance2D` (`tracer.svg`) |
| **UI Icons, Controls & App Icon (SVG)** | 25 | included in 104.3 KB | `.ctex` | Icons `64×64`, `joystick_base` `192×192`, `joystick_knob` `96×96`, `button_round` `128×128`, `icon.svg` `256×256` | Vector SVG rasterized at crisp 2× UI density |
| **Key Art & Hero Portraits (PNG)** | 6 | `6478.6 KB` (`3514.8 KB` key art + `571.9–615.4 KB` × 5 portraits) | `.ctex` (part of `3320.0 KB` total `.ctex`) | `key_art_menu.png` `1920×1080`, `hero_portrait_*.png` `512×512` | PNG imported with `process/size_limit=1920` (key art) and `512` (portraits), `import_etc2_astc=true` |
| **SFX (WAV -> QOA)** | 25 | ~`1150 KB` raw 16-bit PCM (44.1 kHz mono) | `~101 KB` QOA `.sample` | 0.05s–0.50s procedural tactical SFX | `compress/mode=2` (QOA) |
| **Music & Ambience Loops (WAV -> QOA)** | 3 | ~`2053 KB` raw 16-bit PCM (32 kHz stereo) | `556.5 KB` QOA `.sample` (`151.9` + `202.3` + `202.3 KB`) | 6.0s wind ambience + 2× 8.0s music loops | `compress/mode=2` (QOA), `edit/loop_mode=1` (Forward seamless cross-faded loops) |
| **Typography (TTF)** | 3 | `230.0 KB` + `4.3 KB` `OFL.txt` | `117.4 KB` `.fontdata` | `Chakra Petch` Regular / SemiBold / Bold | SIL OFL 1.1; embedded in `theme_ashline.tres` |

**Total Imported Asset Payload:** `3320.0 KB` textures + `657.7 KB` QOA audio + `117.4 KB` fonts = **~4.09 MB** total `.godot/imported/` assets!

---

## 2. Detailed Implementation & Performance Analysis

### 2.1 Sprites, Atlases, and Batching
- **2× Supersampled SVG Authoring:** Every gameplay sprite and tile is authored at `2×` density (`64 px` tiles displayed at `32 px`, `96 px` bodies displayed at `~40 px`). In the `1280×720` OpenGL 3.3 capture (`03_match_hud.png`), edges on walls, crates, sandbags, hero silhouettes, cyan/orange rings, and HUD icons render razor-sharp with zero aliasing or texture bleeding.
- **Draw-Call Discipline:**
  - `MapRenderer`: 5 `TileMapLayer`s (`Ground`, `Decals`, `Shadows`, `Walls`, `Bushes`) share **one** `512×512` `TileSetAtlasSource` texture (`tiles_atlas.svg`), minimizing texture binds.
  - `ProjectileRenderer`: Uses a single `MultiMeshInstance2D` (`MAX_INSTANCES = 256`, `TRANSFORM_2D`, `tracer.svg`) updating only `visible_instance_count` per frame — batching up to 256 tracers into **1 draw call**.
  - `LootRenderer` (64 pooled `Sprite2D`s) & `EffectPool` (128 pooled `Sprite2D`s): All share `loot_atlas.svg` and `fx_atlas.svg` respectively, avoiding runtime node creation/destruction and per-effect materials.
  - `FovRenderer` & `ZoneRenderer`: Each submits a single `RenderingServer.canvas_item_add_triangle_array` call using pre-sized `PackedVector2Array` / `PackedColorArray` / `PackedInt32Array` buffers — zero `SubViewport` render-target overhead or full-screen blur passes.

### 2.2 Estimated Runtime VRAM (Mobile GL Compatibility)
- `tiles_atlas` (`512×512` RGBA8): ~1.0 MB uncompressed
- `loot_atlas` (`576×64`) + `fx_atlas` (`640×64`) + hero/weapon/UI SVGs: ~1.5 MB total uncompressed
- Menu-only `key_art_menu` (`1920×1080`) + 5 portraits (`512×512`): ~13.0 MB if all loaded uncompressed simultaneously (substantially lower with ETC2/ASTC on Android `gl_compatibility`, and menu portraits are not loaded inside `match.tscn`).
- Total active in-match GPU texture memory stays well under **10 MB**, suitable for entry-level Android GPUs.

### 2.3 Audio Footprint & Pipeline
- Procedural synthesis (`tools/gen_audio.mjs`) produced 28 deterministic 16-bit PCM WAVs (`3203.4 KB` raw).
- Enabling Godot 4.7 QOA compression (`compress/mode=2`) reduced total imported audio from **`3203.4 KB` -> `657.7 KB`** (**4.87× reduction**), keeping all 25 SFX + 3 stereo loops under **0.66 MB** while preserving punchy gun transients and click-free `0.4 s` cosine-crossfaded loops.
- Gameplay AI sound propagation (`SoundSystem`) operates purely on simulation radius + wall/door attenuation independently of `AudioService` bus mute/volume settings (`GDD §14.3`).

### 2.4 Visual Readability Review (720p Captures)
- **Main Menu (`01_main_menu.png`) & Collection (`02_collection.png`):** High contrast between `#e8e2d0` / `#f0a030` text and `#14171acc` panels over the desaturated industrial key art; `PanelContainer` content margins (`14×10 px`) provide clean separation.
- **In-Match (`03_match_hud.png`):** Ground tiles remain low-contrast so player (`#35e0ff` ring + chevron), pickups, FoV light cone, last-known diamond marker (`last_known.svg`), directional sound chevron (`SoundClueLayer`), and zone boundary (`ZoneRenderer`) stand out immediately. Distinct geometric shapes (chevron vs diamond) avoid relying on color alone (`GDD §13.3`).

---

## 3. Asset Verdicts

| Asset Group | Verdict | Notes & Adjustments Made |
|---|---|---|
| ThorVG SVGs (Heroes, Weapons, Tiles, Loot, FX, UI) | **Fits** | 100% compatible with Godot 4.7.2 ThorVG (`0` import errors, crisp at 720p, `104.3 KB` base + `wren_rig/` multi-part VTT token SVGs & `weapons/hd/` crisp up to `3.4×` zoom). |
| Multi-Part Procedural Rig (`CharacterRig2D` for `Wren`) | **Fits** | 13-part `256`-canvas articulated SVG rig (`Leg L/R`, `Hips/Coat`, `Upper/Forearm L/R`, `Torso/Pack/Pauldrons`, `Head/Brow/Goggles`, `Hood Ribbon`, `Detachable Mag`, 5 HD weapons) with analytic 2-bone IK, head-lead, hip/torso twist (`±52°`), stride/sneak/sprint cycles, shot recoil spring, and 4-stage reload choreography. Verified up to `3.4×` HD zoom in `character_sandbox.tscn`. |
| `FovRenderer` + Baked Wall Drop Shadows | **Fits** | Single-mesh outer darkness + 16 px soft feather + `+12 px` wall-face extension gives clear tactical readability without `SubViewport` cost. |
| Procedural QOA Audio (`25 SFX + 3 Loops`) | **Fits** | `4.87×` QOA compression (`657.7 KB` total), seamless loops (`edit/loop_mode=1`), zero external licensing risk. |
| Key Art & Hero Portraits (`PNG`) | **Adjusted** | Generated at high quality in consistent style; converted to PNG and capped via `.import` `process/size_limit` (`1920` / `512`) + `import_etc2_astc=true` to bound mobile VRAM. |
| Mobile Touch Controls (`AshlineVirtualJoystick` & `TouchActionButton`) | **Adjusted -> Risk (Needs Physical Touch QA)** | Fixed scene-tree input order & `set_input_as_handled()` overlap with `RightJoystick`; true multi-touch ergonomics require physical phone validation. |
