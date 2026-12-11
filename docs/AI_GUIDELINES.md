# AI Development Guidelines

## 1. Source of Truth
Read relevant documents in `/docs` before making changes:
- `GDD.md`: player-facing rules and content.
- `TDD.md`: architecture and engineering constraints.
- `DATA_SCHEMA.md`: runtime and persistent data contracts.
- `ROADMAP.md`: milestone scope and acceptance criteria.
- `TEST_PLAN.md`: validation requirements.
- `ART_GUIDE.md`: asset and presentation standards.
- `DECISIONS.md`: accepted changes and rationale.

If documents conflict, do not guess. Report the conflict and propose a resolution. The newest explicitly accepted decision in `DECISIONS.md` takes precedence, followed by the relevant updated specification.

## 2. Before Coding
1. Inspect the existing project and current branch.
2. Identify the exact task and milestone.
3. List files likely to change.
4. Check dependencies and existing APIs.
5. State assumptions and unresolved questions.
6. Propose a small implementation plan.
7. Do not rewrite unrelated systems.

## 3. Coding Rules
- Use the pinned Godot and `godot-cpp` versions.
- Follow the C++ standard and naming conventions in `TDD.md`.
- Keep simulation math independent from Godot Nodes where practical.
- Avoid uncontrolled allocation in hot loops.
- Do not create one Node per projectile or bot unless explicitly justified.
- Do not access SceneTree/engine objects from worker threads unless documented thread-safe.
- Use stable IDs, not display names, as data identity.
- Keep gameplay constants in centralized content data.
- Do not invent undocumented mechanics.
- Do not silently change save schema.
- Do not add dependencies without explaining size, license, maintenance, and Android impact.

## 4. Change Management
For every non-trivial change:
- Explain the behavior change.
- Identify affected GDD/TDD/schema/roadmap sections.
- Add or update tests.
- Update documentation in the same change.
- Record architectural decisions in `DECISIONS.md`.
- Preserve backward compatibility or provide a migration.

## 5. Testing Requirements
- Run relevant unit tests.
- Run integration tests for affected systems.
- Run Android build when native/Android integration changes.
- Run stress profiling when hot-path systems change.
- Report exact commands and results.
- Never claim a test passed if it was not run.
- If the environment cannot run a test, state that clearly and provide the exact manual test procedure.

## 6. Output Format for AI Coding Tasks
Every implementation response should include:
1. Summary of changes.
2. Files created/modified.
3. Important implementation details.
4. Tests run and results.
5. Known limitations/risks.
6. Documentation updated.
7. Next smallest task from the roadmap.

## 7. Prohibited Shortcuts
- Do not replace architecture or engine version without approval.
- Do not remove existing functionality to make a test pass without explaining it.
- Do not hardcode player progression or ad rewards.
- Do not grant rewarded-ad bonuses before provider success callback.
- Do not let internet availability gate normal gameplay.
- Do not use copyrighted game assets or copy distinctive expressive elements from reference games.
- Do not fabricate profiling numbers, test results, or compatibility claims.
