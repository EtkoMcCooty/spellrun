# Project Brainstorm & Discovery

> **Status:** Discovery Completed  
> **Project Tier:** Production (upgraded from Prototype via ADR-0004)  
> **Last Updated:** 2026-11-26  

---

## 1. Problem Statement & Vision
- **Core Problem:** Casual mobile players who enjoy a challenge often want deeper buildcraft—like gear-driven progression and meaningful spell customisation—without the overwhelming complexity or time commitment of traditional hardcore RPGs.
- **Vision:** **SpellRun**, a mobile 2D sidescrolling mage RPG where the player progresses through stages, learns new spells, defeats bosses, and collects gear (wands/staves, robes, hats, etc.) that directly determines character stats (inspired by *Monster Hunter*). A signature **spell fusion system** lets players spend in-game currency to combine spells for new elements, effects, and damage profiles.

---

## 2. Target Audience & Personas
- **Primary Users:** Casual mobile gamers who enjoy a challenge and rewarding buildcraft.
- **Key Workflows:** Play through 2D sidescrolling stages, defeat bosses, collect and equip stat-determining gear, and experiment with spell fusion using in-game currency.

---

## 3. Scope (In-Scope vs Out-of-Scope)
### In-Scope (v1 Must-Haves)
- [ ] 2 playable 2D sidescrolling stages, each culminating in a boss encounter (bosses scale in difficulty)
- [ ] Landscape mobile touch controls (movement, jump/dodge, spell casting)
- [ ] Gear slots (wand/staff, robe, hat, etc.) where equipped gear directly determines character stats
- [ ] Core spell casting & spell fusion system (spend in-game currency to fuse spells for new elements, effects, and damage profiles)
- [ ] Local offline save persistence (gear, currencies, unlocked/fused spells, stage progression)

### Out-of-Scope (Future Milestones / v2+)
- Cloud saves and cross-device synchronisation
- Additional stages/biomes beyond the 2 prototype stages
- Multiplayer / co-op modes
- iOS build & store publishing / monetisation

---

## 4. Tech Stack & Dependencies
- **Language / Runtime:** GDScript (Godot 4)
- **Frameworks & Libraries:** Godot Engine 4.x (2D)
- **Database & Storage:** Local save only (JSON / Godot `ConfigFile` / SQLite on device — offline-first, no backend)
- **Asset Pipeline & Tooling:** Configured `blender` MCP server for generating and rendering 2D game assets such as sprite sheets (characters, bosses, gear, spell VFX), and configured `godot` MCP server for scene construction, node composition, sprite loading, UID synchronisation, and runtime debugging
- **Third-Party APIs & SDKs:** None for runtime v1 (pure offline single-player)

---

## 5. Target Environment & Delivery Model
- **Project Tier:** Prototype
- **Delivery Model Category:** Client Applications (Mobile)
- **Target Platforms:** Android first (APK sideloading & Play Store ready)
- **CI/CD & Release Strategy:**
  - Continuous Integration (`sdlc-ci` -> `.github/workflows/ci.yml`): Automated lint, typecheck, test, and build verification on pull requests and pushes to `main` (enabled for both `Prototype` and `Production` tiers).
  - Continuous Delivery (`sdlc-cd` -> `.github/workflows/cd.yml`): Automated release artefact packaging, changelog synthesis, and deployment on version tags or releases (`Production` tier only; deferred on `Prototype` until upgraded via `sdlc-evolve productionise`).
- **Local Development / Execution Command:** `godot --path .` (and direct `.apk` export for Android sideloading)

---

## 6. Constraints & Non-Functional Requirements
- **Orientation & Display:** Landscape screen orientation optimised for mobile touch controls and 2D sidescrolling combat visibility.
- **Performance & Latency:** Smooth 60 FPS target on mid-range Android devices.
- **Security & Privacy:** Offline-only local storage; no external authentication or PII collection.
- **Offline / Connectivity:** 100% offline-first single-player gameplay.
- **Budgets & Infrastructure:** Zero cloud cost; direct `.apk` sideloading onto Android phone for device testing.

---

## 7. Open Questions & Risks
- **Mandatory Project-Level `GEMINI.md` Rules (for `sdlc-blueprint`):**
  > When designing, implementing, or reviewing Godot features (`sdlc-build-feature`, `sdlc-write-tests`, `sdlc-code-review`), read and apply the `.agents/skills/godot/` (and `game-feel`) guidelines alongside `docs/ARCHITECTURE.md`.
  > When generating or updating visual game assets (such as sprite sheets for characters, bosses, gear, and spell VFX), use the configured `blender` MCP server.
  > When authoring, modifying, or debugging Godot scenes and nodes, use the configured `godot` MCP server (`create_scene`, `add_node`, `load_sprite`, `save_scene`, `run_project`, `get_debug_output`, `update_project_uids`).
- **Technical Risks:** Tuning mobile touch controls and camera framing in landscape mode for fast-paced boss fights; balancing spell fusion combinations across the 2 prototype stages.
