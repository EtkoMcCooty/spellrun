> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [hub-ui-overhaul] Light-Blue & White Arcane Sanctuary Hub UI Overhaul

> **Task Slug:** `[hub-ui-overhaul]`  
> **Branch:** `feat/hub-ui-overhaul`  
> **Milestone:** Milestone 4: Hub UI Overhaul & Spell Loadout (v1.1.0)  
> **Status:** In Progress  
> **Created:** 2026-11-28  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** None required  

---

## 1. Objective & PRD Alignment

Replace the unstyled dark prototype Sanctuary Hub with a cohesive, modern **light-blue and white arcane** visual system (`res://shared/theme/arcane_theme.tres`) featuring card-based panels, rounded `StyleBoxFlat` buttons, a currency pill badge, clear active-tab navigation, high-contrast deep-navy typography, and tactile `offset_transform_scale` feedback across `HubScreen` (`Stages`, `Gear`, `Spells`, `Fusion`) and `UpdatePromptDialog` — while keeping safe-area margins and `>= 48x48px` touch targets intact. In-stage `TouchHUD` and stage overlays remain deferred.

* **Linked User Story:** *As a mobile player, I want a modern, polished Sanctuary Hub styled in a bright light-blue and white arcane palette with clear card-based navigation so that the game feels cohesive, magical, and effortless to navigate on touchscreens.*
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Feature: Sanctuary Hub UI Overhaul (Light-Blue & White Arcane Theme)
    Scenario: Player navigates the redesigned Sanctuary Hub
      Given the player launches SpellRun into the Sanctuary Hub on a landscape mobile viewport
      When the hub renders
      Then a shared light-blue and white arcane Theme styles the hub navigation, cards, badges, and buttons with clear active-tab indication and tactile feedback
      And safe-area margins and >= 48x48px touch targets are preserved across "Stages", "Gear", "Spells", and "Fusion"

    Scenario: Visual hierarchy remains legible on compact landscape viewports
      Given a landscape Android screen with cutout safe-area insets
      When switching between "Stages", "Gear", "Spells", and "Fusion"
      Then all text maintains high contrast on frost-white and sky-blue surfaces with zero overlapping or clipped controls
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Shared UI Theme contract (`res://shared/theme/arcane_theme.tres`) inherited across `HubScreen` and its vertical-slice panels.
* **Target Layer / Slice:** `shared/theme/`, `features/hub/`, `features/gear_inventory/`, `features/combat_spells/`, `features/spell_fusion/`, `features/update_checker/`
* **State & Runtime Flow:** `HubScreen.show_tab(tab_name)` swaps visible slice panels, toggles `theme_type_variation` between `&"TabButtonActive"` and `&"TabButton"`, and triggers container-safe `offset_transform_scale` pop feedback.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, `Theme` + `StyleBoxFlat` type variations, `Control.offset_transform_scale` (Godot 4.7+), `SafeAreaHelpers`, `gdtoolkit==4.5.0`, audited 2026-11-21.
* **Significant Architectural Decisions:** None — aligns with `docs/ARCHITECTURE.md` Section 3.4.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy, `>= 48x48px` touch targets, preserved `SafeMargin` and test-referenced node paths (`SafeMargin/MainLayout/ContentColumns/ItemsColumn/ItemListScroll`).

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `shared/theme/arcane_theme.tres` | Shared light-blue & white arcane `Theme` with `StyleBoxFlat` cards, pills, tabs, buttons, and typography |
| `[M]` | `features/hub/hub_screen.tscn` & `.gd` | Frost-blue canvas, `HeaderCard`, `CurrencyBadge`, active-tab indication, `StagesCard`/`SummaryCard`, tactile pops |
| `[M]` | `features/gear_inventory/gear_inventory_panel.tscn` & `.gd` | Inherit/apply `arcane_theme.tres`, card panels (`SlotsCard`, `StatsCard`), `PrimaryButton`, preserved `ItemsColumn/ItemListScroll` path |
| `[M]` | `features/combat_spells/spell_loadout_panel.tscn` & `.gd` | Apply `arcane_theme.tres`, `UnlockedBadge`, `DetailCard`, `PrimaryButton` |
| `[M]` | `features/spell_fusion/spell_fusion_panel.tscn` & `.gd` | Apply `arcane_theme.tres`, `CurrencyBadge`, `PreviewCard`, `PrimaryButton`, container-safe `offset_transform_scale` pop |
| `[M]` | `features/update_checker/update_prompt_dialog.tscn` | Apply `arcane_theme.tres`, `ArcaneCard`, `HeadingLabel`, `PrimaryButton` |
| `[C]` | `tests/unit/test_hub_ui_overhaul.gd` | Theme palette, active-tab variation, card hierarchy, touch-target, and multi-viewport layout tests |
| `[M]` | `docs/ROADMAP.md` | Mark `[hub-ui-overhaul]` complete (`11 / 11`, `100%`) |
| `[M]` | `CHANGELOG.md` | Plain-language UK English entry under `## [Unreleased]` |

---

## 4. Testing & TDD Verification Hooks

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_hub_ui_overhaul.gd` | Theme & Palette | Missing `res://shared/theme/arcane_theme.tres` | **Given** `arcane_theme.tres`, **When** inspected, **Then** frost-white/light-blue StyleBoxes, high-contrast navy text, and all required type variations exist |
| `tests/unit/test_hub_ui_overhaul.gd` | Component & Hub | Dark prototype background / missing active-tab variation | **Given** `HubScreen`, **When** switching across all 4 tabs, **Then** active tab uses `TabButtonActive`, inactive tabs use `TabButton`, and all 4 panels share the arcane theme |
| `tests/unit/test_hub_ui_overhaul.gd` | Multi-Viewport Layout | Off-screen controls or `< 48x48px` touch targets | **Given** `1080x720`, `1280x720`, and `1536x720` `SubViewport`s across all 4 tabs, **When** rendered, **Then** all visible controls fit inside screen and buttons meet `>= 48x48px` |
