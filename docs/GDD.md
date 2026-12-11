# Game Design Document (GDD)
## Project: Post-Apocalyptic Tactical Arena

- **Document status:** Draft v0.1 — baseline specification
- **Purpose:** Single source of truth for player-facing game rules and content.
- **Working title:** *Ashline* (temporary; rename before public release)
- **Genre:** 2D top-down tactical shooter, stealth, arena survival
- **Platform:** Android, landscape
- **Reference:** Broad inspiration from the tactical visibility, sound-awareness, and auto-combat concepts of the genre. All characters, art, names, maps, audio, UI, and implementation must be original.

> Any value marked **Initial/Tune** is a starting balance value, not a proven final value. It must be playtested and may be revised through `DECISIONS.md`.

---

## 1. High Concept

The player controls a survivor in a hostile post-apocalyptic arena. Visibility is limited by a directional field of view and environmental occlusion. Movement, firing, reloading, and abilities create sound events that AI opponents can investigate. Combat emphasizes positioning, information, timing, and resource management rather than unrestricted visibility.

The first release is a single-player, offline-first game. All match simulation and progression work without a network connection. Optional advertising is an external monetization layer and must never be required to play or claim the normal match reward.

### 1.1 Product pillars

1. **Readable tactical stealth:** the player sees what the character can plausibly see.
2. **Sound has consequences:** noisy actions can reveal approximate location.
3. **Fast mobile sessions:** target match length is 3–5 minutes.
4. **Fair offline AI:** bots follow the same perception rules as the player; difficulty changes reaction and decision quality, not omniscience.
5. **Low-end performance:** 60 FPS target with measured fallbacks.
6. **Original identity:** post-apocalyptic setting and original assets, names, characters, maps, and presentation.

### 1.2 Non-goals for first playable release

- Online multiplayer, matchmaking, leaderboards, cloud saves.
- Live-service events or server-authoritative economy.
- Destructible environments beyond explicitly configured test objects.
- Complex squad command UI.
- Large open-world maps.
- Mandatory ads or network-dependent progression.

---

## 2. Core Game Modes

The first release contains three modes built on the same combat and AI foundation. Only Battle Royale is required for the first complete MVP; Survival and Mission can be enabled after the shared systems are stable.

### 2.1 Battle Royale (primary mode)

- One human player versus 15 AI bots.
- Bots belong to configurable factions/alliances. Default: every bot is hostile to the player; bots may also fight hostile factions.
- A safe zone shrinks in configured phases.
- Victory: player is the last surviving combatant.
- Defeat: player HP reaches zero.
- Match target: 3–5 minutes.
- No respawn in the standard match.

### 2.2 Survival

- Player survives escalating waves.
- Each wave has a configured number and composition of bots.
- Victory: survive the configured final wave or complete the selected survival objective.
- Defeat: player HP reaches zero.
- Zone is disabled by default; optional hazard modifiers can be added later.
- Results include waves cleared, eliminations, and survival time.

### 2.3 Mission

- Short objective-based encounters using the same arena systems.
- Initial mission objective examples: activate a relay, retrieve a supply cache, or reach an extraction point.
- Victory: complete all required objectives and reach the exit/extraction trigger.
- Defeat: player HP reaches zero or a mission-specific failure condition is met.
- No shrinking zone by default.

---

## 3. Core Loop

### 3.1 Match loop

1. Open the game and select a mode.
2. Select an unlocked hero and their available primary/alternate weapon loadout.
3. Enter a compact arena.
4. Explore, listen, collect loot, and use cover.
5. Detect opponents through FoV/LOS or sound clues.
6. Engage, reposition, reload, or use the hero ability.
7. Survive the zone or complete the objective.
8. Receive match results and standard offline rewards.
9. Spend coins on unlocks, upgrades, and cosmetics.
10. Start another match.

### 3.2 Meta loop

Play matches → earn coins and progression points → unlock heroes/weapons/cosmetics → improve or customize loadouts → play new matches.

Progression must not create an unavoidable pay-to-win or grind wall. Any permanent combat-stat upgrade must have a defined cap and be included in balance testing.

---

## 4. Player Controls and Camera

### 4.1 Orientation and layout

- Landscape only.
- Logical design resolution: 1280 × 720.
- Responsive layout must support 16:9, 20:9, and 21:9 screens.
- UI uses anchors/containers and respects Android safe areas.
- Logical resolution does not imply stretching gameplay geometry to distort the arena.

### 4.2 Default controls

- **Left floating joystick:** movement direction and magnitude.
- **Right floating joystick:** aim direction / facing direction.
- **Fire button:** manual fire request. The weapon fires only when the player presses it and a valid target/aim condition is met. A future accessibility option may enable assisted/automatic firing, but it is not the default.
- **Reload button:** reload current weapon.
- **Ability button:** activate hero ability when available.
- **Interact button:** context-sensitive interaction/loot pickup.
- **Pause button:** pause the local match.

This resolves the control ambiguity: the baseline uses dual joysticks plus explicit fire/reload/ability controls. Auto-fire assistance is configurable rather than mandatory.

### 4.3 Movement and aiming

- Movement and aim are independent; strafing is allowed.
- Character faces the aim joystick direction when it is active.
- If aim input is idle, retain the last valid aim direction.
- Movement magnitude controls movement speed and footstep noise.
- Camera follows the player with mild smoothing.
- Camera must not reveal hidden opponents outside the player’s permitted visibility.

### 4.4 Control settings

Initial options:
- Joystick size: 80%, 100%, 120%.
- Dead zone: configurable, initial 0.15 normalized.
- Aim sensitivity: 0.5–2.0 multiplier, initial 1.0.
- Button opacity and layout presets.
- Vibration toggle.
- Left-handed layout preset.
- Control changes must be saved locally.

---

## 5. Visibility, FoV, and Stealth

### 5.1 FoV rules

- Standard hero initial FoV: 90 degrees.
- Hero-specific range: approximately 75–110 degrees.
- Initial effective view distance: 600 logical pixels, tunable by hero and environment.
- The player’s FoV rotates with aim direction.
- Solid walls and closed doors block line of sight.
- Open doors do not block line of sight.
- Low cover, vegetation, smoke, and windows require explicit material/visibility rules; they must not be left to renderer behavior.
- Visibility calculation is gameplay logic. The rendered cone is only its visualization.

### 5.2 Visibility states

Each opponent is in one of these player-information states:
- **Visible:** currently inside FoV, within range, and LOS is clear.
- **Last known:** previously visible, but currently occluded/outside FoV; show only a time-limited clue if the game mode/UI allows it.
- **Sound clue:** approximate direction/area from a sound event; do not reveal exact enemy coordinates or sprite.
- **Unknown:** no valid information.

Initial last-known marker duration: 2 seconds. Sound clue lifetime and precision are configurable.

### 5.3 Sound and stealth

Every action creates a sound event with:
- event type,
- source position,
- base radius/intensity,
- timestamp,
- optional occlusion attenuation,
- source faction/entity ID.

Initial relative noise levels (internal units, not real-world dB):

| Action | Noise value |
|---|---:|
| Idle | 0 |
| Crouch/slow movement (if enabled) | 8 |
| Walk | 15 |
| Sprint | 30 |
| Reload | 10 |
| Weapon fire | weapon-specific, 45–90 |
| Explosion | 100 |

These values are tuning placeholders. AI hearing uses event radius and attenuation, not direct access to source coordinates unless the bot legitimately detects the event.

Sound propagation MVP:
- Euclidean distance with configurable radius.
- Walls attenuate sound using a simple grid/material cost.
- Multiple walls may reduce detection further.
- Do not implement full acoustic simulation in MVP.

---

## 6. Combat Rules

### 6.1 Targeting and firing

Default firing is player-controlled with optional aim assistance. A valid shot requires:
1. Fire input is active.
2. Weapon is ready and has ammunition.
3. Target is within weapon range.
4. Aim cone/accuracy check passes.
5. LOS from muzzle/weapon origin to target is clear.

If assisted auto-fire is enabled, the system may select a target only from currently visible valid targets. It must never shoot through walls or at an unseen target.

Target priority default:
1. Current manually selected target, if valid.
2. Closest visible hostile target inside the aim cone.
3. Otherwise, do not fire.

### 6.2 Damage

Initial formula:

`final_damage = base_damage × distance_multiplier × armor_multiplier × hit_multiplier`

- Distance multiplier defaults to 1.0 until weapon-specific falloff is configured.
- Armor multiplier is determined by armor rules.
- Hit multiplier defaults to 1.0; headshots are not part of MVP unless explicitly enabled.
- Clamp damage to non-negative values.
- Damage and hit results must be deterministic for the same simulation inputs and random seed.

### 6.3 Weapon families

Initial five families:

| Family | Role | Range | Fire pattern |
|---|---|---|---|
| Assault rifle | General-purpose | Medium | Automatic/burst |
| SMG | Close-range mobility | Short–medium | Fast automatic |
| Shotgun | Close-range burst | Short | Pellet spread |
| Sniper rifle | Precision | Long | Slow single shot |
| LMG | Sustained suppression | Medium–long | High-capacity automatic |

Exact weapon names and numerical statistics belong in the balance data table in `TDD.md`/data resources and must be finalized after prototype testing.

### 6.4 Weapon parameters

Every weapon definition must include:
- stable weapon ID,
- display name,
- family,
- base damage,
- fire interval (milliseconds),
- magazine capacity,
- reserve ammo capacity,
- reload duration,
- projectile speed or hitscan flag,
- effective range,
- minimum/maximum spread,
- recoil parameters,
- projectile penetration policy,
- sound intensity,
- pickup ammo amount.

### 6.5 Ammunition and reload

- Each weapon has a magazine and reserve ammunition.
- Reload is an interruptible or non-interruptible action according to weapon data; default MVP: reload can be interrupted by movement but not by firing.
- Reload cannot exceed magazine capacity.
- Ammo pickups are weapon-family-specific.
- No-ammo state must be clearly communicated in HUD.
- Weapon switching is allowed only if the alternate weapon is available.

### 6.6 Projectile and collision rules

- Bullets cannot pass through solid walls.
- Initial MVP bullets do not penetrate characters.
- Shotgun pellets are separate logical traces or pooled projectiles, with a strict cap.
- Explosive/destructible-object interactions are deferred.
- Damage is applied once per valid hit unless a weapon explicitly defines multi-hit behavior.

---

## 7. Heroes

### 7.1 Initial roster

Five archetypes are planned. Names are working labels and must be replaced with original final names.

| Archetype | Role | FoV | Mobility | Durability | Ability concept |
|---|---|---:|---:|---:|---|
| Scout | Recon | 110° | High | Low | Briefly improves sound clue range |
| Assault | Generalist | 90° | Medium | Medium | Short reload/handling boost |
| Bulwark | Tank | 75° | Low | High | Temporary damage reduction |
| Marksman | Precision | 100° | Low | Medium | Briefly extends weapon sight/range |
| Ghost | Stealth | 90° | High | Low–medium | Temporarily reduces movement noise |

Initial base HP: 100 for all heroes. Differences come from defined durability modifiers and abilities, not hidden arbitrary bonuses.

### 7.2 Ability rules

Every ability requires:
- ability ID,
- activation input,
- duration,
- cooldown,
- effect magnitude,
- targeting rule,
- sound/visibility impact,
- cancellation conditions,
- UI cooldown indicator.

Abilities must have clear counterplay and must not make a hero permanently invisible or invulnerable.

### 7.3 Hero progression

- Hero unlocks are permanent local progression.
- Combat-stat upgrades have hard caps.
- Cosmetics are non-statistical.
- Selected hero and loadout are saved.
- All heroes must remain viable in all supported modes.

---

## 8. AI Opponents

### 8.1 AI principles

- Bots use the same FoV/LOS and sound-event rules as the player.
- Bots cannot read the player’s hidden world position.
- Difficulty changes reaction time, decision interval, aim error, and tactical preference; it does not grant omniscience.
- AI updates are time-sliced and deterministic where practical.

### 8.2 State machine

Initial states:
- Idle
- Patrol
- Explore
- InvestigateSound
- SearchLastKnownPosition
- Chase
- Engage
- TakeCover
- Retreat
- Loot
- Dead

Transitions must be explicit and testable. For example, `Patrol → InvestigateSound` occurs only if a sound event is heard and passes attenuation/range checks.

### 8.3 Perception

AI perception channels:
- Visual: FoV + range + LOS.
- Auditory: sound event + range + attenuation.
- Memory: last known position with confidence decay.
- Optional faction communication: share a coarse alert, not exact player coordinates, and only within configured range/time.

### 8.4 Difficulty

| Parameter | Easy | Normal | Hard |
|---|---:|---:|---:|
| Decision interval | 300 ms | 200 ms | 120 ms |
| Aim error | High | Medium | Low |
| Sound clue confidence | Low | Medium | High |
| Search duration | Short | Medium | Long |
| Tactical cover use | Rare | Sometimes | Frequent |

These are initial tuning values. Hard mode must still obey perception and LOS rules.

### 8.5 Factions and alliances

- MVP default: all bots are hostile to the player.
- Bot-versus-bot hostility is configured by faction matrix.
- Friendly fire default: off for allies.
- Alliance changes are not dynamic in MVP.
- Team coordination is limited to coarse alerts to keep AI cost predictable.

---

## 9. Maps, Loot, and Environment

### 9.1 Initial map

- One manually authored compact post-apocalyptic industrial settlement.
- Modular rooms, corridors, alleys, and open yards.
- Map size is established through prototype testing; do not lock pixel dimensions before movement speed, camera zoom, and match duration are validated.
- The map must provide multiple routes and avoid long unavoidable sightlines.

### 9.2 Environment objects

MVP object categories:
- Solid wall
- Door (open/closed)
- Low cover
- Bush/vegetation
- Loot container
- Spawn point
- Extraction/objective marker
- Zone marker

Each object must define collision, visibility blocking, sound attenuation, and interaction behavior separately.

### 9.3 Procedural variation

- Base layout is authored manually.
- Randomize eligible loot positions, spawn selection, and selected decorative variants.
- Use seeded random generation so bugs can be reproduced.
- Do not randomize critical navigation paths in a way that can trap AI or player.

### 9.4 Loot

MVP loot:
- Primary/alternate weapon pickup
- Weapon-family ammunition
- Health item
- Armor item (if armor is enabled)
- Coin/reward pickup only if balanced and not required for match completion

Loot spawn tables and rates must be data-driven.

---

## 10. Safe Zone

- Active in Battle Royale only by default.
- Zone phases are data-driven.
- Each phase defines wait time, shrink duration, target radius/center, and outside-zone damage per second.
- Zone center must remain inside navigable map bounds.
- Damage ticks use simulation time, not render frame count.
- UI communicates current zone, next shrink, and outside-zone warning.
- Initial design: 3–4 phases; exact schedule is a tuning task.
- Survival and Mission modes disable the standard shrinking zone unless a mission modifier explicitly enables it.

---

## 11. Economy and Progression

### 11.1 Currency

- One soft currency: Coins.
- Coins are earned through normal match completion, objective completion, and capped performance bonuses.
- No online connection is required to earn or spend coins.
- Reward values and prices are configurable data, not hardcoded throughout gameplay code.

### 11.2 Rewards

Base reward is granted for completing a match, including a loss where appropriate. Bonus rewards may consider:
- match completion,
- objectives,
- eliminations,
- survival time,
- wave completion.

Avoid rewarding repetitive exploits without caps.

### 11.3 Upgrades

- Weapon upgrades have a defined maximum level.
- Hero upgrades have a defined maximum level.
- Upgrade effects are explicit and visible before purchase.
- Upgrade costs must be tested against expected coin income.
- Cosmetics never affect combat statistics.

### 11.4 Offline economy

- All normal rewards and progression work offline.
- Ads are never the only way to obtain essential progression.
- Save data is local and can be modified by a technically capable device owner; do not describe it as tamper-proof.

---

## 12. Ads and Monetization

- Ads are optional and conditional on network availability and consent requirements.
- Rewarded ads are user-initiated only.
- Example rewarded placement: optional post-match 2× coin bonus, subject to daily/frequency cap.
- Interstitial ads are deferred until after a match, never during combat, and frequency-capped. Initial proposal: no more than one interstitial every 3 completed matches and never on first launch.
- If no ad is available, the user receives the normal reward and can continue.
- No ad failure may block saving or progression.
- No banner ads during gameplay.
- Implement consent, privacy disclosures, and platform policy compliance before release.
- Ad SDK integration is isolated behind an interface so gameplay does not depend on a specific provider.

---

## 13. UI/UX

### 13.1 Screens

- Boot/Splash
- Main Menu
- Mode Select
- Hero Select
- Loadout/Weapon Select
- Upgrade/Collection
- Settings
- Match Intro/Preparation
- In-game HUD
- Pause
- Match Result
- Error/Recovery dialog

### 13.2 HUD

- HP and armor (if enabled)
- Active weapon
- Magazine/reserve ammo
- Reload state
- Ability cooldown
- Movement and aim controls
- Fire, reload, interact, ability, pause
- Sound clue indicators
- Remaining opponents
- Zone status (Battle Royale)
- Objective progress (Mission/Survival)

### 13.3 Accessibility and readability

- High-contrast enemy/player distinction.
- Adjustable control scale and opacity.
- Audio/visual indicators for critical events.
- Avoid communicating critical gameplay information through color alone.
- Support common Android safe areas and aspect ratios.

---

## 14. Art and Audio Direction

### 14.1 Visual direction

- 2D top-down tactical modern style with post-apocalyptic materials.
- Strong silhouette readability at mobile scale.
- Consistent top-down lighting and shadow direction.
- Characters, weapons, props, UI, and maps must be original.
- Use sprite atlases where appropriate; atlas packing must preserve padding to avoid texture bleeding.

### 14.2 Animation

Initial character animation states:
- Idle
- Walk
- Sprint
- Aim
- Fire
- Reload
- Hit
- Death
- Ability

Start with 8-directional animation if the asset budget permits; otherwise use directional aiming overlays and a smaller animation set.

### 14.3 Audio

- Footsteps by surface and movement speed.
- Weapon fire by weapon family.
- Reload, hit, death, pickup, ability, UI, ambience, and music.
- Sound events must be separate from audio playback: AI receives gameplay sound events even if SFX volume is muted.
- Audio buses: Master, Music, SFX, UI.
- User volume settings are saved locally.

---

## 15. Release Scope and Acceptance

### MVP acceptance

The MVP is accepted when:
- Player can move and aim independently.
- Solid walls block FoV and projectiles.
- Manual fire and optional aim assistance behave according to rules.
- One weapon family works end-to-end with ammo and reload.
- AI can patrol, hear, investigate, see, engage, and lose the player.
- One compact arena supports a complete match.
- Offline match and local save work.
- Android build runs on the agreed minimum test device.
- Performance target is measured and reported, not assumed.

### First release acceptance

- Three modes are playable, subject to milestone scope.
- Five hero archetypes and five weapon families are implemented or the release scope is explicitly reduced.
- Progression, settings, save migration, and recovery pass tests.
- Ads are optional, consent-aware, and isolated from offline gameplay.
- No known blocker or critical data-loss bug remains.
