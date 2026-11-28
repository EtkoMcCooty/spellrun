> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [spell-loadout-slice] Dedicated Spells Tab & Active Spell Equipping

> **Task Slug:** `[spell-loadout-slice]`  
> **Branch:** `feat/spell-loadout-slice`  
> **Milestone:** Milestone 4: Hub UI Overhaul & Spell Loadout (v1.1.0)  
> **Status:** In Progress  
> **Created:** 2026-11-28  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** None required  

---

## 1. Objective & PRD Alignment

Deliver a dedicated **Spells** tab (`SpellLoadoutPanel`) inside `HubScreen` (`Stages | Gear Loadout | Spells | Spell Fusion`) so players can browse every unlocked base and fused spell, inspect its element and combat statistics, and freely equip or swap spells across Active Slot 1 and Active Slot 2. Loadout changes emit `GameEvents.spell_equipped` and `GameEvents.save_requested`, persist via `SaveProfile` v2 (`user://save_data.json`), and carry directly into Stage 1 and Stage 2 combat.

* **Linked User Story:** *As a mobile player, I want to view all of my unlocked spells (base and fused) and freely equip them into my active combat slots so that I can customise my mage's spell loadout before entering a stage.*
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Feature: Spell Loadout & Active Spell Equipping
    Scenario: Player equips any unlocked spell into an active slot
      Given the player has unlocked base and/or fused spells in their SaveProfile
      When the player selects an unlocked spell in the Spells tab and assigns it to Active Slot 1 or Slot 2
      Then the active slot updates immediately with the spell's name, element, and stats
      And the updated loadout persists to "user://save_data.json" and carries into Stage 1 and Stage 2 combat

    Scenario: Duplicate or invalid spell assignment is handled cleanly
      Given Spell A is already equipped in Slot 1
      When the player assigns Spell A to Slot 2 or attempts to equip a locked spell
      Then locked spells cannot be equipped
      And slot assignment swaps cleanly or prevents duplicate slot corruption without errors
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`res://features/combat_spells/` + `res://features/hub/` routing via `res://shared/autoload/game_events.gd`)
* **Target Layer / Slice:** `features/combat_spells/spell_loadout_panel.gd`, `features/combat_spells/spell_loadout_panel.tscn`, `features/hub/hub_screen.gd`, `features/hub/hub_screen.tscn`
* **State & Runtime Flow:** `HubScreen` hydrates `SpellLoadoutPanel` and `SpellFusionPanel` from `SaveProfile` dictionaries, routes `&"spells"` tab selection, and keeps `SpellBook` instances synchronised via `GameEvents.spell_equipped`, `GameEvents.spell_fused`, and `GameEvents.save_loaded`.
* **Data & Storage Contract:** Reuses existing `SaveProfile` v2 (`unlocked_spell_ids`, `equipped_spell_ids`, `SpellResource.MAX_ACTIVE_SLOTS = 2`) and `SpellBook.equip_spell_to_slot()` swap/validation logic; zero schema migration required.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 strict static typing (`Array[T]`, `Dictionary[K, V]`, `@onready`, `Callable` connections, `offset_transform_scale` container-safe pop feedback, `SafeAreaHelpers`), `gdtoolkit==4.5.0` (`gdlint`/`gdformat`), audited 2026-11-21 (fresh within 14-day TTL).
* **Significant Architectural Decisions:** None — aligns with existing `docs/ARCHITECTURE.md` Section 3.2.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy (`customise`, `initialised`, `synchronised`), `>= 48x48px` touch targets, `SafeAreaHelpers`, deep cloning on emitted `SpellResource` payloads, and `queue_free()` cleanup on dynamic controls.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `features/combat_spells/spell_loadout_panel.gd` | `SpellLoadoutPanel` controller, `SpellBook` hydration, equip/swap actions, and `GameEvents` sync |
| `[C]` | `features/combat_spells/spell_loadout_panel.tscn` | Landscape responsive `Control` layout with `SafeMargin`, active slot buttons, spell scroll list, and equip controls |
| `[M]` | `features/hub/hub_screen.tscn` | Add `SpellsTabButton` to `NavTabs` and embed `SpellLoadoutPanel` under `BodyStack` |
| `[M]` | `features/hub/hub_screen.gd` | Route `&"spells"` tab, hydrate `spells_panel`, and keep `spells_panel`, `fusion_panel`, and `_last_profile` synchronised |
| `[C]` | `tests/unit/test_spell_loadout_slice.gd` | Headless unit, component, cross-slice sync, persistence, and responsive layout tests |
| `[M]` | `docs/ROADMAP.md` | Mark `[spell-loadout-slice]` complete (`9 / 10`, `90%`) |
| `[M]` | `CHANGELOG.md` | Plain-language user entry under `## [Unreleased]` |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Data Models & Schemas

```text
// Existing contracts reused unchanged:
SpellResource { id: StringName, display_name: String, element: StringName, base_damage: float, cooldown_sec: float, delivery_type: StringName, is_fused: bool }
SpellBook { MAX_ACTIVE_SLOTS = 2, register_fused_defaults(), unlock_spell(), equip_spell_to_slot(), get_equipped_spell(), apply_save_dictionary() }
SaveProfile (v2) { unlocked_spell_ids: Array[String], equipped_spell_ids: Array[String] }
```

### 4.2 Services & Logic Functions

| File | Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- | :--- |
| `features/combat_spells/spell_loadout_panel.gd` | `SpellLoadoutPanel.setup` | `setup(p_book: SpellBook = null) -> void` | Attaches or creates a full `SpellBook` (base + fused spells) and refreshes UI |
| `features/combat_spells/spell_loadout_panel.gd` | `SpellLoadoutPanel.apply_save_dictionary` | `apply_save_dictionary(profile_dict: Dictionary) -> void` | Hydrates `SpellBook` from a `SaveProfile` dictionary and selects a default spell |
| `features/combat_spells/spell_loadout_panel.gd` | `SpellLoadoutPanel.select_spell` | `select_spell(spell_id: StringName) -> void` | Updates `selected_spell_id`, refreshes detail panel and equip button states, emits `spell_selected` |
| `features/combat_spells/spell_loadout_panel.gd` | `SpellLoadoutPanel.equip_spell_to_slot` | `equip_spell_to_slot(slot_index: int, spell_id: StringName = &"") -> bool` | Equips/swaps an unlocked spell into Slot 0 or Slot 1, refreshes UI, emits `loadout_changed` and `GameEvents` |

### 4.3 State, Handlers & Presentation Interfaces

| File | Component / Handler | Signature / Props / State | State Transitions & Events |
| :--- | :--- | :--- | :--- |
| `features/combat_spells/spell_loadout_panel.gd` | `SpellLoadoutPanel` | `signal spell_selected(spell_id: StringName)` / `signal loadout_changed(slot_index: int, spell: SpellResource)` | Listens to `GameEvents.save_loaded`, `spell_fused`, `spell_equipped`; emits `spell_equipped` and `save_requested` |
| `features/hub/hub_screen.gd` | `HubScreen` | `spells_tab_button: Button`, `spells_panel: SpellLoadoutPanel`, `show_tab(&"spells")` | Switches visible panel to `SpellLoadoutPanel` and keeps `spells_panel.spell_book` & `fusion_panel.spell_book` aligned |

---

## 5. Step-by-Step Technical Execution

### Step 5.1: Presentation & Controller (`SpellLoadoutPanel`)
* **Target File(s):** `features/combat_spells/spell_loadout_panel.tscn`, `features/combat_spells/spell_loadout_panel.gd`
* **Specification:**
  * Build a landscape `Control` layout with `SafeMargin` (`MIN_EDGE_MARGIN = 24`), `HeaderRow` (`TitleLabel`, `UnlockedCountLabel`), `ActiveSlotsRow` (`Slot0Button`, `Slot1Button`), and `ContentColumns` (`SpellListScroll/SpellListContainer` on the left; `DetailColumn` with `DetailNameLabel`, `DetailMetaLabel`, `DetailStatsLabel`, `StatusLabel`, `EquipSlot0Button`, `EquipSlot1Button` on the right).
  * Enforce `custom_minimum_size >= Vector2(48, 48)` on all interactive buttons, `clip_text = true` with ellipsis on dynamic spell list buttons, and `offset_transform_scale` tween feedback on equips.
* **Edge Cases & Failure Handling:**
  * Locked spells remain visible for discovery but show `[Locked]` and disable `EquipSlot0Button` / `EquipSlot1Button`; attempting `equip_spell_to_slot()` returns `false` with status feedback.
  * Equipping a spell already active in the other slot cleanly swaps slots via `SpellBook.equip_spell_to_slot()` with zero duplicate slots.
  * Invalid slot indices (`< 0` or `>= 2`) return `false` cleanly.

### Step 5.2: Sanctuary Hub Integration
* **Target File(s):** `features/hub/hub_screen.tscn`, `features/hub/hub_screen.gd`
* **Specification:**
  * Insert `SpellsTabButton` (`Spells`, `120x48`) between `GearTabButton` and `FusionTabButton` and embed `SpellLoadoutPanel` in `BodyStack`.
  * Hydrate `spells_panel` on `hydrate_from_profile()`, route `show_tab(&"spells")`, prefer `spells_panel.spell_book` in `_get_equipped_spell_names()`, and sync both `spells_panel.spell_book` and `fusion_panel.spell_book` on `_on_spell_equipped()`.
* **Plain-Language & Usability Check:**
  * Use clear UK English labels and status messages throughout.

---

## 6. System & Data Flow

```mermaid
sequenceDiagram
    autonumber
    actor Player as Player
    participant Hub as HubScreen
    participant Spells as SpellLoadoutPanel
    participant Book as SpellBook
    participant Bus as GameEvents
    participant Save as SaveManager

    Player->>Hub: Tap "Spells" tab
    Hub->>Spells: show_tab(&"spells") & refresh_ui()
    Player->>Spells: Select unlocked spell & tap "Equip Slot 2"
    Spells->>Book: equip_spell_to_slot(1, spell_id)
    Book-->>Spells: true (swapped if previously in Slot 1)
    Spells->>Bus: emit spell_equipped(1, spell.clone_deep())
    Spells->>Bus: emit save_requested()
    Bus->>Save: update equipped_spell_ids & write user://save_data.json
    Bus->>Hub: _on_spell_equipped(1, spell) -> sync fusion_panel & summary
```

---

## 7. Testing & TDD Verification Hooks

Conforms to test frameworks and boundaries defined in `docs/TEST-PLAN.md`:

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_spell_loadout_slice.gd` | Unit & Component | Missing `spell_loadout_panel.tscn` / `.gd` and `SpellsTabButton` | **Given** unlocked base & fused spells, **When** equipping/swapping into Slot 0 or 1, **Then** slots update, locked spells are blocked, and `GameEvents` fires |
| `tests/unit/test_spell_loadout_slice.gd` | Cross-Slice & Persistence | Missing `HubScreen.spells_panel` or broken save sync | **Given** isolated `main.tscn` + `user://test_spell_loadout_save.json`, **When** equipping `arcane_nova` in Hub and reloading into Stage 1, **Then** Stage 1 player `SpellBook` has `arcane_nova` in Slot 1 |
| `tests/unit/test_spell_loadout_slice.gd` | Layout & Touch Targets | Missing scene or viewport overflow / `< 48px` buttons | **Given** `1280x720` and `1536x720` `SubViewport`s, **When** `Spells` tab is shown, **Then** all visible controls stay enclosed and buttons are `>= 48x48px` |

---

## 8. Rollout, PR & Post-Merge Cleanup Checklist

1. **Branch Name:** `feat/spell-loadout-slice`
2. **Pre-Merge Gates:**
   - [ ] Red phase test confirmed failing first (`sdlc-write-tests spell-loadout-slice`).
   - [ ] Minimal clean code satisfies all tests (Green phase, using `sdlc-bug-hunt` on any unexpected failure).
   - [ ] Full regression suite passes (100% green).
   - [ ] Static analysis, typechecker, and linter pass with zero errors/warnings.
   - [ ] `docs/ROADMAP.md` marked `- [x] [spell-loadout-slice]` with updated progress counter.
   - [ ] PR raised to trigger `.github/workflows/ci.yml` and audited via `sdlc-code-review`.
3. **Post-Merge Cleanup:**
   - [ ] Switched to `main`, pulled latest, and deleted `feat/spell-loadout-slice`.
   - [ ] Verified CD run/deployment (`Project Tier: Production`).
   - [ ] **Deleted this temporary `docs/FEATURE-PLAN.md` file.**
   - [ ] Executed `sdlc-update-docs` on `main` so canonical docs remain 100% synchronised.
