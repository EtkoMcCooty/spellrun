# Product Requirements Document (`docs/PRD.md`)

> **Project Tier:** Production  
> **Title:** SpellRun (2D Sidescrolling Mage RPG)  
> **Last Updated:** 2026-11-28  

---

## 1. Executive Summary & Core Hypothesis

- **Problem Statement:** Casual mobile gamers who enjoy a mechanical challenge often want deeper buildcraft—such as *Monster Hunter*-style gear-driven progression and meaningful spell customisation—without the overwhelming time commitment or complex menus of traditional hardcore RPGs.
- **Core Hypothesis:** A streamlined, 100% offline-first 2D sidescrolling mage action-RPG for Android (landscape orientation) featuring gear-determined character stats, currency-driven spell fusion, and 2 escalating boss-capped stages will validate engaging mobile buildcraft in a lean prototype loop.
- **Success Signal:** A playable Android `.apk` build running smoothly at 60 FPS with 2 distinct sidescrolling stages and boss fights, equippable gear slots that dynamically recalculate mage stats, a working spell fusion loop, and reliable offline persistence.

---

## 2. Primary Persona & Core Flows

- **Primary Persona:** Casual-but-challenge-seeking mobile player playing in short-to-medium sessions on an Android phone in landscape orientation.
- **Core Gameplay Flows:**
  1. **Sidescrolling Combat & Traversal:** Move left/right, jump/dodge, and cast equipped spells using ergonomic landscape mobile touch controls across 2D sidescrolling stages.
  2. **Boss Encounters & Stage Progression:** Reach the end of Stage 1 and Stage 2 to defeat escalating boss encounters and earn gear drops and fusion currency.
  3. **Gear-Driven Stat Buildcraft:** Equip collected items across gear slots (wand/staff, robe, hat, etc.) so character stats (health, mana/cooldown, spell power, movement/defence) derive directly from equipped gear rather than flat character levelling.
  4. **Spell Fusion:** Spend earned in-game currency to fuse two compatible spells into a new spell with altered element, projectile/area behaviour, and damage profile.
  5. **Offline Save & Resume:** Automatically persist unlocked gear, equipped loadout, currency balance, unlocked/fused spells, and stage completion locally on device (`user://`).

---

## 3. MVP Feature Stories & Lightweight Acceptance Criteria

### Feature 1: Landscape Touch Controls & Player Mage Movement
- *As a mobile player, I want responsive landscape touch controls for movement, jumping/dodging, and spell casting so that 2D combat feels crisp and fair.*
- **Acceptance Criteria:**
  - [x] Landscape viewport (`1280x720` baseline with `canvas_items`/`expand` scaling and safe-area respect).
  - [x] Left-hand Godot 4.7 `VirtualJoystick` controls horizontal movement; right-hand touch buttons trigger jump, dodge/dash, and active spell slots.
  - [x] Tactile game feel (squash/stretch, hit-stop, subtle screen shake, knockback) makes hits and movement responsive.

### Feature 2: Gear Slots & Gear-Driven Stat Calculation
- *As a player, I want my equipped wand/staff, robe, and hat to determine my mage's stats so that finding new gear meaningfully changes my build.*
- **Acceptance Criteria:**
  - [x] Defined gear slots (at minimum: Weapon/Wand-Staff, Robe, Hat) backed by typed `.tres` gear resources.
  - [x] Changing any equipped piece immediately recalculates total `MageStats` (health, spell power, defence, cast speed/cooldown modifier) with zero hardcoded character-level scaling.
  - [x] Gear loadout UI allows equipping/swapping owned items and viewing resulting stat deltas.

### Feature 3: Spell Casting & Currency-Driven Spell Fusion
- *As a player, I want to cast distinct spells and spend currency to fuse spells into new combinations so that I can experiment with elemental synergies.*
- **Acceptance Criteria:**
  - [x] Base spells with distinct elemental tags, cooldowns/costs, and combat behaviours (projectile, AoE, beam/burst).
  - [x] Spell fusion table/UI lets the player select eligible spells, preview the resulting fused spell, and spend in-game currency to unlock it.
  - [x] Insufficient currency blocks fusion cleanly with clear UI feedback; fused spells can be equipped and cast in stages.

### Feature 4: Two Sidescrolling Stages & Escalating Bosses
- *As a player, I want to battle through 2 distinct 2D stages culminating in escalating boss fights so that I can test my gear and fused spells.*
- **Acceptance Criteria:**
  - [x] Stage 1 features enemy waves/encounters and Boss 1 with telegraphed attack patterns.
  - [x] Stage 2 unlocks after Stage 1 completion (or selectable progression) with increased difficulty and Boss 2 featuring multi-phase or escalated attack patterns.
  - [x] Defeating enemies and bosses awards currency and gear drops; player defeat cleanly offers retry without corrupting save data.

### Feature 5: Offline Local Persistence
- *As a mobile player, I want my gear, currency, fused spells, and cleared stages saved automatically offline so that I never lose progress between sessions.*
- **Acceptance Criteria:**
  - [x] Save data writes exclusively to `user://` (never `res://`) using versioned JSON or Godot `ResourceSaver`/`ConfigFile`.
  - [x] Loading restores owned gear, equipped slots, currency, unlocked/fused spells, and stage unlock state across app restarts.
  - [x] Missing or corrupt save files fall back gracefully to a fresh starter profile without crashing.

---

## 3.5 Incremental Features (v1.1.0)

### Feature 6: Spell Loadout & Active Spell Equipping
- **Objective:** Allow players to browse all unlocked base and fused spells and assign any of them to Active Slot 1 or Active Slot 2 from a dedicated **Spells** tab in the Sanctuary Hub.
- *As a mobile player, I want to view all of my unlocked spells (base and fused) and freely equip them into my active combat slots so that I can customise my mage's spell loadout before entering a stage.*
- **Scope Note:** Keeps `MAX_ACTIVE_SLOTS = 2` (compatible with existing `SaveProfile` v2 and `TouchHUD`).
- **Acceptance Criteria:**
  ```gherkin
  Feature: Spell Loadout & Active Spell Equipping
    Scenario: Player equips any unlocked spell into an active slot
      Given the player has unlocked base and/or fused spells in their SaveProfile
      When the player selects an unlocked spell in the Spells tab and assigns it to Active Slot 1 or Slot 2
      Then the active slot updates immediately with the spell's name, element, and stats
      And the updated loadout persists to "user://save_data.json" and carries into Stage 1 and Stage 2 combat

    Scenario: Duplicate or invalid spell assignment is handled cleanly
      Given Spell A is already equipped in Slot 1
      When the player assigns Spell A to Slot 2 or attempts to equip a locked spell
      Then locked spells cannot be equipped
      And slot assignment swaps cleanly or prevents duplicate slot corruption without errors
  ```

### Feature 7: Sanctuary Hub UI Overhaul (Light-Blue & White Arcane Theme)
- **Objective:** Replace the unstyled prototype Sanctuary Hub look with a modern, cohesive, magical-yet-fun light-blue and white visual system and clear card-based navigation across all Hub tabs (`Stages`, `Gear`, `Spells`, `Fusion`).
- *As a mobile player, I want a modern, polished Sanctuary Hub styled in a bright light-blue and white arcane palette with clear card-based navigation so that the game feels cohesive, magical, and effortless to navigate on touchscreens.*
- **Out-of-Scope (Deferred):** In-stage `TouchHUD` and stage victory/defeat overlay restyling.
- **Acceptance Criteria:**
  ```gherkin
  Feature: Sanctuary Hub UI Overhaul (Light-Blue & White Arcane Theme)
    Scenario: Player navigates the redesigned Sanctuary Hub
      Given the player launches SpellRun into the Sanctuary Hub on a landscape mobile viewport
      When the hub renders
      Then a shared light-blue and white arcane Theme styles the hub navigation, cards, badges, and buttons with clear active-tab indication and tactile feedback
      And safe-area margins and >= 48x48px touch targets are preserved across "Stages", "Gear", "Spells", and "Fusion"

    Scenario: Visual hierarchy remains legible on compact landscape viewports
      Given a landscape Android screen with cutout safe-area insets
      When switching between "Stages", "Gear", "Spells", and "Fusion"
      Then all text maintains high contrast on frost-white and sky-blue surfaces with zero overlapping or clipped controls
  ```

### Feature 8: Startup Update Notification
- **Objective:** Automatically check once on app startup whether a newer public GitHub Release of SpellRun exists and display a non-blocking modal prompt so phone sideload testers immediately know when an updated `.apk` is available.
- *As a mobile player and APK sideload tester, I want SpellRun to check for a newer release once on startup and show a clear update prompt when one is available so that I know when to install the latest build without breaking offline play.*
- **Scope Note:** Uses an unauthenticated HTTPS `GET` to `https://api.github.com/repos/EtkoMcCooty/spellrun/releases/latest` (zero embedded secrets) with a short timeout and silent offline fallback ([ADR-0005](adr/0005-non-blocking-startup-update-check.md)).
- **Acceptance Criteria:**
  ```gherkin
  Feature: Startup Update Notification
    Scenario: Newer GitHub release triggers startup update modal
      Given the app is running version "1.1.0" and starts on the Sanctuary Hub
      When the background startup check receives a valid non-draft, non-prerelease GitHub Release tagged "v1.2.0" with an HTTPS URL under "https://github.com/EtkoMcCooty/spellrun/"
      Then a modal popup dialog displays the current and latest versions with "Update" and "Later" buttons
      And tapping "Update" opens the release page in the device browser
      And tapping "Later" dismisses the modal for the current app launch

    Scenario: Offline, timeout, rate-limit, or up-to-date state fails silently
      Given the device is offline, the request times out, GitHub returns HTTP 403/404/5xx, or the latest tag matches or precedes the running version
      When the startup check completes or fails
      Then no error popup or blocking overlay appears
      And the Sanctuary Hub and all gameplay slices remain 100% playable offline

    Scenario: Unsafe or off-domain release URLs are rejected
      Given the update endpoint returns malformed JSON or a non-HTTPS or off-domain URL
      When the response is parsed
      Then no update modal is displayed and no external URL is opened
  ```

---

## 4. Production Non-Functional Requirements & Gherkin Acceptance Criteria

### NFR-1: Save Migration & Backup Resilience (`v1 -> v2` + `.bak`)
- **Requirement:** Legacy `v1` saves must migrate seamlessly to `v2` (`saved_at_unix` metadata added), primary overwrites must rotate the prior valid save to `user://save_data.json.bak`, and corrupted or future-version primary files must recover automatically from `.bak` before falling back to starter defaults.
- **Gherkin Acceptance Criteria:**
  ```gherkin
  Feature: Offline Save Resilience and Forward Schema Migration
    Scenario: Legacy v1 save migrates seamlessly to v2
      Given a valid v1 JSON save file exists at "user://save_data.json" without "saved_at_unix"
      When SaveManager loads the profile on startup and saves progression
      Then the loaded profile preserves currency, owned gear, equipped gear, spells, and highest unlocked stage
      And the persisted JSON updates to schema version 2 with a positive "saved_at_unix" timestamp

    Scenario: Corrupted primary save recovers from rolling .bak backup
      Given a valid previous save exists at "user://save_data.json.bak"
      And the primary file "user://save_data.json" contains invalid JSON or an unsupported future version
      When SaveManager runs load_profile or load_or_init_profile
      Then the player's last-known-good progression is restored from ".bak" without crashing
      And subsequent saves never overwrite a valid ".bak" with corrupted primary bytes
  ```

### NFR-2: Zero-Secret Signing & Continuous Delivery Hygiene
- **Requirement:** Versioned export configuration (`export_presets.cfg`, `project.godot`) must contain zero keystore secrets, passwords, or machine-local paths; CI/CD signing credentials must be injected ephemerally at release time and cleaned up unconditionally.
- **Gherkin Acceptance Criteria:**
  ```gherkin
  Feature: Zero-Secret Android Release Signing
    Scenario: Repository export configuration stays secret-free
      When release asset tests inspect "res://export_presets.cfg"
      Then preset "Android" targets "build/android/spellrun.apk" with package "com.emccooty.spellrun"
      And zero keystore credentials, passwords, or ".keystore"/".jks" paths appear in tracked files

    Scenario: Tag-driven CD workflow signs and publishes APK releases
      Given GitHub Actions secrets ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_USER, and ANDROID_KEYSTORE_PASSWORD are configured
      When a SemVer tag matching "v*.*.*" is pushed to origin
      Then ".github/workflows/cd.yml" runs lint, integrity, test, and smoke-boot gates before signing
      And ephemeral ".godot/export_credentials.cfg" and temp keystores are deleted regardless of export outcome
      And the signed APK and SHA-256 checksum are published to a GitHub Release with curated CHANGELOG notes
  ```

### NFR-3: Android Release Branding & Performance Gate
- **Requirement:** Ship custom Android branding (`192x192` launcher icon, `432x432` adaptive foreground/background/monochrome icons, `512x512` boot splash) wired into `export_presets.cfg` and `project.godot`, with 100% passing automated tests (`1,065/1,065`) and clean `--quit-after 60` headless boot.

---

## 5. Essential Constraints, Scope & Evolution Path

- **Technical Constraints:**
  - Godot Engine `4.7.2.stable` (GDScript 2.0, Mobile renderer), 60 FPS target on mid-range Android devices.
  - Android-first `.apk` export using OpenJDK 17 and API 36 baseline; automated signed GitHub Releases (`.github/workflows/cd.yml`) + direct `.apk` sideloading.
  - 100% offline-capable gameplay and saves with zero PII collection; only an optional, non-blocking startup check against the public GitHub Releases API ([ADR-0005](adr/0005-non-blocking-startup-update-check.md)).
  - Visual 2D assets authored/rendered via `blender` MCP (plus verified deterministic icon generation); scenes authored/validated via `godot` MCP.
- **Deferred Future Scope (`v2+`):**
  - Cloud saves, user accounts, or cross-device synchronisation.
  - Additional stages/biomes beyond the initial 2 stages.
  - Multiplayer / co-op modes.
  - Google Play Store `.aab` publishing (clean future extension via a second Gradle `.aab` export preset once Play Console onboarding is ready), iOS builds, analytics, or monetisation.
- **Tier Status:** Graduated from `Prototype` to `Production` via [ADR-0004](adr/0004-productionise-tier-upgrade.md) (`sdlc-evolve productionise`), enforcing Gherkin NFR acceptance criteria, expanded save/asset test gates, and automated signed-APK Continuous Delivery (`sdlc-cd`).
