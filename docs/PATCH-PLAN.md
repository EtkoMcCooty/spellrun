> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/PATCH-PLAN.md`):** Lightweight patch plan for `fix/hub-ux-and-spell-unlocks`. Delete upon PR merge and record in `docs/PATCHES.md`.

# Patch Plan: `fix/hub-ux-and-spell-unlocks`

> **Patch Slug:** `fix/hub-ux-and-spell-unlocks`  
> **Category:** `fix`  
> **Created:** 2026-11-28  
> **Architecture Decision Records (ADRs):** None required  

---

## 1. Objective & Root Causes

Resolve three UX and progression defects reported on `v1.1.0`:
1. **Busy Sanctuary Hub UI:** Embedded panels (`GearInventoryPanel`, `SpellLoadoutPanel`, `SpellFusionPanel`) render redundant inner `HeaderCard`s, duplicate currency/count badges, multi-word tab labels, and filler subtitles, making the screen feel crowded.
2. **Locked Spells Shown in Spells Tab:** `SpellLoadoutPanel._rebuild_spell_list()` iterates `book.get_all_catalogue_spells()` instead of `book.get_unlocked_ids()`, exposing unowned spells in the loadout list.
3. **Unreachable Spells & Fusion Recipes:** `arcane_nova` and `storm_lance` are never dropped or awarded anywhere in gameplay, leaving 3 of 4 fusion recipes (`Glacial Nova`, `Plasma Lance`, `Tempest Orb`) permanently unlockable.

---

## 2. Affected Files & Scope

| File | Change |
| :--- | :--- |
| `features/stages/stage_config.gd` | Add `@export var completion_spell_ids: Array[String] = []` |
| `features/bosses/stage_1_boss.gd` | Include `"spell_ids": ["arcane_nova"]` in `get_reward_bundle()` |
| `features/bosses/stage_2_boss.gd` | Include `"spell_ids": ["storm_lance"]` in `get_reward_bundle()` |
| `features/stages/stage_controller.gd` | Merge `spell_ids` into `stage_completed` payload and victory summary |
| `features/save_system/save_manager.gd` | Persist rewarded `spell_ids` into `SaveProfile.unlocked_spell_ids` |
| `shared/autoload/game_events.gd` | Document `"spell_ids": Array[String]` in `stage_completed` signal comment |
| `features/combat_spells/spell_loadout_panel.gd` & `.tscn` | Show only unlocked spells, reject locked selections, add `set_embedded_mode(true)`, move active slots into detail card |
| `features/spell_fusion/spell_fusion_panel.gd` & `.tscn` | Filter recipes to unlocked ingredients/results, add `DiscoveryHintLabel`, auto-select first recipe, add `set_embedded_mode(true)` |
| `features/gear_inventory/gear_inventory_panel.gd` & `.tscn` | Add `set_embedded_mode(true)`, move `GearIconRect` into stats header, style selected slot via `TabButtonActive` |
| `features/hub/hub_screen.gd` & `.tscn` | Shorten tab labels (`Stages`, `Gear`, `Spells`, `Fusion`), remove filler subtitles, enable embedded mode on child panels, sync stage spell rewards |
| `tests/unit/test_spell_loadout_slice.gd` | Update loadout list expectations to assert locked spells are hidden |
| `tests/unit/test_hub_ux_and_spell_unlocks.gd` | Verify boss spell drops, save persistence, recipe filtering, and decluttered embedded Hub UI |
| `CHANGELOG.md` | Plain-language `hotfix:` and UI declutter notes under `## [Unreleased]` |

---

## 3. Verification Commands

```powershell
godot_console --headless --path . --import
uv run gdformat main.gd features/ shared/ tests/
uv run gdlint main.gd features/ shared/ tests/
uv run gdformat --check main.gd features/ shared/ tests/
uv run python .agents/skills/godot/godot-nodes-scenes/scripts/check_godot_project.py . --json
godot_console --headless --path . --script res://tests/test_runner.gd
godot_console --headless --path . --quit-after 60
```
