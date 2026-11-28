# Project Patch Ledger (`docs/PATCHES.md`)

> **Document Purpose:** Permanent chronological ledger of completed off-roadmap patches (`fix`, `refactor`, `style`, `docs`, `perf`, `chore`) delivered via `sdlc-patch`. Planned feature slices remain tracked in `docs/ROADMAP.md`.

---

## Summary Table

| Date | Patch Slug | Category | Summary | Key Files Modified | Commit / PR Ref |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `2026-11-28` | `fix/hub-ux-and-spell-unlocks` | `fix` | Award `arcane_nova` & `storm_lance` on Stage 1/2 Boss defeats, hide locked spells in Spells tab, filter Fusion tab to discovered recipes, and declutter embedded Hub panels | `features/bosses/stage_1_boss.gd`, `features/bosses/stage_2_boss.gd`, `features/stages/stage_controller.gd`, `features/save_system/save_manager.gd`, `features/combat_spells/spell_loadout_panel.gd`, `features/spell_fusion/spell_fusion_panel.gd`, `features/hub/hub_screen.gd`, `tests/unit/test_hub_ux_and_spell_unlocks.gd` | `4671f89` / `#12` |

---

## Detailed Patch Log

### `2026-11-28` — `fix/hub-ux-and-spell-unlocks` (`fix`)
* **Summary:** Fixed unreachable base/fused spells by awarding `arcane_nova` on Stage 1 Boss clear and `storm_lance` on Stage 2 Boss clear (persisted via `SaveManager` and `HubScreen`), hid unowned/locked spells from `SpellLoadoutPanel`, filtered `SpellFusionPanel` to recipes with unlocked ingredients/results plus a stage discovery hint, and decluttered the Sanctuary Hub by hiding duplicate inner `HeaderCard`s, shortening tab labels, and removing filler subtitles.
* **Key Files Modified:**
  * `features/bosses/stage_1_boss.gd`, `features/bosses/stage_2_boss.gd`, `features/stages/stage_config.gd`, `features/stages/stage_controller.gd`, `features/save_system/save_manager.gd` — Added and persisted `spell_ids` stage completion rewards
  * `features/combat_spells/spell_loadout_panel.gd`, `features/combat_spells/spell_loadout_panel.tscn` — Listed only unlocked spells, moved active slot controls into detail card, added `set_embedded_mode()`
  * `features/spell_fusion/spell_fusion_panel.gd`, `features/spell_fusion/spell_fusion_panel.tscn` — Filtered recipes to discovered combinations, auto-selected first recipe, added `DiscoveryHintLabel` and `set_embedded_mode()`
  * `features/gear_inventory/gear_inventory_panel.gd`, `features/gear_inventory/gear_inventory_panel.tscn`, `features/hub/hub_screen.gd`, `features/hub/hub_screen.tscn` — Streamlined embedded panels and shortened navigation tabs (`Stages | Gear | Spells | Fusion`)
  * `tests/unit/test_hub_ux_and_spell_unlocks.gd`, `tests/unit/test_spell_loadout_slice.gd` — Verified boss spell drops, save persistence, recipe filtering, and decluttered Hub layout
* **Verification:** `gdlint` (`0` problems), `gdformat --check` (`48` files unchanged), `check_godot_project.py` (`147` files, `0` errors), full test suite (`1905 passed, 0 failed`), `--quit-after 60` clean boot. No architectural change.
* **Commit / PR Ref:** `4671f89` / `PR #12`
