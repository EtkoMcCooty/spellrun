> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [spell-fusion-slice] Currency-Driven Spell Fusion Workshop

> **Task Slug:** `[spell-fusion-slice]`  
> **Branch:** `feat/spell-fusion-slice`  
> **Milestone:** Milestone 2: Core RPG Loop — Gear Buildcraft, Spell Fusion & Stage/Boss Combat  
> **Status:** Planning  
> **Created:** 2026-11-22  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** None required (implements `FusionRecipe` and `features/spell_fusion/` as specified in `docs/ARCHITECTURE.md`)

---

## 1. Objective & PRD Alignment

Deliver the currency-driven **Spell Fusion Workshop** vertical slice under `res://features/spell_fusion/`: typed `FusionRecipe` resources, an order-independent `FusionRegistry` with atomic currency validation and deduction, fused `SpellResource` `.tres` definitions, and a landscape-responsive `SpellFusionPanel` UI that previews fusion results, handles insufficient-currency feedback cleanly, unlocks fused spells into `SpellBook`, and lets players equip fused spells into active combat slots.

* **Linked User Story:** *As a player, I want to cast distinct spells and spend currency to fuse spells into new combinations so that I can experiment with elemental synergies.* (`docs/PRD.md`, Feature 3)
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Order-independent spell fusion with sufficient currency
    Given the player has unlocked "firebolt" and "frost_shard" and has 60 currency
    And a fusion recipe exists for ("firebolt", "frost_shard") -> "steam_burst" costing 50 currency
    When the player fuses "frost_shard" and "firebolt"
    Then 50 currency is deducted leaving 10 currency
    And "steam_burst" is unlocked in SpellBook and can be equipped into an active spell slot
    And GameEvents emits currency_changed(10, -50) and spell_fused("steam_burst", 50)

  Scenario: Insufficient currency blocks fusion cleanly
    Given the player has unlocked "firebolt" and "frost_shard" and has 20 currency
    And the recipe costs 50 currency
    When the player attempts to fuse them
    Then fusion is blocked with a clear plain-language status message
    And currency remains 20 and "steam_burst" remains locked

  Scenario: Duplicate fusion prevented once unlocked
    Given "steam_burst" is already unlocked in SpellBook
    When the player attempts to fuse "firebolt" and "frost_shard" again
    Then fusion is blocked without deducting currency
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`res://features/spell_fusion/` + shared `res://shared/` contracts).
* **Target Layer / Slice:** `features/spell_fusion/` (data `.tres`, `FusionRecipe`, `FusionRegistry`, `SpellFusionPanel` scene/script).
* **State & Runtime Flow:** `SpellFusionPanel` holds references to `FusionRegistry`, `SpellBook`, and current `currency_balance`, emits `GameEvents.currency_changed`, `GameEvents.spell_fused`, and `GameEvents.save_requested` on successful fusion, and updates `SpellBook` active slots when equipping fused spells.
* **Data & Storage Contract:** Typed `.tres` resources (`FusionRecipe` + `SpellResource` with `is_fused = true`); persistence handled by existing `SaveManager` listening to `GameEvents.currency_changed` and `GameEvents.spell_fused`.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 strict typing (`Array[T]`, `Dictionary[K, V]`, `@export`, `Callable` signal connections, `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)`), `JuiceHelpers` for tactile UI feedback. Audit freshness verified (1 day old, 2026-11-21).
* **Significant Architectural Decisions:** None — aligns directly with `docs/ARCHITECTURE.md` Section 3.2 (`FusionRecipe`) and `GameEvents.spell_fused` / `GameEvents.currency_changed`.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy (`initialise`, `colour`, `catalogue`), `gdlint`/`gdformat` clean, headless `TestSuite` without bare `assert()`, `res://` read-only.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `features/spell_fusion/fusion_recipe.gd` | `FusionRecipe` typed `Resource` contract |
| `[C]` | `features/spell_fusion/fusion_registry.gd` | Order-independent recipe lookup & atomic fusion transaction logic |
| `[C]` | `features/spell_fusion/data/steam_burst.tres` | Fused `SpellResource` (`firebolt` + `frost_shard`) |
| `[C]` | `features/spell_fusion/data/plasma_lance.tres` | Fused `SpellResource` (`firebolt` + `storm_lance`) |
| `[C]` | `features/spell_fusion/data/glacial_nova.tres` | Fused `SpellResource` (`frost_shard` + `arcane_nova`) |
| `[C]` | `features/spell_fusion/data/tempest_orb.tres` | Fused `SpellResource` (`arcane_nova` + `storm_lance`) |
| `[C]` | `features/spell_fusion/data/recipe_steam_burst.tres` | `FusionRecipe` resource |
| `[C]` | `features/spell_fusion/data/recipe_plasma_lance.tres` | `FusionRecipe` resource |
| `[C]` | `features/spell_fusion/data/recipe_glacial_nova.tres` | `FusionRecipe` resource |
| `[C]` | `features/spell_fusion/data/recipe_tempest_orb.tres` | `FusionRecipe` resource |
| `[C]` | `features/spell_fusion/spell_fusion_panel.gd` | Landscape workshop UI controller & signal wiring |
| `[C]` | `features/spell_fusion/spell_fusion_panel.tscn` | Landscape workshop UI scene |
| `[C]` | `tests/unit/test_spell_fusion_slice.gd` | Unit, transaction, persistence-sync, and UI component tests |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Data Models & Schemas

```gdscript
class_name FusionRecipe
extends Resource

@export var ingredient_a: StringName = &""
@export var ingredient_b: StringName = &""
@export var result_spell: SpellResource = null
@export_range(0, 999999, 1, "or_greater") var currency_cost: int = 0

func is_valid() -> bool
func matches(spell_a: StringName, spell_b: StringName) -> bool
func clone_deep() -> FusionRecipe
```

### 4.2 Services & Logic Functions

| File | Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- | :--- |
| `features/spell_fusion/fusion_registry.gd` | `FusionRegistry.create_with_defaults` | `static func create_with_defaults() -> FusionRegistry` | Loads default `FusionRecipe` `.tres` catalogue |
| `features/spell_fusion/fusion_registry.gd` | `FusionRegistry.register_recipe` | `func register_recipe(recipe: FusionRecipe) -> bool` | Validates & stores cloned recipe by canonical pair key |
| `features/spell_fusion/fusion_registry.gd` | `FusionRegistry.register_spells_into_book` | `func register_spells_into_book(book: SpellBook) -> void` | Registers all fused `result_spell` definitions into `SpellBook` |
| `features/spell_fusion/fusion_registry.gd` | `FusionRegistry.find_recipe` | `func find_recipe(spell_a: StringName, spell_b: StringName) -> FusionRecipe` | Order-independent lookup returning cloned recipe or `null` |
| `features/spell_fusion/fusion_registry.gd` | `FusionRegistry.can_fuse` | `func can_fuse(spell_a: StringName, spell_b: StringName, book: SpellBook, currency_balance: int) -> Dictionary` | Pure validation returning `ok`, `reason`, `recipe` |
| `features/spell_fusion/fusion_registry.gd` | `FusionRegistry.execute_fusion` | `func execute_fusion(spell_a: StringName, spell_b: StringName, book: SpellBook, currency_balance: int) -> Dictionary` | Atomically validates, unlocks `result_spell` in `book`, computes `new_balance` |

### 4.3 State, Handlers & Presentation Interfaces

| File | Component / Handler | Signature / Props / State | State Transitions & Events |
| :--- | :--- | :--- | :--- |
| `features/spell_fusion/spell_fusion_panel.gd` | `SpellFusionPanel` | `func setup(p_registry: FusionRegistry, p_book: SpellBook, p_currency: int) -> void` | Initialises workshop state, registers fused spells, refreshes UI |
| `features/spell_fusion/spell_fusion_panel.gd` | `SpellFusionPanel` | `func select_ingredients(spell_a: StringName, spell_b: StringName) -> void` | Updates selected pair & live preview |
| `features/spell_fusion/spell_fusion_panel.gd` | `SpellFusionPanel` | `func attempt_fusion() -> Dictionary` | Calls `execute_fusion`, updates balance, emits `GameEvents.currency_changed`, `GameEvents.spell_fused`, `GameEvents.save_requested` |
| `features/spell_fusion/spell_fusion_panel.gd` | `SpellFusionPanel` | `func equip_fused_spell(slot_index: int, spell_id: StringName) -> bool` | Equips unlocked fused spell into `SpellBook` slot `0` or `1` |

---

## 5. Step-by-Step Technical Execution

### Step 5.1: Data Layer & Domain Models
* **Target File(s):** `features/spell_fusion/fusion_recipe.gd`, `features/spell_fusion/data/*.tres`
* **Specification:** Implement `FusionRecipe` with `is_valid()` (non-empty distinct `ingredient_a`/`ingredient_b`, valid `result_spell` with `is_fused == true`, `currency_cost >= 0`), order-independent `matches(a, b)`, and `clone_deep()`. Author 4 fused `SpellResource` `.tres` files and 4 `FusionRecipe` `.tres` files.

### Step 5.2: Business Logic & Service Layer
* **Target File(s):** `features/spell_fusion/fusion_registry.gd`
* **Specification:** Canonical pair key (`min_id + "|" + max_id`) ensures `{a, b} == {b, a}`. `can_fuse()` checks recipe existence, both ingredients unlocked in `SpellBook`, `result_spell` not already unlocked, and `currency_balance >= recipe.currency_cost`. `execute_fusion()` never mutates `book` or deducts currency when validation fails.

### Step 5.3: Presentation & Interface
* **Target File(s):** `features/spell_fusion/spell_fusion_panel.gd`, `features/spell_fusion/spell_fusion_panel.tscn`
* **Specification:** Landscape `Control` with `SafeMargin` (`24px` minimum + safe area), currency header, ingredient/recipe selection, preview panel (stats + cost + status feedback), Fuse action button, and Equip to Slot 1 / Slot 2 controls. All copy in UK English.

---

## 6. Testing & TDD Verification Hooks

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_spell_fusion_slice.gd` | Unit / Logic | Missing `FusionRecipe` / `FusionRegistry` symbols | **Given** valid/invalid recipes, **When** `find_recipe` & `can_fuse` called, **Then** order-independent match & validation succeed |
| `tests/unit/test_spell_fusion_slice.gd` | Transaction | Missing `execute_fusion` | **Given** insufficient currency or already unlocked spell, **When** `execute_fusion` called, **Then** balance & `SpellBook` remain unchanged |
| `tests/unit/test_spell_fusion_slice.gd` | Component / UI | Missing `SpellFusionPanel` scene/script | **Given** `SpellFusionPanel` in `SceneTree`, **When** fusing & equipping, **Then** `GameEvents` signals fire and fused spell equips into slot 0/1 |
