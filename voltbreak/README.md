# Voltbreak

Portrait ball-shooter roguelite (Godot 4.7, GL Compatibility). Same architecture style as the Ashline project:

| Layer | Folder | Notes |
|---|---|---|
| Content (data-driven) | `data/*.json` | balance, shapes, pegs, perks, economy; validated by `ContentDB` |
| Pure simulation | `scripts/sim/` | `BoardSim` – deterministic, no nodes, fixed 120 Hz step, seeded RNG |
| App services (autoloads) | `scripts/app/` | `ContentDB`, `SaveService` (atomic + backup), `SettingsService`, `AudioService`, `SceneRouter` |
| Adapters | `scripts/adapters/` | `MatchController`, `BoardView` (renders sim + FX), `InputCollector` (drag-to-aim) |
| UI | `scripts/ui/`, `scenes/` | boot, main menu, HUD, result screen |
| Tests | `tests/run_tests.gd` | headless suite |

## Gameplay
- Drag to aim (dotted trajectory preview), release to fire the whole volley of balls.
- Balls bounce off walls, blocks (square / circle / triangles with HP) and colored pegs.
- Pegs: blue = score, red = explosion, purple = split ball, yellow = coin.
- After each volley the board descends one row, a new wave spawns, you gain +1 ball. A block crossing the red line = game over.
- Boss every 10 waves; survive wave 50 to win. Upgrade pick every 3 waves (+1 Ball, Electric Bounce, Split Shot, Power Shot, Critical Edge, Fire Core).
- Fire Blast special charges from hits; tap when READY to make the next volley's first ball explode.
- Coins are saved between runs.

## Commands
```
tools\run_tests.ps1               # headless tests
tools\run_tests.ps1 -Mode run     # play
```
Uses the Godot from `../.toolchain/godot`. Open `voltbreak/project.godot` in the editor to export to Android.
