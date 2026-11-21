# Temporary Feature Plan: `[gear-inventory-slice]`

> **Branch:** `feat/gear-inventory-slice`  
> **Task:** Milestone 2, Task 1 — Gear Slots, Catalogue & Stat Derivation UI  
> **Status:** In-flight (delete from `main` immediately after PR merge)

## 1. Vertical Slice Scope
- **Data Layer (`assets/sprites/` & `features/gear_inventory/data/`):**
  - Blender-rendered `384x64` transparent RGBA 6-frame gear icon sprite sheet (`assets/sprites/gear_icons_sheet.png`).
  - Six `GearItemResource` `.tres` files covering `WEAPON` (`wand_apprentice`, `wand_storm`), `ROBE` (`robe_initiate`, `robe_astral`), and `HAT` (`hat_novice`, `hat_archmage`).
- **Domain Layer (`features/gear_inventory/gear_inventory.gd`):**
  - Pure `RefCounted` `GearInventory` class holding the gear catalogue, ownership set, active slot loadout (`WEAPON`, `ROBE`, `HAT`), live `MageStats.compute_from_gear()` derivation, candidate equip/unequip delta previews via `MageStats.delta_against()`, and `SaveProfile` dictionary hydration.
- **Presentation Layer (`features/gear_inventory/gear_inventory_panel.gd` + `.tscn`):**
  - Responsive landscape `Control` panel (`SafeMargin`, `SlotsColumn`, `ItemsColumn`, `StatsColumn`, `GearIconRect` using `AtlasTexture`) with upward signals, stored signal Callables, symmetric `_enter_tree()`/`_exit_tree()` lifecycle management, `GameEvents` integration (`gear_equipped`, `stats_recalculated`, `save_loaded`, `stage_completed`), and `offset_transform_scale` button pop feedback.
- **Verification (`tests/unit/test_gear_inventory_slice.gd`):**
  - Red-Green-Refactor `TestSuite` covering asset/resource loading, deep-clone isolation, ownership/equip guards, exact stat & delta maths, multi-aspect `SubViewport` layout containment (`1280x720`, `1536x720`, `1280x960`), `PlayerMage`/`SaveManager` event integration, and `_exit_tree()`/`_enter_tree()` signal lifecycle.
