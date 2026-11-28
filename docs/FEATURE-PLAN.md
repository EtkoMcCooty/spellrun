> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [in-app-update-downloader] In-App APK Downloader, SHA-256 Verification & Hub Manual Update UI

> **Task Slug:** `[in-app-update-downloader]`  
> **Branch:** `feat/in-app-update-downloader`  
> **Milestone:** Milestone 5: In-App APK Self-Updater  
> **Status:** In Progress  
> **Created:** 2026-11-28  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** `docs/adr/0006-in-app-apk-self-updater.md` (amending `docs/adr/0005-non-blocking-startup-update-check.md`)

---

## 1. Objective & PRD Alignment

Deliver the GDScript client-side engine and Sanctuary Hub UI for in-place Android updates: extending `UpdateChecker` to parse and strictly allowlist `.apk` and `.apk.sha256` GitHub Release assets alongside manual check support, adding `UpdateDownloader` to stream updates into `user://updates/` with live progress and `HashingContext.HASH_SHA256` verification, adding `NativeUpdaterBridge` to talk safely to the `SpellRunUpdater` Android singleton (or fall back cleanly to `OS.shell_open()` on non-Android platforms), and upgrading `UpdatePromptDialog` plus the `HubScreen` header with a compact manual **`Updates`** button.

* **Linked User Story:** *As a mobile player sideloading SpellRun on Android, I want to check for updates and download and trigger installation of new releases directly inside the app so that I can update in-place without switching to a browser or file manager while preserving my local save data.*
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Player downloads, verifies, and prepares an in-place APK update inside SpellRun
    Given the app detects a newer GitHub Release with allowlisted ".apk" and ".apk.sha256" assets
    When the player taps "Update Now" in UpdatePromptDialog
    Then UpdateDownloader streams ".apk.sha256" and ".apk" into "user://updates/" with live progress
    And verifies the APK SHA-256 digest before calling NativeUpdaterBridge.install_apk()

  Scenario: Manual check button and safe error/offline fallback
    Given the player taps the compact "Updates" button in the Sanctuary Hub header
    When the release check finishes or fails offline or an asset URL/checksum fails validation
    Then manual checks display clear status ("Checking...", "Up to date", "Error/Retry"), corrupt partial files are deleted, and background startup checks stay silent
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`features/update_checker/` + light header integration in `features/hub/` and `main.gd`, themed via `shared/theme/arcane_theme.tres`).
* **Target Layer / Slice:** `features/update_checker/`, `features/hub/`, `main.gd`, `shared/theme/`.
* **State & Runtime Flow:** Explicit `DialogState` state machine in `UpdatePromptDialog` (`HIDDEN`, `CHECKING`, `PROMPT`, `DOWNLOADING`, `VERIFYING`, `PERMISSION_REQUIRED`, `READY_TO_INSTALL`, `UP_TO_DATE`, `ERROR`), reactive signal wiring between `UpdateChecker`, `UpdateDownloader`, `UpdatePromptDialog`, `HubScreen`, and `Main`.
* **Data & Storage Contract:** Ephemeral update downloads written strictly under `user://updates/` (`*.tmp` promoted to `*.apk` only after full `HashingContext.HASH_SHA256` match), bounded by `MAX_APK_BYTES = 200 * 1024 * 1024`, never touching `res://` or `user://save_data.json`, with stale APKs pruned on startup.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 strict static typing (`Array[T]`, `Dictionary[K, V]`, `@onready`, `Callable` signals, zero `assert()`, zero legacy patterns), `HTTPRequest`, `HashingContext`, `FileAccess`/`DirAccess`, UK English UI copy.
* **Significant Architectural Decisions:** Governed by [ADR-0006](adr/0006-in-app-apk-self-updater.md). No additional ADR required for this slice.
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy (`initialising`, `cancelled`, `verified`, `organisation`/`authorise`), `gdlint`/`gdformat` clean, `>= 48x48px` touch targets fitting `1280x720` & `1536x720`, strict HTTPS domain allowlist (`https://github.com/EtkoMcCooty/spellrun/releases/download/`).

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[C]` | `features/update_checker/native_updater_bridge.gd` | Safe wrapper around Android `SpellRunUpdater` singleton + platform fallback check |
| `[C]` | `features/update_checker/update_downloader.gd` | Two-phase `HTTPRequest` downloader (`.sha256` then `.apk` to `user://updates/`), SHA-256 verification, cleanup |
| `[M]` | `features/update_checker/update_checker.gd` | Parse/allowlist `.apk` & `.apk.sha256` release assets, emit `check_completed`, support manual checks |
| `[M]` | `shared/theme/arcane_theme.tres` | Frost-white & cerulean `ProgressBar` styles matching Sanctuary Hub palette |
| `[M]` | `features/update_checker/update_prompt_dialog.tscn` | Add `DownloadProgressBar` and `StatusLabel` inside `CardBody` |
| `[M]` | `features/update_checker/update_prompt_dialog.gd` | State machine connecting downloader, native bridge, permission prompt, cancel/retry, browser fallback |
| `[M]` | `features/hub/hub_screen.tscn` | Add compact `UpdatesButton` (`>= 48x48px`) in `HeaderRow` after `NavTabs` |
| `[M]` | `features/hub/hub_screen.gd` | Connect `updates_button`, emit `manual_update_check_requested`, expose manual checking/up-to-date/error methods |
| `[M]` | `main.gd` | Clean stale updates on startup, handle `check_completed` & manual checks cleanly |
| `[M]` | `docs/ROADMAP.md` & `CHANGELOG.md` | Mark `[in-app-update-downloader]` complete (`12 / 13`, `92%`) and add plain-language notes |
| `[C]` | `tests/unit/test_in_app_update_downloader.gd` | Headless SceneTree tests covering assets, SHA-256, cleanup, bridge, dialog states, and hub wiring |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Native Bridge (`features/update_checker/native_updater_bridge.gd`)
- `class_name NativeUpdaterBridge extends RefCounted`
- `const PLUGIN_SINGLETON_NAME: String = "SpellRunUpdater"`
- `_init(plugin_override: Object = null, os_name_override: String = "") -> void`
- `is_android_platform() -> bool`
- `get_native_plugin() -> Object`
- `is_native_installer_available() -> bool`
- `can_request_package_installs() -> bool`
- `open_install_permission_settings() -> bool`
- `install_apk(apk_path: String) -> Dictionary` -> returns `{"ok": bool, "code": String, "message": String, "global_path": String}`

### 4.2 Downloader & SHA-256 Verifier (`features/update_checker/update_downloader.gd`)
- `class_name UpdateDownloader extends Node`
- Signals: `download_progress(downloaded_bytes: int, total_bytes: int, ratio: float)`, `verification_started()`, `download_verified(apk_user_path: String, sha256_hex: String)`, `download_failed(error_code: String, error_message: String)`, `download_cancelled()`
- Pure statics:
  - `is_allowed_download_url(url: String) -> bool`
  - `is_safe_apk_filename(file_name: String) -> bool`
  - `parse_sha256_text(raw_text: String, expected_filename: String = "") -> String`
  - `compute_file_sha256(file_path: String) -> String`
  - `verify_apk_checksum(apk_path: String, expected_sha256: String, updates_root: String = UPDATES_DIR, max_bytes: int = MAX_APK_BYTES) -> Dictionary`
  - `cleanup_stale_updates(target_dir: String = UPDATES_DIR, keep_filename: String = "") -> int`
- Methods: `is_busy() -> bool`, `start_download(update_info: Dictionary) -> bool`, `cancel_download() -> void`

### 4.3 Release Checker (`features/update_checker/update_checker.gd`)
- New signal: `check_completed(outcome: Dictionary)`
- New const: `ALLOWED_DOWNLOAD_PREFIX: String = "https://github.com/EtkoMcCooty/spellrun/releases/download/"`
- New static: `is_allowed_download_url(url: String) -> bool`
- Extended `evaluate_release_payload(raw_text, current_ver)` returns `status`, `apk_download_url`, `apk_asset_name`, `apk_size_bytes`, `sha256_download_url`, `can_install_in_app` alongside existing keys.
- Updated `check_for_updates(force_in_headless: bool = false, is_manual: bool = false) -> void`

### 4.4 Dialog, Hub & Main Shell
- `UpdatePromptDialog.DialogState`: `HIDDEN`, `CHECKING`, `PROMPT`, `DOWNLOADING`, `VERIFYING`, `PERMISSION_REQUIRED`, `READY_TO_INSTALL`, `UP_TO_DATE`, `ERROR`
- Signals: `install_launched(apk_path: String)`, `manual_check_requested()`, preserving `update_requested(release_url: String)` and `dismissed()`
- Methods: `show_update(update_info: Dictionary) -> bool`, `show_checking() -> void`, `show_up_to_date(current_ver: String) -> void`, `show_check_error(message: String = "") -> void`, `dismiss() -> void`
- `HubScreen`: `@onready var updates_button: Button`, `signal manual_update_check_requested`, `show_update_checking()`, `show_update_up_to_date(current_ver)`, `show_update_error(message = "")`

---

## 5. System & Data Flow

```mermaid
sequenceDiagram
    autonumber
    actor Player
    participant Hub as HubScreen / Main
    participant Checker as UpdateChecker
    participant Dialog as UpdatePromptDialog
    participant DL as UpdateDownloader
    participant Bridge as NativeUpdaterBridge

    Player->>Hub: Launch or tap "Updates"
    Hub->>Checker: check_for_updates(is_manual)
    Checker-->>Hub: check_completed(outcome)
    alt Update available
        Hub->>Dialog: show_update(outcome)
        Player->>Dialog: Tap "Update Now"
        alt Android + native plugin + allowlisted .apk & .sha256
            Dialog->>DL: start_download(outcome)
            DL-->>Dialog: download_progress(...)
            DL-->>Dialog: verification_started()
            DL-->>Dialog: download_verified(apk_path, sha256)
            Dialog->>Bridge: install_apk(apk_path)
            alt Permission granted
                Bridge-->>Dialog: ok=true (native Android installer sheet)
            else Permission missing
                Bridge-->>Dialog: code="permission_required"
                Player->>Dialog: Tap "Open Settings" -> grant -> Tap "Install"
                Dialog->>Bridge: install_apk(apk_path)
            end
        else Non-Android or missing native installer
            Dialog->>Player: OS.shell_open(release_url)
        end
    else Manual check & up-to-date / error
        Hub->>Dialog: show_up_to_date / show_check_error
    end
```

---

## 6. Testing & TDD Verification Hooks

| Test File | Red-Phase Condition | Verification Scope |
| :--- | :--- | :--- |
| `tests/unit/test_in_app_update_downloader.gd` | Missing `UpdateDownloader`, `NativeUpdaterBridge`, new `UpdateChecker` fields, dialog states, `updates_button` | Asset allowlist, SHA-256 verification, cleanup, bridge permissions/fallback, dialog state machine, `HubScreen` layout (`1280x720`, `1536x720`) & `Main` wiring |
| `tests/unit/test_startup_update_check.gd` | Existing tests remain green | Backwards compatibility with existing SemVer, dismissal, URL guard, and layout tests |
| `tests/unit/test_hub_ui_overhaul.gd` & `test_hub_ux_and_spell_unlocks.gd` | Existing tests remain green | Sanctuary Hub theme, header tabs, embedded panels, and `>= 48x48px` layout invariants |

---

## 7. Rollout, PR & Post-Merge Cleanup Checklist

1. **Branch Name:** `feat/in-app-update-downloader`
2. **Pre-Merge Gates:**
   - [ ] Red phase failing test confirmed via `godot_console --headless --path . --script res://tests/test_runner.gd`.
   - [ ] Full test suite, `--import`, `check_godot_project.py`, `gdlint`, `gdformat --check`, and `--quit-after 60` pass cleanly.
   - [ ] `docs/ROADMAP.md` (`12 / 13`, `92%`) and `CHANGELOG.md` updated.
   - [ ] PR opened to `main` and audited via `sdlc-code-review`.
3. **Post-Merge Cleanup:**
   - [ ] Sync `main`, delete `feat/in-app-update-downloader`, delete `docs/FEATURE-PLAN.md`, run `sdlc-update-docs`.
