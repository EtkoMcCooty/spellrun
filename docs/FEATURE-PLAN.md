> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [stages-bosses-slice] Two Sidescrolling Stages & Escalating Bosses

> **Task Slug:** `[stages-bosses-slice]`  
> **Branch:** `feat/stages-bosses-slice`  
> **Milestone:** Milestone 2: Core RPG Loop — Gear Buildcraft, Spell Fusion & Stage/Boss Combat  
> **Status:** Planning  
> **Created:** 2026-11-22  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** None required (implements `features/stages/`, `features/bosses/`, `TileMapLayer`, and `@abstract BossBase` as specified in `docs/ARCHITECTURE.md` and `docs/RESEARCH.md`)

---

## 1. Objective & PRD Alignment

Deliver the playable two-stage sidescrolling combat loop (`features/stages/` and `features/bosses/`) with `TileMapLayer` terrain layouts, progressive enemy waves, an `@abstract BossBase` contract powering Stage 1 Boss (*Stone Warden*) and multi-phase Stage 2 Boss (*Archon Sovereign*), currency and gear drop rewards, and clean Victory / Retry outcome flows that never corrupt offline save state.

* **Linked User Story:** *As a player, I want to battle through 2 distinct 2D stages culminating in escalating boss fights so that I can test my gear and fused spells.* (`docs/PRD.md`, Feature 4)
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Stage 1 enemy waves lead to Boss 1 and unlock Stage 2 on victory
    Given the player enters Stage 1 with starter gear and spells
    When all Stage 1 enemy waves and Stage 1 Boss ("stone_warden") are defeated
    Then StageController emits stage_completed(1, rewards) with currency and "wand_storm"
    And GameEvents.stage_completed unlocks Stage 2 in SaveManager without corrupting save data

  Scenario: Stage 2 escalates with a multi-phase Boss 2
    Given the player enters Stage 2 and fights Boss 2 ("archon_sovereign")
    When Boss 2 health drops to or below 50%
    Then Boss 2 transitions from Phase 1 to Phase 2 with escalated attack cadence and patterns

  Scenario: Player defeat offers clean retry without save corruption
    Given the player is battling enemies or a boss in Stage 1 or Stage 2
    When the player's health reaches 0
    Then PlayerMage emits defeated and StageController presents a Retry / Hub overlay
    And retrying cleanly resets stage enemies, boss, and player health without altering saved progression
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`features/stages/` + `features/bosses/`), plus minimal player damage contract extension in `features/player/player_mage.gd`.
* **Target Layer / Slice:** `features/stages/`, `features/bosses/`, `assets/tiles/`, `assets/sprites/`.
* **State & Runtime Flow:** `StageController` drives wave spawning (`Wave 1` -> `Wave 2` -> `Boss`), wires `PlayerMage` + `SpellCaster` + `TouchHUD`, tracks earned wave/boss rewards, emits `GameEvents.currency_changed`, `GameEvents.boss_defeated`, `GameEvents.stage_completed`, and `GameEvents.save_requested` on victory, and displays an outcome overlay on victory or defeat.
* **Data & Storage Contract:** `StageConfig` (`Resource`) `.tres` files, `TileSet` `.tres` generated via `tools/make_stage_tileset.gd`, and `GameEvents` signals persisted by `SaveManager`.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 (`@abstract` class & methods, `TileMapLayer`, `CharacterBody2D` + zero-arg `move_and_slide()`, `create_tween()`, `Callable` signals), Blender 5.3.0 MCP for sprite/tile sheets.
* **Significant Architectural Decisions:** None — aligns with `docs/ARCHITECTURE.md` and `docs/RESEARCH.md`.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy (`initialise`, `armour`, `defence`), `gdlint`/`gdformat` clean, `check_godot_project.py` clean, headless `TestSuite` without bare `assert()`.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `assets/tiles/stage_tilesheet.png` | Blender MCP 4-tile terrain sheet (`256x64`) |
| `[C]` | `assets/sprites/enemies_bosses_sheet.png` | Blender MCP 4-frame enemy & boss sheet (`256x64`) |
| `[C]` | `tools/make_stage_tileset.gd` | Headless `TileSet` `.tres` generator script |
| `[C]` | `features/stages/stage_tileset.tres` | Shared `TileSet` with collision polygons |
| `[M]` | `features/player/player_mage.gd` | Add `apply_damage()`, dodge/hurt i-frames, `health_changed`/`defeated`, `reset_for_stage()` |
| `[C]` | `features/bosses/boss_base.gd` | `@abstract BossBase` (`CharacterBody2D`) state machine & phase contract |
| `[C]` | `features/bosses/boss_attack_projectile.gd` | Enemy/boss projectile targeting `PlayerMage` |
| `[C]` | `features/bosses/boss_attack_projectile.tscn` | Projectile scene |
| `[C]` | `features/bosses/stage_1_boss.gd` | `Stage1Boss` (*Stone Warden*) telegraphed lunge & shockwave |
| `[C]` | `features/bosses/stage_1_boss.tscn` | Stage 1 Boss scene |
| `[C]` | `features/bosses/stage_2_boss.gd` | `Stage2Boss` (*Archon Sovereign*) multi-phase escalated boss |
| `[C]` | `features/bosses/stage_2_boss.tscn` | Stage 2 Boss scene |
| `[C]` | `features/stages/stage_config.gd` | Typed `StageConfig` `Resource` |
| `[C]` | `features/stages/stage_1_config.tres` | Stage 1 wave & reward configuration |
| `[C]` | `features/stages/stage_2_config.tres` | Stage 2 wave & reward configuration |
| `[C]` | `features/stages/stage_enemy.gd` | Sidescrolling enemy AI (`CharacterBody2D`) with contact damage & drops |
| `[C]` | `features/stages/stage_enemy.tscn` | Stage enemy scene |
| `[C]` | `features/stages/stage_controller.gd` | Wave progression, boss spawn, rewards, retry/victory overlay controller |
| `[C]` | `features/stages/stage_1.tscn` | Stage 1 `TileMapLayer` level + player + HUD + outcome UI |
| `[C]` | `features/stages/stage_2.tscn` | Stage 2 `TileMapLayer` level + player + HUD + outcome UI |
| `[C]` | `tests/unit/test_stages_bosses_slice.gd` | Unit, boss phase/telegraph, stage wave/reward, & retry flow tests |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Abstract Boss Contract (`features/bosses/boss_base.gd`)

```gdscript
@abstract
class_name BossBase
extends CharacterBody2D

enum BossState { IDLE, TELEGRAPH, ATTACK, RECOVER, DEFEATED }

signal health_changed(current_hp: int, max_hp: int)
signal phase_changed(new_phase: int)
signal telegraph_started(attack_name: StringName, duration_sec: float)
signal boss_defeated(boss_id: StringName, rewards: Dictionary)

@abstract func get_boss_id() -> StringName
@abstract func get_reward_bundle() -> Dictionary
@abstract func _perform_telegraphed_attack(target: Node2D) -> void
@abstract func _on_phase_changed(new_phase: int) -> void

func apply_damage(amount: float, _element: StringName = &"arcane", source_pos: Vector2 = Vector2.ZERO) -> int
func step_boss(delta: float, target: Node2D) -> void
```

### 4.2 Stage Controller & Progression (`features/stages/stage_controller.gd`)

| Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- |
| `StageController.start_stage` | `func start_stage() -> void` | Resets player, clears active enemies/boss, spawns Wave 1 |
| `StageController.retry_stage` | `func retry_stage() -> void` | Resets stage state and hides outcome overlay without saving failure |
| `StageController._on_enemy_defeated` | `func _on_enemy_defeated(enemy: StageEnemy, reward_currency: int) -> void` | Accumulates currency, advances wave or spawns Boss |
| `StageController._on_boss_defeated` | `func _on_boss_defeated(boss_id: StringName, rewards: Dictionary) -> void` | Emits `GameEvents.boss_defeated`, `stage_completed`, `currency_changed`, `save_requested`, shows Victory UI |
| `StageController._on_player_defeated` | `func _on_player_defeated() -> void` | Emits `GameEvents.player_defeated`, shows Defeat/Retry UI |

---

## 5. Testing & TDD Verification Hooks

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_stages_bosses_slice.gd` | Unit / Boss | Missing `BossBase` / `Stage1Boss` / `Stage2Boss` | **Given** `Stage1Boss` & `Stage2Boss`, **When** damaged below 50% HP & stepped, **Then** Boss 1 telegraphs attacks, Boss 2 enters Phase 2, and defeat emits reward bundle |
| `tests/unit/test_stages_bosses_slice.gd` | Unit / Player | Missing `PlayerMage.apply_damage` | **Given** `PlayerMage`, **When** damaged while idle vs dodging, **Then** defence mitigates damage, dodge grants i-frames, and 0 HP emits `defeated` |
| `tests/unit/test_stages_bosses_slice.gd` | Integration / Stage | Missing `StageController` / `stage_1.tscn` / `stage_2.tscn` | **Given** `stage_1.tscn` & `stage_2.tscn` with `TileMapLayer`, **When** waves + boss cleared or player defeated and retried, **Then** rewards emit cleanly on victory and retry resets cleanly |
