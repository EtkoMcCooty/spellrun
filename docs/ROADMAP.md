# Project Roadmap & Execution Ledger (Vertical Slice Architecture)

> **Overall Progress:** 8 / 8 tasks completed (100%)  
> **Last Updated:** 2026-11-26  

---

## 📌 Branch, PR & Architecture Conventions
- **Vertical Slices:** Each milestone delivers end-to-end, testable user value (UI/scenes, GDScript 2.0 logic, and backing `.tres`/`user://` persistence delivered together under `res://features/<slice>/`).
- **Feature Branches:** `feat/<slug>` (e.g., `feat/app-shell-contracts`, `feat/spell-fusion-slice`)
- **Commit Format:** `feat(<slug>): <short description>`
- **Granularity Rule:** Each task is an atomic deliverable suitable for a single, focused pull request with isolated headless `SceneTree` tests and `gdlint`/`gdformat` verification.

---

## 🗺️ Milestone Schedule (`Production` Tier)

### Milestone 1: Core App Shell, Shared Contracts & Offline Save Slice [SHIPPED - v1.0.0 (2026-11-26)]
Establish the shared pure-data RPG contracts, game-feel helpers, offline `user://` persistence, and playable landscape touch-controlled mage movement shell.
- [x] [app-shell-contracts] Shared Event Bus, RPG Contracts & Juice Helpers: Implement `GameEvents` autoload (`shared/autoload/game_events.gd`), typed `MageStats`/`GearItemResource`/`SpellResource` models (`shared/models/`), `shared/juice/` helpers, and the hub/stage router in `main.tscn`/`main.gd` *(PRD Features 2 & 3 foundation)*.
- [x] [save-system] Offline Local Save & Load (`user://`): Implement `features/save_system/` JSON persistence at `user://save_data.json` with versioned schema, starter profile fallback, corruption recovery, and headless round-trip tests *(PRD Feature 5)*.
- [x] [player-touch-slice] Mage Movement & Landscape Touch HUD: Build `features/player/` (`CharacterBody2D` movement, jump, dodge/dash, Blender MCP mage sprite sheet) and `features/touch_hud/` (Godot 4.7 native `VirtualJoystick`, action buttons, safe-area margins, and `game-feel` squash/stretch) *(PRD Feature 1)*.

### Milestone 2: Core RPG Loop — Gear Buildcraft, Spell Fusion & Stage/Boss Combat [SHIPPED - v1.0.0 (2026-11-26)]
Deliver the complete playable Prototype RPG loop across gear-driven stats, elemental spell casting, currency-driven spell fusion, and 2 boss-capped stages.
- [x] [gear-inventory-slice] Gear Slots, Catalogue & Stat Derivation UI: Implement `features/gear_inventory/` (Wand/Staff, Robe, Hat slots, starter/drop `.tres` items, live `MageStats.compute_from_gear()` recalculation, and loadout swap UI with stat deltas) *(PRD Feature 2)*.
- [x] [spell-casting-slice] Active Spell Casting & Combat Projectiles: Implement `features/combat_spells/` (base elemental spells, cooldowns, projectile/AoE delivery, Blender MCP VFX sprite sheets, and hit-stop/knockback feedback) *(PRD Feature 3)*.
- [x] [spell-fusion-slice] Currency-Driven Spell Fusion Workshop: Implement `features/spell_fusion/` (`FusionRecipe` registry, order-independent lookup, atomic currency validation/deduction, fusion preview/unlock UI, and equipping fused spells) *(PRD Feature 3)*.
- [x] [stages-bosses-slice] Two Sidescrolling Stages & Escalating Bosses: Build `features/stages/` (`TileMapLayer` Stage 1 & Stage 2 layouts, enemy waves, currency/gear rewards) and `features/bosses/` (`@abstract BossBase` + Stage 1 Boss & escalated multi-phase Stage 2 Boss with retry/victory flows) *(PRD Feature 4)*.

### Milestone 3: End-to-End Integration, Android APK Build & Prototype Polish [SHIPPED - v1.0.0 (2026-11-26)]
Verify the full cross-slice loop in headless CI, tune mobile game feel and landscape framing, and confirm direct Android `.apk` sideloading.
- [x] [e2e-smoke-polish] Cross-Slice E2E Smoke & Android APK Verification: Wire full progression loop (hub -> Stage 1 -> Boss 1 rewards -> gear equip -> spell fusion -> save/reload -> Stage 2 & Boss 2), add cross-slice headless smoke tests, polish `game-feel`/HUD scaling, update `CHANGELOG.md`, and verify `spellrun.apk` export for sideloading *(PRD Features 1–5)*.
