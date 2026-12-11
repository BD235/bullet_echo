# Test Plan and Quality Assurance

## 1. Test Strategy

Test at four levels:
1. Unit tests: pure math, damage, timers, data validation, AI transitions.
2. Integration tests: movement + collision, visibility + targeting, sound + AI, save + progression.
3. Performance tests: stress entities, FoV, projectiles, AI, memory, frame time.
4. Device acceptance: physical Android devices, offline behavior, aspect ratios, resume/recovery.

Editor-only testing is insufficient for release acceptance.

## 2. Functional Test Cases

| ID | Area | Scenario | Expected result |
|---|---|---|---|
| MOV-001 | Movement | Push joystick in four cardinal directions | Character moves at configured speed |
| MOV-002 | Movement | Move diagonally | Speed is normalized; no diagonal speed exploit |
| MOV-003 | Collision | Move into solid wall | Character does not pass through |
| AIM-001 | Aim | Move and aim in different directions | Independent strafing works |
| FOV-001 | FoV | Target inside cone and range, no wall | Target is visible |
| FOV-002 | FoV | Target behind solid wall | Target is not visible |
| FOV-003 | FoV | Target outside range | Target is not visible |
| FOV-004 | FoV | Door changes closed to open | LOS updates correctly |
| COM-001 | Combat | Fire with ammo and valid target | Shot is created and ammo decreases |
| COM-002 | Combat | Fire with empty magazine | No shot; empty-ammo feedback |
| COM-003 | Combat | Reload | Magazine refills only from reserve |
| COM-004 | Combat | Target behind wall | Shot cannot damage target |
| COM-005 | Combat | Projectile reaches target | Damage applied exactly once |
| SND-001 | Sound | Bot within sound radius | Bot receives approximate sound clue |
| SND-002 | Sound | Bot beyond radius | Bot does not detect event |
| SND-003 | Sound | Wall attenuates sound | Detection follows configured attenuation |
| AI-001 | AI | Bot hears valid sound | Bot enters InvestigateSound |
| AI-002 | AI | Bot loses visual LOS | Bot searches last-known position, not current hidden position |
| AI-003 | AI | Bot reaches search timeout | Bot returns to patrol/explore |
| AI-004 | AI | Hard bot has no perception | It does not know player location |
| ZON-001 | Zone | Actor remains outside zone | Damage applies by elapsed time |
| ZON-002 | Zone | Actor enters safe zone | Zone damage stops |
| SAVE-001 | Save | Save and reload valid profile | Progress is restored |
| SAVE-002 | Save | Primary file corrupt, backup valid | Backup is loaded and primary preserved for diagnostics |
| SAVE-003 | Save | Future unsupported schema | Safe incompatibility handling; no overwrite |
| OFF-001 | Offline | Launch in airplane mode | Main menu and match work |
| OFF-002 | Offline | Complete match offline | Normal reward is saved |
| ADS-001 | Ads | No network/no-fill | Game continues; normal reward remains |
| ADS-002 | Ads | Rewarded ad canceled | No bonus granted |
| ADS-003 | Ads | Provider confirms completion | Bonus granted once only |

## 3. Performance Tests

### Stress scene
- 1 player.
- 15 bots.
- Up to 256 active projectiles.
- Maximum configured sound events.
- FoV and LOS active.
- AI perception and pathfinding active.
- HUD, audio, and effects active.

### Metrics
- p50/p95/p99 frame time.
- 1% low FPS.
- Main thread and simulation time.
- AI and pathfinding time.
- GPU/render time where available.
- Memory and allocation behavior.
- Draw calls and active instances.
- Device temperature/throttling indicators.
- Battery impact during a 20-minute run.

### Pass criteria
- Target-device p95 frame time ≤16.67 ms for the agreed stress scenario.
- No persistent crash, freeze, or uncontrolled memory growth.
- Pool exhaustion is handled safely.
- If 60 FPS cannot be sustained, fallback behavior is documented and tested.

## 4. Device Matrix

At minimum test:
- Lowest supported Android device.
- Representative low/mid-range device.
- Higher-performance reference device.
- 16:9 display.
- Tall 20:9 or 21:9 display.
- Different Android versions within declared support.

Record exact model, SoC, RAM, OS version, renderer, build type, and test duration.

## 5. Regression Gates

After changes to:
- movement: rerun MOV and collision tests;
- FoV: rerun all FOV and combat LOS tests;
- weapons/projectiles: rerun COM and projectile stress tests;
- AI/sound: rerun SND and AI tests;
- persistence: rerun all SAVE fixtures and migration tests;
- Android plugin: rerun offline, consent, ad success/failure tests;
- rendering: rerun device and performance matrix.

## 6. Bug Report Template

- Bug ID:
- Build/version:
- Device:
- Reproduction seed:
- Preconditions:
- Steps:
- Expected:
- Actual:
- Frequency:
- Logs/screenshot/video:
- Performance metrics:
- Severity:
- Regression range:
