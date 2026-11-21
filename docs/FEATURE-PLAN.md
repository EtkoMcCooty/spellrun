> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [app-shell-contracts] Shared Event Bus, RPG Contracts & Juice Helpers

> **Task Slug:** `[app-shell-contracts]`  
> **Branch:** `feat/app-shell-contracts`  
> **Milestone:** Milestone 1: Core App Shell, Shared Contracts & Offline Save Slice  
> **Status:** In Progress  
> **Created:** 2026-11-21  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** None required — aligns with existing architecture (`0002`, `0003`)

---

## 1. Objective & PRD Alignment

This vertical-slice foundation delivers the cross-slice pure-data RPG contracts (`GearItemResource`, `MageStats`, `SpellResource`), the decoupled global signal bus (`GameEvents` autoload), reusable tactile feedback primitives (`ShakeCamera2D` and `JuiceHelpers`), and the hub/stage scene router in `main.tscn` / `main.gd`. It establishes headless-testable domain maths and decoupled slice communication ahead of the save system, touch HUD, gear inventory, and combat slices.

* **Linked User Story:** *As a player, I want my equipped wand/staff, robe, and hat to determine my mage's stats, and to navigate cleanly between the hub and stages with tactile visual feedback, so that gameplay slices integrate reliably.*
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Gear-driven stat calculation updates cleanly from equipped items
    Given a mage with base stats (100 HP, 10.0 spell power, 0.0 defence, 1.0 cast speed)
    When MageStats.compute_from_gear() evaluates equipped Weapon, Robe, and Hat resources
    Then total MageStats equals the base floor plus valid slot bonuses with clamped cast speed

  Scenario: Mismatched or null gear entries fail gracefully without corrupting stats
    Given an equipped gear dictionary containing a null entry or a slot mismatch
    When MageStats.compute_from_gear() is invoked
    Then invalid entries are safely ignored and base or valid gear totals remain intact

  Scenario: App shell switches cleanly between Hub and Stage scenes
    Given Main is mounted with an active Hub scene inside SceneContainer
    When GameEvents.stage_requested(1) or navigate_to_stage(1) is triggered
    Then the previous child scene is freed and the Stage 1 scene is mounted cleanly
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture with shared pure contracts (`res://shared/`)
* **Target Layer / Slice:** `shared/autoload/`, `shared/models/`, `shared/juice/`, and root app router (`main.tscn` / `main.gd`)
* **State & Runtime Flow:** Autoload signal bus (`GameEvents`) coordinates cross-slice navigation (`hub_requested`, `stage_requested`) and domain notifications without tight node coupling; `Main` swaps child scenes inside `SceneContainer`.
* **Data & Storage Contract:** Pure `Resource` models (`GearItemResource`, `MageStats`, `SpellResource`) using `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` for runtime template isolation; no disk I/O in this slice.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 strict static typing (`Array[T]`, `Dictionary[K, V]`, `@export`, `@onready`, `Callable` signal connections, typed maths helpers `clampf`, `maxf`, `absf`, real-time `create_timer(..., true)` hit-stop, `create_tween()` squash/stretch). Audit verified 2026-11-21 (0 days old).
* **Significant Architectural Decisions:** None — aligns with `docs/ARCHITECTURE.md` and `docs/adr/0003-offline-save-persistence-and-vertical-slices.md`.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English across all comments, docs, and identifiers; `gdlint`/`gdformat` clean; zero `untyped_declaration` / `unsafe_property_access` / `unsafe_method_access` warnings; `GameEvents` script omits `class_name` to prevent Godot 4 autoload shadowing.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `shared/models/gear_item_resource.gd` | Typed `GearItemResource` contract (`GearSlot` enum, stats, deep clone, validation) |
| `[C]` | `shared/models/mage_stats.gd` | Pure `MageStats` resource with `compute_from_gear()`, cooldown maths & deltas |
| `[C]` | `shared/models/spell_resource.gd` | Typed `SpellResource` contract (element, delivery type, validation, scaling) |
| `[C]` | `shared/autoload/game_events.gd` | Global decoupled signal bus (`GameEvents` autoload singleton) |
| `[C]` | `shared/juice/shake_camera_2d.gd` | Trauma-based `ShakeCamera2D` with real-time decay and rest-state snap |
| `[C]` | `shared/juice/juice_helpers.gd` | Feedback tier profiles, overlapping-safe hit-stop, squash/stretch pop, knockback |
| `[M]` | `project.godot` | Register `GameEvents="*res://shared/autoload/game_events.gd"` under `[autoload]` |
| `[M]` | `main.tscn` | Add `SceneContainer` (`Node2D`) child under `Main` |
| `[M]` | `main.gd` | Hub/stage router connecting `GameEvents` navigation signals and mounting routes |
| `[C]` | `tests/unit/test_app_shell_contracts.gd` | Headless unit & scene router tests extending `TestSuite` |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Data Models & Schemas

```gdscript
class_name GearItemResource extends Resource
enum GearSlot { WEAPON, ROBE, HAT }
@export var id: StringName = &""
@export var display_name: String = ""
@export var slot: GearSlot = GearSlot.WEAPON
@export var bonus_health: int = 0
@export var bonus_spell_power: float = 0.0
@export var bonus_defence: float = 0.0
@export var cast_speed_multiplier: float = 1.0
func clone_deep() -> GearItemResource
func is_valid() -> bool

class_name MageStats extends Resource
const BASE_MAX_HEALTH: int = 100
const BASE_SPELL_POWER: float = 10.0
const BASE_DEFENCE: float = 0.0
const BASE_CAST_SPEED_MULTIPLIER: float = 1.0
const MIN_CAST_SPEED_MULTIPLIER: float = 0.25
const MAX_CAST_SPEED_MULTIPLIER: float = 3.0
@export var max_health: int
@export var spell_power: float
@export var defence: float
@export var cast_speed_multiplier: float
static func compute_from_gear(equipped: Dictionary[int, GearItemResource]) -> MageStats
func compute_effective_cooldown(base_cooldown_sec: float) -> float
func delta_against(other: MageStats) -> Dictionary[StringName, float]

class_name SpellResource extends Resource
const DELIVERY_PROJECTILE: StringName = &"projectile"
const DELIVERY_AOE: StringName = &"aoe"
const DELIVERY_BEAM: StringName = &"beam"
const VALID_DELIVERY_TYPES: Array[StringName] = [DELIVERY_PROJECTILE, DELIVERY_AOE, DELIVERY_BEAM]
@export var id: StringName = &""
@export var display_name: String = ""
@export var element: StringName = &""
@export var base_damage: float = 0.0
@export var cooldown_sec: float = 0.5
@export var delivery_type: StringName = DELIVERY_PROJECTILE
@export var is_fused: bool = false
func clone_deep() -> SpellResource
func is_valid() -> bool
func compute_scaled_damage(stats: MageStats) -> float
```

### 4.2 Services & Logic Functions

| File | Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- | :--- |
| `shared/models/mage_stats.gd` | `MageStats.compute_from_gear` | `(equipped: Dictionary[int, GearItemResource]) -> MageStats` | Pure derivation from base floor + valid equipped gear slots |
| `shared/juice/juice_helpers.gd` | `JuiceHelpers.get_tier_profile` | `(tier: StringName) -> Dictionary` | Returns trauma, hit-stop duration, and particle count range per tier |
| `shared/juice/juice_helpers.gd` | `JuiceHelpers.trigger_hit_stop` | `(tree: SceneTree, duration_sec: float = 0.06, time_scale: float = 0.05) -> void` | Real-time hit-stop safe under overlapping calls (newest restores `1.0`) |
| `shared/juice/juice_helpers.gd` | `JuiceHelpers.apply_squash_pop` | `(node: Node2D, stretch_scale: Vector2 = Vector2(1.3, 0.7), duration_sec: float = 0.18, existing_tween: Tween = null) -> Tween` | Kills prior tween and springs node scale back to `Vector2.ONE` |
| `shared/juice/juice_helpers.gd` | `JuiceHelpers.compute_knockback_velocity` | `(source_pos: Vector2, target_pos: Vector2, force: float, upward_lift: float = -120.0) -> Vector2` | Computes directional horizontal knockback with optional vertical lift |

### 4.3 State, Handlers & Presentation Interfaces

| File | Component / Handler | Signature / Props / State | State Transitions & Events |
| :--- | :--- | :--- | :--- |
| `shared/autoload/game_events.gd` | `GameEvents` (`Node`) | Signals: `gear_equipped`, `stats_recalculated`, `spell_cast_requested`, `spell_cast`, `spell_fused`, `currency_changed`, `stage_requested`, `hub_requested`, `stage_completed`, `boss_defeated`, `player_defeated`, `feedback_requested`, `save_requested`, `save_loaded` | Decoupled cross-slice event bus |
| `shared/juice/shake_camera_2d.gd` | `ShakeCamera2D` | `add_trauma(amount: float) -> void`, `step_shake(dt: float) -> void` | Decays trauma in real time and resets `offset`/`rotation` at rest |
| `main.gd` | `Main` (`Node2D`) | `enum Route { HUB, STAGE }`, `register_route()`, `navigate_to_hub()`, `navigate_to_stage()`, `get_active_scene()` | Mounts Hub or Stage scene into `SceneContainer` cleanly |

---

## 5. Step-by-Step Technical Execution

### Step 5.1: Data Layer & Domain Models
* **Target File(s):** `shared/models/gear_item_resource.gd`, `shared/models/mage_stats.gd`, `shared/models/spell_resource.gd`
* **Specification:**
  * Define strongly typed `Resource` classes with `@export` properties, `clone_deep()` wrappers around `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)`, and `is_valid()` boundary checks.
  * Implement pure `MageStats.compute_from_gear()` summing base stats and valid slot-matched gear items.
* **Edge Cases & Failure Handling:**
  * Null entries or mismatched `slot` keys in `equipped` dictionary are ignored safely.
  * `max_health` clamped to `>= 1`, `spell_power` and `defence` clamped to `>= 0.0`, `cast_speed_multiplier` clamped to `[0.25, 3.0]`.
  * Invalid `delivery_type` or negative damage/cooldown rejected by `SpellResource.is_valid()`.

### Step 5.2: Shared Signal Bus & Game-Feel Helpers
* **Target File(s):** `shared/autoload/game_events.gd`, `project.godot`, `shared/juice/shake_camera_2d.gd`, `shared/juice/juice_helpers.gd`
* **Specification:**
  * Define typed signals on `GameEvents` (omitting `class_name`) and register autoload in `project.godot`.
  * Implement `ShakeCamera2D` with `ignore_rotation = false`, real-time trauma decay (`dt / maxf(Engine.time_scale, 0.0001)`), and exact rest snap.
  * Implement `JuiceHelpers` with monotonic hit-stop ID token so overlapping freezes restore `Engine.time_scale = 1.0` only on the latest freeze.
* **Edge Cases & Failure Handling:**
  * Guard `tree == null` and `duration_sec <= 0.0` in `trigger_hit_stop`.
  * Guard coincident `source_pos == target_pos` in `compute_knockback_velocity` (default rightwards normal).

### Step 5.3: Hub & Stage Router Shell
* **Target File(s):** `main.tscn`, `main.gd`
* **Specification:**
  * Add `SceneContainer` (`Node2D`) to `main.tscn`.
  * Connect `GameEvents.hub_requested` and `GameEvents.stage_requested` in `_ready()`, disconnect cleanly in `_exit_tree()`, and provide fallback placeholder scenes when route factories are not yet registered by downstream slices.
* **Plain-Language & Usability Check:**
  * Placeholder view names and labels use UK English and clear status identifiers for headless verification.

---

## 6. System & Data Flow

```mermaid
sequenceDiagram
    autonumber
    participant Caller as Feature Slice / Test
    participant Bus as GameEvents (Autoload)
    participant Router as Main (SceneContainer Router)
    participant Stats as MageStats / Resources

    Caller->>Stats: compute_from_gear(equipped_slots)
    Stats-->>Caller: Derived MageStats
    Caller->>Bus: emit stats_recalculated(stats)
    Caller->>Bus: emit stage_requested(1)
    Bus->>Router: _on_stage_requested(1)
    Router->>Router: Clear previous SceneContainer child & mount Stage 1
```

---

## 7. Testing & TDD Verification Hooks

Conforms to test frameworks and boundaries defined in `docs/TEST-PLAN.md`:

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_app_shell_contracts.gd` | Unit / Component | Missing classes (`GearItemResource`, `MageStats`, `SpellResource`, `ShakeCamera2D`, `JuiceHelpers`) & missing `GameEvents` / router methods | **Given** RPG contracts, juice helpers, and `Main` scene, **When** unit & scene router tests execute headlessly, **Then** stat derivation, trauma decay, overlapping hit-stop, signal emission, and route transitions all pass cleanly |

---

## 8. Rollout, PR & Post-Merge Cleanup Checklist

1. **Branch Name:** `feat/app-shell-contracts`
2. **Pre-Merge Gates:**
   - [ ] Red phase test confirmed failing first (`sdlc-write-tests app-shell-contracts`).
   - [ ] Minimal clean code satisfies all tests (Green phase, using `sdlc-bug-hunt` on any unexpected failure).
   - [ ] Full regression suite passes (100% green).
   - [ ] Static analysis, typechecker, and linter pass with zero errors/warnings.
   - [ ] `docs/ROADMAP.md` marked `- [x] [app-shell-contracts]` with updated progress counter.
   - [ ] PR raised to trigger `.github/workflows/ci.yml` and audited via `sdlc-code-review`.
3. **Post-Merge Cleanup:**
   - [ ] Switched to `main`, pulled latest, and deleted `feat/app-shell-contracts`.
   - [ ] Verified CD run/deployment (N/A for `Prototype` tier; verify `ci.yml` on `main`).
   - [ ] **Deleted this temporary `docs/FEATURE-PLAN.md` file.**
   - [ ] Executed `sdlc-update-docs` on `main` so canonical docs remain 100% synchronised.
