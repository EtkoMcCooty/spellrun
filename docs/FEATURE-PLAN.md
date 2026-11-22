> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [e2e-smoke-polish] Cross-Slice E2E Smoke & Android APK Verification

> **Task Slug:** `[e2e-smoke-polish]`  
> **Branch:** `feat/e2e-smoke-polish`  
> **Milestone:** Milestone 3: End-to-End Integration, Android APK Build & Prototype Polish  
> **Status:** Ready for Merge  
> **Created:** 2026-11-22  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** None required (aligns with existing Vertical Slice Architecture and `docs/ARCHITECTURE.md`)

---

## 1. Objective & PRD Alignment

Deliver the final Prototype vertical slice wiring every independently built slice (`shared/`, `save_system`, `gear_inventory`, `spell_fusion`, `combat_spells`, `player`, `touch_hud`, `stages`, `bosses`) through a playable landscape **Hub** (`res://features/hub/`) and `Main` router (`main.gd`). This enables a seamless end-to-end progression loop (Hub → Stage 1 → Boss 1 rewards → Gear Equip → Spell Fusion → Offline Save/Reload → Stage 2 & Boss 2), connects `GameEvents.feedback_requested` to `ShakeCamera2D`, polishes `TouchHUD` spell/cooldown indicators and safe-area margins, adds a deterministic cross-slice E2E headless smoke suite (`tests/smoke/test_e2e_progression_smoke.gd`), updates `CHANGELOG.md`, and verifies Android `.apk` export (`spellrun.apk`).

* **Linked User Story:** *As a mobile player, I want to launch from a clear landscape Hub into Stage 1, earn currency and gear from Boss 1, equip new gear, fuse and equip stronger spells, keep my progress automatically saved offline, and challenge Stage 2 and Boss 2 so that the full mage RPG loop plays smoothly on Android.*
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Complete Cross-Slice Progression Loop (Hub -> Stage 1 -> Gear/Fusion -> Reload -> Stage 2)
    Given a fresh starter profile loaded in Main on the Hub screen
    When the player launches Stage 1, defeats its enemy waves and Stage1Boss
    Then currency rewards and "wand_storm" are persisted to user:// and Stage 2 unlocks
    When the player returns to the Hub, equips "wand_storm", fuses "steam_burst", equips it to Slot 0, and restarts the app
    Then the reloaded Hub restores currency, equipped "wand_storm", equipped "steam_burst", and unlocked Stage 2
    When the player launches Stage 2
    Then PlayerMage inherits upgraded MageStats and SpellCaster casts "steam_burst" against Stage2Boss

  Scenario: Tactile Game Feel & Landscape Safe-Area Polish
    Given an active StageController with PlayerMage, ShakeCamera2D, and TouchHUD
    When GameEvents.feedback_requested is emitted or a spell enters cooldown
    Then ShakeCamera2D receives trauma proportional to the feedback tier and TouchHUD displays equipped spell names and remaining cooldowns cleanly within display safe areas
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`res://features/<slice>/` + `res://shared/` pure contracts)
* **Target Layer / Slice:** `res://features/hub/` (new Hub UI slice), `res://main.gd` (route registration & profile hydration), `res://shared/autoload/game_events.gd`, `res://features/save_system/`, `res://features/spell_fusion/`, `res://features/combat_spells/`, `res://features/touch_hud/`, `res://features/stages/`, `res://tests/smoke/`
* **State & Runtime Flow:** `Main` owns `SaveManager` (`user://save_data.json`) and mounts `HubScreen` or `Stage1`/`Stage2` inside `SceneContainer`, hydrating each mounted scene from `SaveManager.get_profile().to_dictionary()`. Slices communicate exclusively via `GameEvents` signals.
* **Data & Storage Contract:** Versioned `SaveProfile` (`version = 1`) persisted atomically to `user://save_data.json`.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 full static typing (`Array[T]`, `Dictionary[K, V]`), `Callable` signals, `create_tween()`, `VirtualJoystick`, `DisplayServer.get_display_safe_area()`, `gdtoolkit==4.5.0` (`gdlint`/`gdformat`). Audit freshness verified (`2026-11-21`, 1 day old).
* **Significant Architectural Decisions:** None — aligns with existing architecture in `docs/ARCHITECTURE.md` and `docs/adr/`.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy, zero `res://` writes, `user://` test save path isolation, zero bare `assert()` in CI, `is_inside_tree()` / `is_instance_valid()` coroutine guards, no secrets in Git.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `features/hub/hub_screen.tscn` | Landscape Hub UI with Stages, Gear Loadout, and Spell Fusion tabs + mage summary |
| `[C]` | `features/hub/hub_screen.gd` | Hub controller hydrating child panels, gating Stage 2, and routing stage launches |
| `[M]` | `shared/autoload/game_events.gd` | Add `signal spell_equipped(slot_index: int, spell: SpellResource)` |
| `[M]` | `features/save_system/save_manager.gd` | Persist `equipped_spell_ids` on `GameEvents.spell_equipped` |
| `[M]` | `features/spell_fusion/spell_fusion_panel.gd` | Emit `GameEvents.spell_equipped` + `save_requested` when equipping fused/unlocked spells |
| `[M]` | `features/combat_spells/spell_caster.gd` | Register fused spells into `SpellBook` catalogue + add `apply_save_dictionary()` |
| `[M]` | `features/touch_hud/touch_hud.gd` | Display equipped spell names and cooldown timers; polish safe-area responsiveness |
| `[M]` | `features/stages/stage_controller.gd` | Hydrate player/caster/HUD from profile, connect `feedback_requested` to `ShakeCamera2D`, apply `TopBar` safe-area padding |
| `[M]` | `main.gd` | Register default `hub`, `stage_1`, `stage_2` routes and hydrate mounted scenes from `SaveManager` |
| `[C]` | `tests/smoke/test_e2e_progression_smoke.gd` | Cross-slice headless E2E progression, save/reload, game-feel, and HUD scaling smoke tests |
| `[M]` | `docs/ROADMAP.md` | Mark `- [x] [e2e-smoke-polish]` and update progress to `8 / 8 (100%)` |
| `[M]` | `CHANGELOG.md` | Add plain-language user-facing entry under `## [Unreleased]` |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 `GameEvents` (`shared/autoload/game_events.gd`)
```gdscript
@warning_ignore("unused_signal")
signal spell_equipped(slot_index: int, spell: SpellResource)
```

### 4.2 `Main` (`main.gd`), `HubScreen` (`features/hub/hub_screen.gd`), and `StageController` (`features/stages/stage_controller.gd`)

| File | Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- | :--- |
| `main.gd` | `Main` | `_register_default_routes() -> void` | Registers `hub`, `stage_1`, `stage_2` scene factories if not overridden |
| `main.gd` | `Main` | `_transition_to(route: Route, stage_id: int, scene_instance: Node) -> Node` | Hydrates mounted scene via `hydrate_from_profile()` when supported |
| `features/hub/hub_screen.gd` | `HubScreen` | `hydrate_from_profile(profile_dict: Dictionary) -> void` | Hydrates stage unlock buttons, mage summary, `GearInventoryPanel`, and `SpellFusionPanel` |
| `features/hub/hub_screen.gd` | `HubScreen` | `show_tab(tab_name: StringName) -> void` | Switches visible Hub section (`&"stages"`, `&"gear"`, `&"fusion"`) |
| `features/save_system/save_manager.gd` | `SaveManager` | `_on_spell_equipped(slot_index: int, spell: SpellResource) -> void` | Updates `current_profile.equipped_spell_ids` cleanly across slots `0..1` |
| `features/combat_spells/spell_caster.gd` | `SpellCaster` | `apply_save_dictionary(profile: Dictionary) -> void` | Hydrates `spell_book` including fused spells from saved profile |
| `features/touch_hud/touch_hud.gd` | `TouchHUD` | `bind_spell_caster(caster: SpellCaster) -> void` | Updates `Spell1Button` / `Spell2Button` labels & cooldown display |
| `features/stages/stage_controller.gd` | `StageController` | `hydrate_from_profile(profile_dict: Dictionary) -> void` | Applies gear-derived `MageStats` and saved `SpellBook` to `PlayerMage`, `SpellCaster`, and `TouchHUD` |

---

## 5. Step-by-Step Technical Execution

### Step 5.1: Event & Save Contract Synchronisation
* **Target File(s):** `shared/autoload/game_events.gd`, `features/save_system/save_manager.gd`, `features/spell_fusion/spell_fusion_panel.gd`, `features/combat_spells/spell_caster.gd`
* **Specification:**
  * Add `spell_equipped(slot_index: int, spell: SpellResource)` to `GameEvents`.
  * Persist `equipped_spell_ids` in `SaveManager._on_spell_equipped()` with slot bounds (`0 <= slot_index < SpellResource.MAX_ACTIVE_SLOTS`), uniqueness across slots, and unlocked-list guard.
  * Emit `GameEvents.spell_equipped` and `GameEvents.save_requested` from `SpellFusionPanel.equip_fused_spell()`.
  * Ensure `SpellCaster._ensure_spell_book()` registers fused spells via `FusionRegistry.create_with_defaults()` before `apply_save_dictionary()` runs.

### Step 5.2: Hub Slice & Main Router Integration
* **Target File(s):** `features/hub/hub_screen.tscn`, `features/hub/hub_screen.gd`, `main.gd`
* **Specification:**
  * Build responsive landscape `HubScreen` with safe-area margins (`DisplayServer.get_display_safe_area()`), header showing currency & stage status, tab navigation (`Stages`, `Gear`, `Fusion`), Stage 1/2 launch buttons (Stage 2 locked until `highest_unlocked_stage >= 2`), mage stats summary, and embedded `GearInventoryPanel` + `SpellFusionPanel`.
  * Register default `hub`, `stage_1`, `stage_2` factories in `Main._ready()` (respecting external `register_route()` overrides) and call `hydrate_from_profile()` on mounted scenes.

### Step 5.3: Stage Hydration, Game Feel & HUD Polish
* **Target File(s):** `features/stages/stage_controller.gd`, `features/touch_hud/touch_hud.gd`
* **Specification:**
  * Implement `StageController.hydrate_from_profile()` to apply gear-derived `MageStats` to `PlayerMage` and `SpellCaster`, hydrate `SpellBook`, reset player health to full `stats.max_health`, and bind `TouchHUD` to `SpellCaster`.
  * Wire `GameEvents.feedback_requested` in `StageController` to `player.shake_camera.add_trauma(trauma)` using `JuiceHelpers.get_tier_profile(tier)`.
  * Apply safe-area padding to `StageHUD/TopBar`, reset `JuiceHelpers.reset_time_scale()` on stage exit, and display equipped spell names + cooldown timers on `TouchHUD`.

---

## 6. System & Data Flow

```mermaid
sequenceDiagram
    autonumber
    actor Player
    participant Main
    participant Save as SaveManager
    participant Hub as HubScreen
    participant Stage as StageController
    participant Events as GameEvents

    Main->>Save: load_or_init_profile()
    Main->>Hub: mount & hydrate_from_profile(profile)
    Player->>Hub: Launch Stage 1
    Hub->>Events: stage_requested(1)
    Main->>Stage: mount Stage1 & hydrate_from_profile(profile)
    Player->>Stage: Defeat waves & Stage1Boss
    Stage->>Events: currency_changed, stage_completed, save_requested
    Save->>Save: Write user://save_data.json
    Player->>Stage: Return to Hub
    Stage->>Events: hub_requested()
    Main->>Hub: mount & hydrate_from_profile(updated_profile)
    Player->>Hub: Equip wand_storm + Fuse & Equip steam_burst
    Hub->>Events: gear_equipped, spell_fused, spell_equipped, save_requested
    Player->>Hub: Launch Stage 2
    Main->>Stage: mount Stage2 & hydrate_from_profile(updated_profile)
```

---

## 7. Testing & TDD Verification Hooks

Conforms to `docs/TEST-PLAN.md`:

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/smoke/test_e2e_progression_smoke.gd` | E2E Smoke / Integration | Missing `HubScreen`, unmounted placeholder scenes, missing `spell_equipped` persistence, or missing `StageController.hydrate_from_profile` | **Given** isolated `user://test_e2e_save.json` in `Main`, **When** Stage 1 clears, `wand_storm` equips, `steam_burst` fuses & equips, app reloads, and Stage 2 runs, **Then** stats, spells, currency, Stage 2 unlock, trauma shake, and HUD safe-area scaling all verify end-to-end |

---

## 8. Rollout, PR & Post-Merge Cleanup Checklist

1. **Branch Name:** `feat/e2e-smoke-polish`
2. **Pre-Merge Gates:**
   - [ ] Red phase test confirmed failing first (`sdlc-write-tests e2e-smoke-polish`).
   - [ ] Minimal clean code satisfies all tests (Green phase, using `sdlc-bug-hunt` on any unexpected failure).
   - [ ] Full regression suite passes (100% green).
   - [ ] Static analysis, project check, and linter pass with zero errors/warnings.
   - [ ] `docs/ROADMAP.md` marked `- [x] [e2e-smoke-polish]` (`8 / 8` / `100%`) and `CHANGELOG.md` updated.
   - [ ] Android `.apk` export (`spellrun.apk`) verified or exact local/environment prerequisites reported.
   - [ ] PR raised to trigger `.github/workflows/ci.yml` and audited via `sdlc-code-review`.
3. **Post-Merge Cleanup:**
   - [ ] Switched to `main`, pulled latest, and deleted `feat/e2e-smoke-polish`.
   - [ ] Verified post-merge `ci.yml` on `main`.
   - [ ] **Deleted this temporary `docs/FEATURE-PLAN.md` file.**
   - [ ] Executed `sdlc-update-docs` on `main` so canonical docs remain 100% synchronised.
