> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [player-touch-slice] Mage Movement & Landscape Touch HUD

> **Task Slug:** `[player-touch-slice]`  
> **Branch:** `feat/player-touch-slice`  
> **Milestone:** Milestone 1: Core App Shell, Shared Contracts & Offline Save Slice  
> **Status:** In Progress  
> **Created:** 2026-11-21  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** Referenced: `docs/adr/0002-technology-stack-and-runtime.md`, `docs/adr/0003-offline-save-persistence-and-vertical-slices.md` (no new ADR required)

---

## 1. Objective & PRD Alignment

This vertical slice delivers the playable landscape `CharacterBody2D` mage controller (`features/player/`), a Blender-rendered 4-frame `256x64` mage sprite sheet (`assets/sprites/mage_spritesheet.png`), and the responsive landscape mobile touch HUD (`features/touch_hud/`) powered by Godot 4.7's native `VirtualJoystick`, right-hand action buttons, device safe-area margins, and `JuiceHelpers` squash/stretch feedback.

* **Linked User Story:** *As a mobile player, I want responsive landscape touch controls for movement, jumping/dodging, and spell casting so that 2D combat feels crisp and fair.* (`docs/PRD.md` Feature 1)
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Player runs, jumps, lands, and dashes cleanly on 2D terrain
    Given a PlayerMage mounted above a StaticBody2D floor in a landscape stage
    When directional movement, jump, and dodge inputs are triggered
    Then the mage accelerates/decelerates cleanly, jumps only when grounded, dashes with cooldown gating, flips sprite direction, and squashes VisualPivot on landing without scaling the physics body

  Scenario: Landscape touch HUD adapts to safe areas and drives player actions
    Given a TouchHUD CanvasLayer bound to a PlayerMage across 1280x720 and 1536x720 viewports
    When safe-area margins are applied and touch controls (VirtualJoystick, Jump, Dodge, Spell 1, Spell 2) activate
    Then all visible controls stay enclosed inside the screen, VirtualJoystick maps to move_left/move_right, action buttons trigger jump/dodge, and spell buttons emit GameEvents.spell_cast_requested
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`features/player/` and `features/touch_hud/`) decoupling presentation scenes, input handling, and shared RPG state via `GameEvents` and `MageStats`/`JuiceHelpers`.
* **Target Layer / Slice:** `assets/sprites/`, `features/player/`, `features/touch_hud/`, `project.godot` `[input]`, and `tests/unit/test_player_touch_slice.gd`.
* **State & Runtime Flow:** `TouchHUD` drives `Input` actions via native `VirtualJoystick` (`action_left`/`action_right`) and forwards button presses (`JumpButton`, `DodgeButton`, `Spell1Button`, `Spell2Button`) to the bound `PlayerMage` and `GameEvents.spell_cast_requested`; `PlayerMage` executes grounded `CharacterBody2D` physics via `step_movement(delta)` + zero-arg `move_and_slide()` and listens to `GameEvents.stats_recalculated`.
* **Data & Storage Contract:** `PlayerMage` holds `current_stats: MageStats` (updated via `GameEvents.stats_recalculated`) and `current_health: int`; zero direct save disk I/O in this slice.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 static typing, `CharacterBody2D` + `move_and_slide()` + `get_gravity()`, Godot 4.7 native `VirtualJoystick`, `CanvasLayer` + anchored `Control`/`MarginContainer`/`HBoxContainer`, `JuiceHelpers.apply_squash_pop()` on `VisualPivot`, `DisplayServer.get_display_safe_area()`, and Blender `5.3.0` MCP (`execute_blender_code`) sprite-sheet generation.
* **Significant Architectural Decisions:** None — aligns with `docs/ARCHITECTURE.md` and `docs/adr/0002` / `0003`.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy/comments, squash/stretch strictly on `VisualPivot` (never scaling `CharacterBody2D` collision shape), `Signal(bus, &"...")` lookups for `/root/GameEvents` compatibility with `godot` MCP, strict `gdlint`/`gdformat` compliance.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `assets/sprites/mage_spritesheet.png` (+ `.import`) | Blender MCP-rendered 4-frame (`256x64`) mage sprite sheet (Idle, Run, Jump, Dodge) |
| `[M]` | `project.godot` | Register `[input]` actions (`move_left`, `move_right`, `jump`, `dodge`, `cast_spell_1`, `cast_spell_2`) |
| `[C]` | `features/player/player_mage.gd` | `PlayerMage` (`CharacterBody2D`) movement, jump, dodge/dash, knockback, animation & stats sync |
| `[C]` | `features/player/player_mage.tscn` | Player scene (`CharacterBody2D`, `CollisionShape2D`, `VisualPivot/Sprite2D`, `ShakeCamera2D`) |
| `[C]` | `features/touch_hud/touch_hud.gd` | Landscape `TouchHUD` (`CanvasLayer`) controller, safe-area padding, `VirtualJoystick` & buttons |
| `[C]` | `features/touch_hud/touch_hud.tscn` | Responsive HUD scene (`SafeAreaRoot`, `HUDLayout`, `MoveJoystick`, `ActionButtons`) |
| `[C]` | `tests/unit/test_player_touch_slice.gd` | Headless unit & layout test suite covering physics, dodge, stats sync, and HUD containment |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Data Models & Schemas

```gdscript
class_name PlayerMage extends CharacterBody2D
enum State { IDLE, RUN, JUMP, FALL, DODGE }

@export var move_speed: float = 280.0
@export var acceleration: float = 2200.0
@export var friction: float = 2600.0
@export var jump_velocity: float = -480.0
@export var gravity_scale: float = 1.0
@export var dodge_speed: float = 560.0
@export var dodge_duration_sec: float = 0.22
@export var dodge_cooldown_sec: float = 0.65

var current_state: State = State.IDLE
var facing_direction: int = 1
var current_stats: MageStats = MageStats.new()
var current_health: int = MageStats.BASE_MAX_HEALTH
```

### 4.2 Services & Logic Functions

| File | Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- | :--- |
| `features/player/player_mage.gd` | `PlayerMage.step_movement` | `(delta: float) -> void` | Steps horizontal acceleration, gravity, dodge timers, `move_and_slide()`, landing squash, and frame pose |
| `features/player/player_mage.gd` | `PlayerMage.request_jump` | `() -> bool` | Applies `jump_velocity` and upward stretch pop when grounded and not dodging |
| `features/player/player_mage.gd` | `PlayerMage.request_dodge` | `() -> bool` | Starts directional dash when cooldown elapsed and triggers squash/stretch pop |
| `features/player/player_mage.gd` | `PlayerMage.apply_knockback` | `(source_pos: Vector2, force: float, upward_lift: float = -120.0) -> void` | Applies `JuiceHelpers.compute_knockback_velocity()` impulse and cancels active dodge |
| `features/touch_hud/touch_hud.gd` | `TouchHUD.apply_safe_area_margins` | `(viewport_size: Vector2i, safe_rect: Rect2i) -> void` | Converts display safe area into `SafeAreaRoot` `MarginContainer` padding |
| `features/touch_hud/touch_hud.gd` | `TouchHUD.bind_player` | `(player: PlayerMage) -> void` | Links touch HUD inputs and action buttons to active `PlayerMage` instance |

### 4.3 State, Handlers & Presentation Interfaces

| File | Component / Handler | Signature / Props / State | State Transitions & Events |
| :--- | :--- | :--- | :--- |
| `features/player/player_mage.gd` | `_on_stats_recalculated` | `(stats: MageStats) -> void` | Clones updated `MageStats` and clamps `current_health` to `max_health` |
| `features/touch_hud/touch_hud.gd` | `set_virtual_axis` | `(axis: float) -> void` | Sets horizontal input override on bound `PlayerMage` |
| `features/touch_hud/touch_hud.gd` | `_on_spell_pressed` | `(slot_index: int) -> void` | Emits `GameEvents.spell_cast_requested(slot_index)` and animates button pop |

---

## 5. Step-by-Step Technical Execution

### Step 5.1: Blender MCP Sprite Sheet Generation
* **Target File(s):** `assets/sprites/mage_spritesheet.png`
* **Specification:**
  * Generate a stylised 3D apprentice mage (pointy indigo wizard hat with gold band, matching robe, head/face, glowing arcane crystal staff) in Blender `5.3.0`.
  * Pose 4 frames side by side (Idle, Run stride, Jump/Cast, Dodge forward lean) and render a single `256x64` transparent RGBA PNG under orthographic camera lighting.

### Step 5.2: Player Mage Controller & Scene
* **Target File(s):** `project.godot`, `features/player/player_mage.gd`, `features/player/player_mage.tscn`
* **Specification:**
  * Configure `[input]` actions in `project.godot` and provide `ensure_input_actions()` safety fallback for headless tests.
  * Implement `CharacterBody2D` movement, grounded jump, cooldown-gated dodge dash, `VisualPivot` squash/stretch via `JuiceHelpers`, and sprite frame selection (`0..3`).
* **Edge Cases & Failure Handling:**
  * `delta <= 0.0` or non-finite values guarded; invalid/unbounded axis clamped to `[-1.0, 1.0]`; jumping blocked mid-air or during dodge; `VisualPivot` tween killed before re-triggering.

### Step 5.3: Landscape Touch HUD & Safe-Area Margins
* **Target File(s):** `features/touch_hud/touch_hud.gd`, `features/touch_hud/touch_hud.tscn`
* **Specification:**
  * Build `CanvasLayer` HUD with `SafeAreaRoot` (`MarginContainer` Full Rect), bottom-left native Godot 4.7 `VirtualJoystick` (`move_left` / `move_right`), and bottom-right `ActionButtons` (`JumpButton`, `DodgeButton`, `Spell1Button`, `Spell2Button`).
* **Plain-Language & Usability Check:**
  * Crisp button labels (`Jump`, `Dash`, `Spell 1`, `Spell 2`), minimum `56x56`+ touch targets, safe-area inset floor `>= 16px`, zero overlap across `1280x720` and `1536x720`.

---

## 6. System & Data Flow

```mermaid
sequenceDiagram
    autonumber
    actor Player as Mobile Player
    participant HUD as TouchHUD (CanvasLayer)
    participant Mage as PlayerMage (CharacterBody2D)
    participant Bus as GameEvents (Autoload)

    Player->>HUD: Drag VirtualJoystick / Tap Jump or Dash
    HUD->>Mage: Input axis / request_jump() / request_dodge()
    Mage->>Mage: step_movement(delta) + move_and_slide()
    Mage->>Mage: VisualPivot squash/stretch pop via JuiceHelpers
    Player->>HUD: Tap Spell 1 / Spell 2
    HUD->>Bus: emit spell_cast_requested(slot_index)
    Bus->>Mage: stats_recalculated(MageStats) -> clamp health
```

---

## 7. Testing & TDD Verification Hooks

Conforms to test frameworks and boundaries defined in `docs/TEST-PLAN.md`:

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_player_touch_slice.gd` | Unit / Component / Physics | Missing `PlayerMage` & `TouchHUD` types during compile check | **Given** rendered sprite sheet, `PlayerMage`, and `TouchHUD`, **When** stepping floor landing, run, jump, dodge cooldown, safe-area margins, and HUD containment at `1280x720` & `1536x720`, **Then** all assertions pass with zero leaks |

---

## 8. Rollout, PR & Post-Merge Cleanup Checklist

1. **Branch Name:** `feat/player-touch-slice`
2. **Pre-Merge Gates:**
   - [ ] Blender MCP `assets/sprites/mage_spritesheet.png` generated and visually inspected.
   - [ ] Red phase test confirmed failing first (`test_player_touch_slice.gd`).
   - [ ] Minimal clean code satisfies all tests (Green phase).
   - [ ] Full regression suite passes (`100%` green) + `gdlint`/`gdformat` + `check_godot_project.py` + `--quit-after 60`.
   - [ ] `docs/ROADMAP.md` marked `- [x] [player-touch-slice]` (`3 / 8`, `38%`) and `CHANGELOG.md` updated.
   - [ ] PR raised and audited via `sdlc-code-review`.
3. **Post-Merge Cleanup:**
   - [ ] Switched to `main`, pulled latest, and deleted `feat/player-touch-slice`.
   - [ ] **Deleted this temporary `docs/FEATURE-PLAN.md` file.**
   - [ ] Executed `sdlc-update-docs` on `main`.
