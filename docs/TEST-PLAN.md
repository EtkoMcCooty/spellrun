# Master Test Plan & Quality Strategy

> **Project:** SpellRun (`Production` Tier)  
> **Test Framework:** Godot `4.7.2` Built-in Headless `SceneTree` Runner (`tests/test_runner.gd` + `TestSuite`)  
> **Last Updated:** 2026-11-26  

---

## 1. Testing Philosophy & TDD Loop

This project follows **Test-Driven Development (TDD)** within **Vertical Slice Architecture**:
- **Red Phase:** Before writing production code for a feature task (`feat/<slug>`), author runnable but failing tests that precisely define expected behaviour and acceptance criteria.
- **Green Phase:** Implement the minimal clean code necessary to make 100% of the slice tests pass.
- **Refactor Phase:** Clean up code, eliminate duplication, pass `gdlint`/`gdformat` and `check_godot_project.py`, and run the full suite to verify zero regressions.

> [!IMPORTANT]
> Godot's `--headless` CLI exits `0` even when `SCRIPT ERROR`, `ERROR:`, or failed `assert()` calls occur. All suites therefore extend `TestSuite` (`tests/test_suite.gd`) without bare `assert()` calls and report counts to `tests/test_runner.gd`, which exits explicitly with `quit(1 if total_failed > 0 else 0)`.

---

## 2. Test Boundaries & Levels

| Level | Scope | Mocking Policy | Target Coverage |
| :--- | :--- | :--- | :--- |
| **Unit Tests** (`tests/unit/`) | Pure RPG maths (`MageStats` gear derivation, `FusionRecipe` lookup, currency validation), serialisers, `Resource` contracts, and release asset/preset hygiene (`test_release_assets.gd`). | Pure in-memory `Resource` / `RefCounted` objects; clone shared `.tres` templates with `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)`. | 100% pass rate (822 unit assertions across 8 suites) |
| **Component & Scene Tests** (`tests/unit/` & `tests/integration/`) | Touch HUD controls, gear/fusion UI state transitions, `CharacterBody2D` / animation / signal contracts in headless scenes. | Inject mock `Resource` fixtures and `GameEvents` signal listeners; free instantiated nodes (`queue_free()`) before exit. | Core interactive flows |
| **Integration Tests** (`tests/integration/`) | Vertical slice workflows (`test_save_system.gd`: `user://` atomic writes, `v1 -> v2` migration, rolling `.bak` corruption recovery, future-version rejection, `.tmp`/`.bak` cleanup, and `GameEvents` round-trips). | Isolated temporary save file paths under `user://` cleaned up after each test; zero network calls (offline-first). | 100% pass rate (171 assertions in `test_save_system.gd`) |
| **E2E Smoke Tests** (`tests/smoke/`) | Cross-slice progression smoke run (Stage 1 -> Boss 1 -> Gear/Fusion -> Save/Load -> Stage 2) and `--quit-after 60` boot check. | Real project scenes and starter fixtures; log scanned for `SCRIPT ERROR` / `ERROR:`. | 100% pass rate (72 assertions + clean `--quit-after 60` boot) |

---

## 3. Directory Structure & Naming Conventions

```text
tests/
├── test_runner.gd      # Headless SceneTree runner discovering test_*.gd and exiting 0/1
├── test_suite.gd       # Shared TestSuite base class (assert_true, assert_eq, assert_approx, etc.)
├── unit/               # Fast, isolated unit & Resource tests (e.g. test_smoke.gd, test_mage_stats.gd)
├── integration/        # Vertical slice & user:// persistence integration tests
├── fixtures/           # Reusable test seeds (.tres / JSON fixtures)
└── smoke/              # Cross-slice end-to-end smoke suites & boot verification
```

**Naming Convention:**
- All GDScript test files: `test_<slice_or_module>.gd` extending `TestSuite`.
- All test methods: `func test_<behaviour>() -> bool:` returning `true` on completion (so any aborted runtime error returns `null` and is counted as a failure).

---

## 4. Mocking & Fixture Strategy
- **Offline-First & Zero Network:** SpellRun has zero runtime network calls; no HTTP mocking is needed.
- **Save Isolation (`user://`):** Persistence tests must use an injectable or isolated test save path (e.g. `user://test_save_data.json`) and delete temporary test files in cleanup so real local saves are never overwritten. Never write to `res://` in tests or game code.
- **Shared `.tres` Isolation:** Always deep-duplicate `.tres` fixtures before mutating stats or durability in tests.
- **Timers & Async Signals:** Any test using `await` must await `process_frame` first if adding nodes to `root`, and race signal awaits against `get_tree().create_timer(...)` so a missing signal never hangs CI.

---

## 5. Execution Commands

- **Run Full Headless Test Suite:**
  ```bash
  godot --headless --path . --import
  godot --headless --path . --script res://tests/test_runner.gd
  ```
- **Run Single Feature Suite:**
  ```bash
  godot --headless --path . --script res://tests/test_runner.gd -- --suite=test_smoke
  ```
- **Lint & Format Check (`uv`):**
  ```bash
  uv run gdlint main.gd features/ shared/ tests/
  uv run gdformat --check main.gd features/ shared/ tests/
  ```
- **Project Scene & Resource Integrity Check:**
  ```bash
  uv run python .agents/skills/godot/godot-nodes-scenes/scripts/check_godot_project.py . --json
  ```
- **Headless Boot Smoke Check:**
  ```bash
  godot --headless --path . --quit-after 60
  ```
