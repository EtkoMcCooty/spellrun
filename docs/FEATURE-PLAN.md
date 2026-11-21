> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [save-system] Offline Local Save & Load (`user://`)

> **Task Slug:** `[save-system]`  
> **Branch:** `feat/save-system`  
> **Milestone:** Milestone 1: Core App Shell, Shared Contracts & Offline Save Slice  
> **Status:** In Progress  
> **Created:** 2026-11-21  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** Referenced: `docs/adr/0003-offline-save-persistence-and-vertical-slices.md` (no new ADR required)

---

## 1. Objective & PRD Alignment

This vertical slice implements offline-first JSON save persistence strictly under `user://` (`user://save_data.json` by default) via a pure versioned `SaveProfile` data contract and an event-connected `SaveManager` node. It ensures player progression—currency, owned/equipped gear, unlocked/equipped spells, and highest unlocked stage—survives across app restarts and recovers gracefully to a starter mage profile whenever save files are missing or corrupt.

* **Linked User Story:** *As a mobile player, I want my gear, currency, fused spells, and cleared stages saved automatically offline so that I never lose progress between sessions.* (`docs/PRD.md` Feature 5)
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Saving and loading preserves player loadout and progression offline
    Given a customised SaveProfile with earned currency, equipped gear slots, and unlocked spells
    When SaveManager saves to a valid user:// JSON path and loads into a fresh SaveManager
    Then all schema fields and integer GearSlot keys restore identically and emit save_loaded

  Scenario: Missing or corrupt save files recover gracefully without crashing
    Given a missing, empty, malformed JSON, wrong-version, or out-of-bounds save file under user://
    When SaveManager.load_profile() executes
    Then SaveManager logs a warning and returns a valid sanitised starter SaveProfile

  Scenario: Writing outside user:// or traversing parent directories is rejected
    Given a target path under res:// or containing ".." traversal segments
    When SaveManager.save_profile() is called
    Then the write is blocked cleanly and returns ERR_INVALID_PARAMETER
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`features/save_system/`) decoupled via `shared/autoload/game_events.gd` (`GameEvents`) and `shared/models/gear_item_resource.gd`.
* **Target Layer / Slice:** `features/save_system/` (`save_profile.gd`, `save_manager.gd`) + `tests/integration/test_save_system.gd`.
* **State & Runtime Flow:** `SaveManager` connects via typed `Callable` handlers to `GameEvents` signals (`save_requested`, `currency_changed`, `gear_equipped`, `spell_fused`, `stage_completed`) in `_ready()`, updates `current_profile` in memory, writes atomically to `user://`, and disconnects cleanly in `_exit_tree()`.
* **Data & Storage Contract:** Strictly `user://save_data.json` (never `res://`), versioned JSON (`version: 1`) matching `docs/ARCHITECTURE.md` §3.3 (`currency`, `owned_gear_ids`, `equipped_gear_by_slot`, `unlocked_spell_ids`, `equipped_spell_ids`, `highest_unlocked_stage`), staged via `.tmp` write and `DirAccess` rename.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 static typing (`Array[String]`, `Dictionary[int, String]`, `@export`, `Callable` signal connections, `FileAccess`, `DirAccess`, `JSON.stringify` / `JSON.new().parse`, `is_finite()` float guards). Audit verified `2026-11-21` (0 days old).
* **Significant Architectural Decisions:** None — directly realises `docs/adr/0003-offline-save-persistence-and-vertical-slices.md`.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy/comments (`sanitise`, `serialise`), zero `res://` writes, path-traversal protection (`..` rejected), strict `gdlint`/`gdformat` compliance, zero `untyped_declaration` / `unsafe_*` warnings.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `features/save_system/save_profile.gd` | Pure versioned `SaveProfile` `Resource` with starter defaults, sanitisation, & cloning |
| `[C]` | `features/save_system/save_manager.gd` | Atomic `user://` JSON persistence `Node` and `GameEvents` save/load listeners |
| `[M]` | `main.tscn` | Mount persistent `SaveManager` child node under `Main` |
| `[M]` | `main.gd` | Ensure `SaveManager` mounts and runs `load_or_init_profile()` after Hub mount |
| `[C]` | `tests/integration/test_save_system.gd` | Integration & round-trip test suite using isolated `user://test_save_*.json` files |
| `[D]` | `tests/integration/.gitkeep` | Replaced once `tests/integration/test_save_system.gd` populates the directory |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Data Models & Schemas

```gdscript
class_name SaveProfile extends Resource
const SCHEMA_VERSION: int = 1
const STARTER_GEAR_IDS: Array[String] = ["wand_apprentice", "robe_initiate", "hat_novice"]
const STARTER_SPELL_IDS: Array[String] = ["firebolt", "frost_shard"]
const STARTER_STAGE: int = 1

@export var version: int = SCHEMA_VERSION
@export var currency: int = 0
@export var owned_gear_ids: Array[String] = []
@export var equipped_gear_by_slot: Dictionary[int, String] = {}
@export var unlocked_spell_ids: Array[String] = []
@export var equipped_spell_ids: Array[String] = []
@export var highest_unlocked_stage: int = STARTER_STAGE

static func create_starter() -> SaveProfile
static func from_dictionary(raw: Variant) -> SaveProfile
func to_dictionary() -> Dictionary
func clone_deep() -> SaveProfile
```

### 4.2 Services & Logic Functions

| File | Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- | :--- |
| `features/save_system/save_profile.gd` | `SaveProfile.from_dictionary` | `(raw: Variant) -> SaveProfile` | Validates schema version & sanitises numeric, array, and slot fields with starter fallbacks |
| `features/save_system/save_manager.gd` | `SaveManager.is_valid_user_path` | `(path: String) -> bool` | Enforces `user://*.json` and rejects empty filenames or `..` traversal |
| `features/save_system/save_manager.gd` | `SaveManager.save_profile` | `(profile: SaveProfile = null, target_path: String = "") -> Error` | Atomically writes JSON via `.tmp` + rename and updates `current_profile` |
| `features/save_system/save_manager.gd` | `SaveManager.load_profile` | `(source_path: String = "", emit_event: bool = true) -> SaveProfile` | Reads & parses JSON with corruption fallback and optional `GameEvents.save_loaded` emission |
| `features/save_system/save_manager.gd` | `SaveManager.delete_save` | `(target_path: String = "") -> Error` | Deletes valid `user://` save and `.tmp` artefacts safely |

### 4.3 State, Handlers & Presentation Interfaces

| File | Component / Handler | Signature / Props / State | State Transitions & Events |
| :--- | :--- | :--- | :--- |
| `features/save_system/save_manager.gd` | `_on_currency_changed` | `(new_balance: int, _delta: int) -> void` | Clamps currency `>= 0` on `current_profile` |
| `features/save_system/save_manager.gd` | `_on_gear_equipped` | `(slot: int, item: GearItemResource) -> void` | Adds valid item ID to `owned_gear_ids` if absent & assigns slot |
| `features/save_system/save_manager.gd` | `_on_spell_fused` | `(result_spell: SpellResource, _currency_spent: int) -> void` | Unlocks valid fused spell ID in `unlocked_spell_ids` |
| `features/save_system/save_manager.gd` | `_on_stage_completed` | `(stage_id: int, _rewards: Dictionary) -> void` | Advances `highest_unlocked_stage` when `stage_id + 1` exceeds current |
| `features/save_system/save_manager.gd` | `_on_save_requested` | `() -> void` | Persists `current_profile` to `save_path` |

---

## 5. Step-by-Step Technical Execution

### Step 5.1: Data Layer & Domain Models
* **Target File(s):** `features/save_system/save_profile.gd`
* **Specification:**
  * Implement `SaveProfile` (`Resource`) with versioned fields, `create_starter()`, `from_dictionary()`, `to_dictionary()`, and `clone_deep()`.
  * Handle JSON object key stringification cleanly (`"0"` / `0` -> `int` `GearSlot` key) and verify equipped gear exists in `owned_gear_ids` and equipped spells exist in `unlocked_spell_ids`.
* **Edge Cases & Failure Handling:**
  * Non-Dictionary root, mismatched/non-whole `version`, `NAN`/`INF` numbers, negative currency/stage, non-string array elements, unknown slot keys, and unowned equipped IDs all sanitise or fall back cleanly without crashing.

### Step 5.2: Business Logic & Service Layer
* **Target File(s):** `features/save_system/save_manager.gd`
* **Specification:**
  * Implement path validation (`is_valid_user_path()`), atomic `.tmp` + `DirAccess` rename persistence (`save_profile()`), corruption-safe loading (`load_profile()`), cleanup (`delete_save()`), and `GameEvents` signal listeners.
* **Edge Cases & Failure Handling:**
  * Reject `res://`, empty, non-`.json`, and `..` paths (`ERR_INVALID_PARAMETER`).
  * Fall back to `SaveProfile.create_starter()` on missing file, zero-byte file, `JSON.parse_string` failure, or non-Dictionary root.
  * Ensure intermediate subdirectories under `user://` are created if needed via `DirAccess.make_dir_recursive_absolute` when nested paths are passed.

### Step 5.3: Event Wiring & Verification Isolation
* **Target File(s):** `features/save_system/save_manager.gd`, `tests/integration/test_save_system.gd`
* **Specification:**
  * Connect `GameEvents` signals cleanly in `_ready()` and disconnect in `_exit_tree()`.
  * Keep tests strictly isolated on `user://test_save_*.json` and always delete temporary test files.

---

## 6. System & Data Flow

```mermaid
sequenceDiagram
    autonumber
    participant Slice as Feature Slice / GameEvents
    participant Mgr as SaveManager (Node)
    participant Profile as SaveProfile (Resource)
    participant Disk as user://save_data.json

    Slice->>Mgr: GameEvents.currency_changed / gear_equipped / spell_fused / stage_completed
    Mgr->>Profile: Update current_profile in memory
    Slice->>Mgr: GameEvents.save_requested()
    Mgr->>Profile: to_dictionary()
    Mgr->>Disk: Write .tmp JSON & atomic rename to save_data.json
    Slice->>Mgr: load_profile()
    Mgr->>Disk: Read & parse JSON (or recover starter on corrupt/missing)
    Mgr->>Profile: SaveProfile.from_dictionary(parsed)
    Mgr-->>Slice: GameEvents.save_loaded(profile.to_dictionary())
```

---

## 7. Testing & TDD Verification Hooks

Conforms to test frameworks and boundaries defined in `docs/TEST-PLAN.md`:

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/integration/test_save_system.gd` | Integration / Persistence | Missing `SaveProfile` / `SaveManager` classes during compile check | **Given** isolated `user://test_save_*.json` paths, **When** saving, loading, corrupting JSON, emitting `GameEvents`, or passing `res://`/`..` paths, **Then** round-trip fidelity, starter recovery, path safety, and event persistence all pass with temp files cleaned up |

---

## 8. Rollout, PR & Post-Merge Cleanup Checklist

1. **Branch Name:** `feat/save-system`
2. **Pre-Merge Gates:**
   - [ ] Red phase test confirmed failing first (`sdlc-write-tests save-system`).
   - [ ] Minimal clean code satisfies all tests (Green phase, using `sdlc-bug-hunt` on any unexpected failure).
   - [ ] Full regression suite passes (100% green).
   - [ ] Static analysis, typechecker, and linter pass with zero errors/warnings.
   - [ ] `docs/ROADMAP.md` marked `- [x] [save-system]` with updated progress counter (`2 / 8`, `25%`).
   - [ ] PR raised to trigger `.github/workflows/ci.yml` and audited via `sdlc-code-review`.
3. **Post-Merge Cleanup:**
   - [ ] Switched to `main`, pulled latest, and deleted `feat/save-system`.
   - [ ] Verified CI run on `main`.
   - [ ] **Deleted this temporary `docs/FEATURE-PLAN.md` file.**
   - [ ] Executed `sdlc-update-docs` on `main` so canonical docs remain 100% synchronised.
