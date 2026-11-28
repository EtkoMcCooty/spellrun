# System Architecture (`docs/ARCHITECTURE.md`)

> **Project Tier:** Production  
> **Target Ecosystem:** Godot Engine `4.7.2.stable` / GDScript 2.0 (2D, Android-first)  
> **Last Updated:** 2026-11-28  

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
        CD[".github/workflows/cd.yml\n(Signed APK + SHA-256 + GitHub Release)"] -.->|"On SemVer tag v*.*.*"| Device
    end
```

---

## 2. Vertical Slice Module Layout

Code is organised by cohesive vertical feature slices under `res://features/<slice>/`, keeping presentation (`.tscn` scenes/UI), slice logic (`.gd`), and slice-specific data together while sharing pure contracts through `res://shared/`:

```text
res://
├── project.godot                  # Godot 4.7 Mobile config, landscape viewport, strict GDScript warnings
├── export_presets.cfg             # Android Gradle build export preset (credentials remain in gitignored .godot/)
├── android_plugins/               # Lightweight native Android v2 plugin sources overlaid at Gradle build time
│   └── spellrun_updater/          # SpellRunUpdater Java plugin + manifest + FileProvider paths (.gdignore excluded from Godot import)
├── pyproject.toml                 # PEP 621 manifest for uv dev tooling (gdtoolkit==4.5.0)
├── uv.lock                        # Deterministic uv lockfile for CI & local dev
├── main.tscn                      # Entry scene / stage & hub router
├── main.gd                        # Root bootstrapper
├── assets/                        # Blender MCP sprite sheets, Android release icons, audio, and UI textures
│   ├── icons/                     # 192x192 launcher, 432x432 adaptive icons, and 512x512 boot splash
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
│   ├── theme/                     # Shared light-blue & white arcane Godot Theme (arcane_theme.tres + StyleBoxFlat definitions) applied across HubScreen and its tabs
│   └── juice/                     # Shared game-feel & safe-area helpers (hit-stop, camera trauma shake, squash/stretch, SafeAreaHelpers)
├── features/
│   ├── hub/                       # Sanctuary Hub UI routing Stages, Gear, Spells, and Fusion tabs using shared arcane theme
│   ├── player/                    # CharacterBody2D mage controller, jump/dodge, hurtbox, animations
│   ├── combat_spells/             # Active spell slots, cooldowns, projectile/AoE spawning, and SpellLoadoutPanel (spell_loadout_panel.tscn/.gd) alongside SpellBook
│   ├── spell_fusion/              # Fusion recipe registry, currency spending, fusion UI
│   ├── gear_inventory/            # Wand/robe/hat slots, inventory catalogue, gear swap UI
│   ├── stages/                    # Stage 1 & Stage 2 TileMapLayer scenes, enemy waves, transitions
│   ├── bosses/                    # @abstract BossBase + Stage 1 & Stage 2 boss encounters
│   ├── touch_hud/                 # Landscape VirtualJoystick + spell/jump/dodge buttons + safe-area margins
│   ├── save_system/               # Offline user:// save/load serialiser with starter fallback
│   └── update_checker/            # GitHub Releases check, in-app APK downloader/SHA-256 verifier, native installer bridge & UpdatePromptDialog
└── tests/
    ├── test_runner.gd             # Headless SceneTree test runner exiting 0/1 explicitly
    ├── unit/                      # Slice unit tests + test_release_assets.gd (icons & preset hygiene)
    ├── integration/               # Vertical slice & save resilience tests (test_save_system.gd)
    └── smoke/                     # Cross-slice E2E progression smoke tests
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
- **Spell Loadout UI Contract (`SpellLoadoutPanel`):** Reads unlocked and equipped spells from `SpellBook` (`MAX_ACTIVE_SLOTS = 2`), allows assigning any unlocked base or fused spell to Active Slot 0 or Slot 1 with clean swap/validation, and emits `GameEvents.spell_equipped` + `GameEvents.save_requested` without altering the `SaveProfile` v2 schema.

### 3.3 Local Offline Persistence (`user://save_data.json`)
- Stored exclusively at `user://save_data.json` (never `res://`), enforced by `SaveManager.is_valid_user_path()` and bounded by `MAX_SAVE_FILE_BYTES = 1048576`.
- Schema (`version: int = 2`, supporting migration from `MIN_SUPPORTED_SCHEMA_VERSION = 1`):
  - `version: int` (`2`; legacy `v1` payloads migrate transparently via `SaveProfile.migrate_dictionary()`)
  - `saved_at_unix: int` (clamped non-negative timestamp stamped on `save_profile()`)
  - `currency: int`
  - `owned_gear_ids: Array[String]`
  - `equipped_gear_by_slot: Dictionary` (`slot_key -> gear_id`)
  - `unlocked_spell_ids: Array[String]`
  - `equipped_spell_ids: Array[String]`
  - `highest_unlocked_stage: int`
- **Atomic Writes, Rolling `.bak` Recovery & Future-Version Guard:**
  - Before overwriting a valid primary save via atomic `.tmp` rename, `SaveManager` rotates the prior valid primary file to `user://save_data.json.bak` (`_rotate_backup_if_valid()`); corrupted primary saves never overwrite a healthy `.bak`.
  - On load (`load_profile()` / `load_or_init_profile()`), corrupted, empty, oversized, or unsupported future-version (`v3+`) primary files recover automatically from `.bak`, falling back cleanly to a starter mage profile only when both primary and `.bak` are absent or invalid.
  - `delete_save()` removes primary, `.tmp`, `.bak`, and `.bak.tmp` cleanly.

### 3.4 Shared UI Theme Contract
- **`res://shared/theme/arcane_theme.tres`:** Shared Godot `Theme` implementing a bright light-blue and white arcane colour palette (frost-white card surfaces, sky/cerulean-blue accents, high-contrast deep-navy typography, rounded `StyleBoxFlat` cards/pills/buttons, clear active-tab state, and `>= 48x48px` touch targets) applied across `HubScreen` and all four Sanctuary Hub tabs (`Stages`, `Gear`, `Spells`, `Fusion`). In-stage `TouchHUD` and stage overlays remain scoped separately.

### 3.5 Startup Update Check & In-App Self-Updater Contract (`features/update_checker/` & `android_plugins/spellrun_updater/`)
- **Version, Permission & Gradle Baseline:** `project.godot` tracks `application/config/version` aligned with `export_presets.cfg` (`version/name`, `version/code`) and SemVer release tags; `export_presets.cfg` enables `permissions/internet=true` and `gradle_build/use_gradle_build=true` ([ADR-0005](adr/0005-non-blocking-startup-update-check.md), [ADR-0006](adr/0006-in-app-apk-self-updater.md)).
- **`UpdateChecker` (`Node`):** Queries `https://api.github.com/repos/EtkoMcCooty/spellrun/releases/latest` (`User-Agent` header, `5.0s` timeout) automatically once per launch and on demand when triggered manually (`check_for_updates(force_in_headless, is_manual)`), ignores drafts/pre-releases, compares SemVer (`major.minor.patch`), parses matching `.apk` and `.apk.sha256` release assets (`apk_download_url`, `apk_asset_name`, `apk_size_bytes`, `sha256_download_url`), validates `release_url` against `https://github.com/EtkoMcCooty/spellrun/` and download asset URLs strictly against `https://github.com/EtkoMcCooty/spellrun/releases/download/`, and degrades silently on background offline/error/rate-limit states whilst emitting clear status for manual checks.
- **`UpdateDownloader` (`Node`):** Streams the allowlisted `.apk.sha256` and `.apk` assets into `user://updates/` (validating safe asset filename and bounded byte limits), reports live download progress, supports cancellation/retry, verifies the APK digest using `HashingContext.HASH_SHA256` against the parsed `.sha256` hex string, removes partial/corrupt files immediately on error/cancel/mismatch, and cleans up stale cached APKs under `user://updates/` on startup.
- **`NativeUpdaterBridge` (`RefCounted`):** Wraps the Android v2 plugin singleton `Engine.get_singleton("SpellRunUpdater")` (`is_native_installer_available()`, `can_request_package_installs()`, `open_install_permission_settings()`, `install_apk(global_path)`), translating `user://updates/<apk>` to an OS path on Android and cleanly falling back to `OS.shell_open()` on desktop/non-Android targets.
- **`UpdatePromptDialog` & `HubScreen` Manual Trigger:** `UpdatePromptDialog` manages clear UI states (`PROMPT`, `DOWNLOADING`, `VERIFYING`, `PERMISSION_REQUIRED`, `READY_TO_INSTALL`, `UP_TO_DATE`, `ERROR`) with cancel/retry/permission actions; `HubScreen` exposes a compact `Updates` button in its header (`>= 48x48px` touch target) wired cleanly through the shared `arcane_theme.tres` aesthetic without crowding primary navigation tabs.
- **Native Android v2 Plugin (`android_plugins/spellrun_updater/`):** Registers `org.godotengine.plugin.v2.SpellRunUpdater` in Gradle's merged `AndroidManifest.xml`, declares `android.permission.REQUEST_INSTALL_PACKAGES`, binds dedicated subclass `com.emccooty.spellrun.updater.SpellRunUpdateFileProvider` (`${applicationId}.updater.fileprovider`, avoiding manifest collision with Godot's built-in `FileProvider`) restricted via `res/xml/spellrun_updater_paths.xml` to `<files-path name="updates_internal" path="updates/" />` and `<external-files-path name="updates_external" path="updates/" />`, and launches `Intent.ACTION_VIEW` (`application/vnd.android.package-archive`, `FLAG_GRANT_READ_URI_PERMISSION | FLAG_ACTIVITY_NEW_TASK`) with `PackageManager.canRequestPackageInstalls()` and `Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES` support.

---

## 4. CI/CD Environment & Deployment Secrets

- **Continuous Integration (`.github/workflows/ci.yml` — Active via `sdlc-ci`):**
  - Runs on `push` and `pull_request` to `main` using `ubuntu-26.04`.
  - Executes:
    1. `uv` + Python `3.15` setup (`uv sync --locked --dev` for `gdtoolkit==4.5.0`, `gdlint`, and `gdformat --check`).
    2. Godot `4.7.2` headless setup (`chickensoft-games/setup-godot@v2`).
    3. Fresh checkout import (`godot --headless --path . --import`) to build `.godot/` class cache.
    4. Project structural integrity check (`uv run python .agents/skills/godot/godot-nodes-scenes/scripts/check_godot_project.py . --json`).
    5. Headless unit, integration, and smoke test suite (`godot --headless --path . --script res://tests/test_runner.gd`) verifying explicit exit code `0`/`1` and zero `SCRIPT ERROR`/`ERROR:` log lines.
    6. Headless boot smoke check (`godot --headless --path . --quit-after 60`).
- **Continuous Delivery (`.github/workflows/cd.yml` — Active via `sdlc-cd`):**
  - Triggered on SemVer tags (`v*.*.*`) and manual `workflow_dispatch` (`tag` input), running on `ubuntu-26.04` with least-privilege permissions (`contents: read` at workflow level; `contents: write` scoped strictly to the `release` job).
  - **`build-release` job:** Resolves and validates the SemVer tag via `env:`, re-runs all lint, `--import`, integrity, test, and `--quit-after 60` gates, sets up OpenJDK `17` (`actions/setup-java@v6`), Android SDK (`android-actions/setup-android`), and Godot `4.7.2` export templates (`chickensoft-games/setup-godot@v2` `include-templates: true`), unpacks Godot's `android_source.zip` into the Gradle template directory and overlays `android_plugins/spellrun_updater/`, writes `~/.config/godot/editor_settings-4.7.tres` with `$ANDROID_HOME` and `$JAVA_HOME`, decodes the keystore and generates ephemeral `.godot/export_credentials.cfg` (`keystore/release`, `keystore/release_user`, `keystore/release_password`), exports signed Gradle-built `build/android/spellrun-<tag>.apk` + `.sha256`, verifies the exported APK with `apksigner verify` and `aapt2 dump xmltree` / `aapt2 dump resources`, cleans up signing credentials unconditionally (`if: always()`), and uploads artefacts via `actions/upload-artifact@v7`. Release version bumps (`sdlc-ship`) keep `project.godot` `application/config/version` and `export_presets.cfg` `version/name` synchronised with the SemVer tag.
  - **`release` job (`needs: build-release`):** Checks out full Git history (`fetch-depth: 0`), downloads artefacts via `actions/download-artifact@v8`, extracts release notes using the 3-tier `CHANGELOG.md`-first + sanitised git commit fallback, and publishes the GitHub Release via `softprops/action-gh-release@v3`.
- **Required GitHub Repository Secrets (`.github/workflows/cd.yml`):**
  - `ANDROID_KEYSTORE_BASE64`: Base64-encoded Android release `.keystore` / `.jks` file.
  - `ANDROID_KEYSTORE_USER`: Android release keystore key alias (`keystore/release_user`).
  - `ANDROID_KEYSTORE_PASSWORD`: Android release keystore/key password (`keystore/release_password`).
  - `GITHUB_TOKEN`: Built-in workflow token (`contents: write` on `release` job) for publishing GitHub Releases.
- **Local Sideloading & Future Play Store Option:** Local signed/debug `.apk` builds use OpenJDK 17 + Godot 4.