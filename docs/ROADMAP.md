# Project Roadmap & Execution Ledger (Vertical Slice Architecture)

> **Overall Progress:** 13 / 13 tasks completed (100%)  
> **Last Updated:** 2026-11-28  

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

### Milestone 4: Hub UI Overhaul & Spell Loadout [SHIPPED - v1.1.0 (2026-11-28)]
Give SpellRun a cohesive, modern light-blue and white arcane UI across the Sanctuary Hub and let players freely browse and equip any unlocked base or fused spell into their 2 active combat slots.
- [x] [spell-loadout-slice] Dedicated Spells Tab & Active Spell Equipping: Build `SpellLoadoutPanel` (`features/combat_spells/spell_loadout_panel.tscn` / `.gd`) integrated as a dedicated `Spells` tab in `HubScreen` (`Stages | Gear | Spells | Fusion`) so players can inspect all unlocked base and fused spells, assign/swap them across Active Slot 1 & Slot 2 with clean validation, persist via `SaveProfile` v2, and carry loadouts into Stage 1 & Stage 2 combat *(PRD Feature 6)*.
- [x] [startup-update-check] Non-Blocking Startup Update Notification: Implement `features/update_checker/` (`UpdateChecker` querying public GitHub `/releases/latest` once per launch with silent offline fallback + `UpdatePromptDialog` modal on Sanctuary Hub with "Update" and "Later" actions), enable `permissions/internet=true` in `export_presets.cfg`, and sync `application/config/version` in `project.godot` *(PRD Feature 8, ADR-0005)*.
- [x] [hub-ui-overhaul] Light-Blue & White Arcane Sanctuary Hub UI Overhaul: Create a shared Godot `Theme` (`shared/theme/arcane_theme.tres` + `StyleBoxFlat` cards, pills, and tactile buttons) in a bright light-blue and white magical palette and apply it across `HubScreen` and all four Hub tabs (`Stages`, `Gear`, `Spells`, `Fusion`) with clear active-tab indication, currency badge, card hierarchy, safe-area margins, and `>= 48x48px` touch targets *(PRD Feature 7; in-stage `TouchHUD` restyle deferred)*.

### Milestone 5: In-App APK Self-Updater [SHIPPED - v1.2.0 (2026-11-28)]
Enable in-place Android updates directly inside SpellRun via verified in-app `.apk` + `.sha256` downloading, native Android package installer launching, and an on-demand manual check button in the Sanctuary Hub header.
- [x] [in-app-update-downloader] In-App APK Downloader, SHA-256 Verification & Hub Manual Update UI: Extend `UpdateChecker` to parse and allowlist GitHub Release `.apk` and `.apk.sha256` asset URLs and support manual checks; build `UpdateDownloader` (streaming `user://updates/` download, live progress, cancel/retry, `HashingContext.HASH_SHA256` verification, startup stale-APK cleanup) and `NativeUpdaterBridge` (`SpellRunUpdater` singleton wrapper with browser fallback); upgrade `UpdatePromptDialog` and add a compact manual `Updates` button in the `HubScreen` header with full headless SceneTree tests *(PRD Feature 9, ADR-0006)*.
- [x] [android-apk-installer-plugin] Native Android v2 Installer Plugin, Gradle Export & CD Pipeline: Author lightweight Java Godot v2 Android plugin under `android_plugins/spellrun_updater/` (`SpellRunUpdater` with `REQUEST_INSTALL_PACKAGES`, `FileProvider` scoped to `updates/`, install-permission check & Settings launcher, and `ACTION_VIEW` `content://` APK installer), enable `gradle_build/use_gradle_build=true` in `export_presets.cfg`, update `.github/workflows/cd.yml` with Android SDK setup and deterministic Gradle template overlay, and add automated plugin/manifest/preset verification tests *(PRD Feature 9, ADR-0006)*.
