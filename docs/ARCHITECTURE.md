# System Architecture (`docs/ARCHITECTURE.md`)

> **Project Tier:** Prototype  
> **Target Ecosystem:** Godot Engine `4.7.2.stable` / GDScript 2.0 (2D, Android-first)  
> **Last Updated:** 2026-11-25  

---

## 1. System Topology Diagram

```mermaid
flowchart TD
    subgraph Device["Android Device (Landscape, 100% Offline)"]
        TouchHUD["features/touch_hud\n(VirtualJoystick + Action Buttons)"] --> Player["features/player\n(CharacterBody2D + Movement)"]
        Player --> Combat["features/combat_spells\n(Spell Casting & Projectiles)"]
        Stages["features/stages\n(2D Sidescrolling Stages + TileMapLayer)"] --> Bosses["features/bosses\n(Escalating Boss State Machines)"]
        Player <--> Stages
        Combat <--> Bosses

        Gear["features/gear_inventory\n(Gear Slots & Stat Recalculation)"] --> Shared["shared/\n(MageStats, EventBus, Typed Resources)"]
        Fusion["features/spell_fusion\n(Currency & Fusion Recipes)"] --> Shared
        Shared --> Player
        Shared --> Combat
        Save["features/save_system\n(user:// JSON / Resource Persistence)"] <--> Shared
    end

    subgraph Tooling["Authoring & Verification Pipeline"]
        Blender["Blender MCP\n(2D Sprite Sheets & VFX)"] --> Assets["assets/\n(Imported Sprites, Audio, Fonts)"]
        GodotMCP["Godot MCP\n(Scene Composition & Debug)"] --> Device
        CI[".github/workflows/ci.yml\n(gdlint, gdformat, --import, SceneTree Tests)"] -.->|"Verifies PRs & main"| Device
    end
```

---

## 2. Vertical Slice Module Layout

Code is organised by cohesive vertical feature slices under `res://features/<slice>/`, keeping presentation (`.tscn` scenes/UI), slice logic (`.gd`), and slice-specific data together while sharing pure contracts through `res://shared/`:

```text
res://
├── project.godot                  # Godot 4.7 Mobile config, landscape viewport, strict GDScript warnings
├── export_presets.cfg             # Android export preset (credentials remain in gitignored .godot/)
├── pyproject.toml                 # PEP 621 manifest for uv dev tooling (gdtoolkit==4.5.0)
├── uv.lock                        # Deterministic uv lockfile for CI & local dev
├── main.tscn                      # Entry scene / stage & hub router
├── main.gd                        # Root bootstrapper
├── assets/                        # Blender MCP generated sprite sheets, audio, and UI textures
│   ├── sprites/
│   ├── tiles/
│   ├── vfx/
│   └── audio/
├── shared/                        # Cross-slice pure data contracts & global event bus (headless-testable)
│   ├── autoload/
│   │   └── game_events.gd         # Typed signal bus (autoload: GameEvents)
│   ├── models/
│   │   ├── mage_stats.gd          # Pure Resource computing total stats from equipped gear
│   │   ├── gear_item_resource.gd  # Typed GearItemResource (.tres contract)
│   │   └── spell_resource.gd      # Typed SpellResource (.tres contract)
│   └── juice/                     # Shared game-feel & safe-area helpers (hit-stop, camera trauma shake, squash/stretch, SafeAreaHelpers)
├── features/
│   ├── hub/                       # Sanctuary Hub UI routing Stages, Gear Loadout, and Spell Fusion
│   ├── player/                    # CharacterBody2D mage controller, jump/dodge, hurtbox, animations
│   ├── combat_spells/             # Active spell slots, cooldowns, projectile/AoE spawning
│   ├── spell_fusion/              # Fusion recipe registry, currency spending, fusion UI
│   ├── gear_inventory/            # Wand/robe/hat slots, inventory catalogue, gear swap UI
│   ├── stages/                    # Stage 1 & Stage 2 TileMapLayer scenes, enemy waves, transitions
│   ├── bosses/                    # @abstract BossBase + Stage 1 & Stage 2 boss encounters
│   ├── touch_hud/                 # Landscape VirtualJoystick + spell/jump/dodge buttons + safe-area margins
│   └── save_system/               # Offline user:// save/load serialiser with starter fallback
└── tests/
    └── test_runner.gd             # Headless SceneTree test runner exiting 0/1 explicitly
```

---

## 3. Essential Data Models & Interfaces

All core RPG maths (`MageStats`, `GearItemResource`, `SpellResource`, `SpellFusionRecipe`, `SaveData`) live in pure `Resource` / `RefCounted` classes decoupled from `Node2D` scenes so they run deterministically under `godot --headless`.

### 3.1 Gear & Stat Derivation (`Monster Hunter`-Inspired)
- **`GearSlot` Enum:** `WEAPON` (wand/staff), `ROBE`, `HAT` (extensible with accessory slots).
- **`GearItemResource` (`Resource`):**
  - `id: StringName`
  - `display_name: String`
  - `slot: GearSlot`
  - `bonus_health: int`
  - `bonus_spell_power: float`
  - `bonus_defence: float`
  - `cast_speed_multiplier: float`
- **`MageStats.compute_from_gear(equipped: Dictionary[int, GearItemResource]) -> MageStats`:** Pure static calculation summing base mage floor + all equipped gear modifiers; never mutated directly without `duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` when cloning templates.

### 3.2 Spells & Spell Fusion
- **`SpellResource` (`Resource`):**
  - `id: StringName`
  - `display_name: String`
  - `element: StringName` (e.g., `&"fire"`, `&"frost"`, `&"arcane"`, `&"storm"`)
  - `base_damage: float`
  - `cooldown_sec: float`
  - `delivery_type: StringName` (`&"projectile"`, `&"aoe"`, `&"beam"`)
  - `is_fused: bool`
- **`FusionRecipe` (`Resource`):**
  - `ingredient_a: StringName`
  - `ingredient_b: StringName`
  - `result_spell: SpellResource`
  - `currency_cost: int`
- **Fusion Contract:** Order-independent lookup (`{a, b}` == `{b, a}`), validates player owns both ingredients, has sufficient currency, and has not already unlocked `result_spell` before deducting currency atomically.

### 3.3 Local Offline Persistence (`user://save_data.json`)
- Stored exclusively at `user://save_data.json` (never `res://`).
- Schema (`version: int = 1`):
  - `currency: int`
  - `owned_gear_ids: Array[String]`
  - `equipped_gear_by_slot: Dictionary` (`slot_key -> gear_id`)
  - `unlocked_spell_ids: Array[String]`
  - `equipped_spell_ids: Array[String]`
  - `highest_unlocked_stage: int`
- **Corruption Recovery:** Missing or unparseable JSON cleanly initialises a default starter mage profile and logs a warning without crashing.

---

## 4. CI Environment & Deferred Delivery Notes

- **Continuous Integration (`.github/workflows/ci.yml` — Active via `sdlc-ci`):**
  - Runs on `push` and `pull_request` to `main` using `ubuntu-26.04`.
  - Executes:
    1. `uv` + Python `3.15` setup (`uv sync --locked --dev` for `gdtoolkit==4.5.0`, `gdlint`, and `gdformat --check`).
    2. Godot `4.7.2` headless setup (`chickensoft-games/setup-godot@v2`).
    3. Fresh checkout import (`godot --headless --path . --import`) to build `.godot/` class cache.
    4. Project structural integrity check (`uv run python .agents/skills/godot/godot-nodes-scenes/scripts/check_godot_project.py . --json`).
    5. Headless unit & smoke test suite (`godot --headless --path . --script res://tests/test_runner.gd`) verifying explicit exit code `0`/`1` and clean log output.
    6. Headless boot smoke check (`godot --headless --path . --quit-after 60`).
- **Continuous Delivery (`.github/workflows/cd.yml` — Deferred):**
  - Because `Project Tier` is `Prototype`, automated release tagging and signed Android `.apk` CD (`sdlc-cd`) are deferred.
  - Local Android `.apk` builds for device sideloading use OpenJDK 17 + Godot 4.7.2 Android export templates (`godot --headless --path . --export-release "Android" build/android/spellrun.apk`), keeping `.godot/export_credentials.cfg` strictly ignored in `.gitignore`.
  - Upgrading to `Production` tier later provisions `.github/workflows/cd.yml` via `sdlc-evolve productionise`.
