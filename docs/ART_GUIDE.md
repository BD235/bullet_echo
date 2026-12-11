# Art and Audio Guide

## 1. Visual Identity

- Setting: original post-apocalyptic industrial frontier.
- Camera: true top-down 2D.
- Tone: tactical, tense, readable, grounded.
- Avoid copying recognizable characters, map layouts, iconography, UI, or art treatments from existing games.
- Gameplay clarity takes priority over visual detail.

## 2. Camera and Coordinate Rules

- Logical reference resolution: 1280×720 landscape.
- World units and pixels-per-unit must be fixed in the project configuration.
- Character forward direction, weapon muzzle direction, and FoV direction must use the same coordinate convention.
- Document sprite pivot/origin rules before asset production.
- Ensure shadows and directional lighting do not imply an inconsistent camera angle.

## 3. Sprite Standards

Initial targets (validate with prototype):
- Character body: 64×64 or 96×96 source canvas depending on silhouette.
- Weapon overlay: separate layer where practical.
- Small props: 32×32, 64×64, or multiples.
- UI icons: vector or high-resolution source, exported at required scale.
- Atlas padding: enough to prevent bleeding under filtering/mipmaps.
- Transparent padding must be consistent.
- Use readable silhouettes at actual phone size.

Do not treat these dimensions as mandatory if playtests show poor readability.

## 4. Character Animation

Initial states:
- idle,
- walk,
- sprint,
- aim,
- fire,
- reload,
- hit,
- ability,
- death.

Use 8-directional animation if affordable. If not, prioritize directional facing/weapon orientation and a smaller body animation set.

## 5. Environment

- Ground tiles should have low visual contrast under actors.
- Solid walls must be visually distinguishable from low cover.
- Doors need clear open/closed states.
- Loot must be recognizable without excessive glow.
- Avoid decorative clutter in narrow corridors.
- Use consistent palette and material language across map modules.

## 6. FoV and Stealth Visuals

- Visible area: normal world rendering.
- Outside FoV: darkened but not necessarily pure black; ensure UI remains legible.
- Sound clue: directional/area indicator, not an exact enemy outline.
- Last-known position: temporary and visually distinct from currently visible enemies.
- Do not reveal hidden entities through minimap, shadows, outlines, or debug effects in release builds.

## 7. VFX

Required MVP effects:
- muzzle flash,
- projectile/tracer,
- impact,
- hit feedback,
- reload feedback,
- death,
- sound ripple,
- FoV edge/fade,
- zone warning.

Keep particle count and transparent overdraw bounded. Pool repeated effects.

## 8. Audio

Buses:
- Master
- Music
- SFX
- UI

Required sounds:
- footsteps by surface/speed,
- weapon fire by family,
- reload,
- impact/hit,
- death,
- pickup,
- ability,
- UI,
- ambient environment,
- menu/match music.

Gameplay sound events must still be emitted when SFX playback is muted; audio playback and AI sound simulation are separate systems.

## 9. Asset Naming

Use lowercase snake_case:
- `hero_scout_idle_s.png`
- `weapon_rifle_01.png`
- `tile_wall_concrete_01.png`
- `sfx_footstep_concrete_01.ogg`
- `ui_icon_reload.svg`

Include source/license information for every third-party asset. Prefer original assets.
