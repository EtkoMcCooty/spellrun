> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [startup-update-check] Non-Blocking Startup Update Notification

> **Task Slug:** `[startup-update-check]`  
> **Branch:** `feat/startup-update-check`  
> **Milestone:** Milestone 4: Hub UI Overhaul & Spell Loadout (v1.1.0)  
> **Status:** In Progress  
> **Created:** 2026-11-28  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** `docs/adr/0005-non-blocking-startup-update-check.md`  

---

## 1. Objective & PRD Alignment

Deliver a non-blocking, once-per-launch startup update check against the public GitHub Releases API (`https://api.github.com/repos/EtkoMcCooty/spellrun/releases/latest`) and display a clean modal dialog (`UpdatePromptDialog`) on the Sanctuary Hub whenever a newer non-draft, non-prerelease version is published. Offline errors, timeouts, rate limits, malformed responses, and unsafe URLs fail silently without impacting offline play.

* **Linked User Story:** *As a mobile player and APK sideload tester, I want SpellRun to check for a newer release once on startup and show a clear update prompt when one is available so that I know when to install the latest build without breaking offline play.*
* **Target Acceptance Scenarios (Gherkin):**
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

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Vertical Slice Architecture (`res://features/update_checker/` coordinated by `main.gd` and presented on `features/hub/hub_screen.tscn`)
* **Target Layer / Slice:** `features/update_checker/`, `features/hub/`, `main.gd`, `project.godot`, `export_presets.cfg`
* **State & Runtime Flow:** `Main._ready()` creates `UpdateChecker` once per launch, calls `check_for_updates()`, caches any valid `update_info`, presents `UpdatePromptDialog` on `HubScreen` unless dismissed (`_update_prompt_dismissed`), and suppresses repeat prompts on `"Later"` across Hub/Stage transitions.
* **Data & Storage Contract:** Zero `SaveProfile` changes; `project.godot` stores `application/config/version="1.0.0"` and `export_presets.cfg` enables `permissions/internet=true`.
* **Verified Dependencies & Idioms (`docs/RESEARCH.md`):** Godot `4.7.2.stable`, GDScript 2.0 strict typing, native `HTTPRequest` (`timeout = 5.0`), `OS.shell_open()`, `SafeAreaHelpers`, `gdtoolkit==4.5.0`, audited 2026-11-21 (within 14-day TTL).
* **Significant Architectural Decisions:** Recorded in [docs/adr/0005-non-blocking-startup-update-check.md](adr/0005-non-blocking-startup-update-check.md).
* **Project Conventions & Safety Rules (`GEMINI.md`):** UK English copy, `>= 48x48px` touch targets, strict HTTPS domain allowlist (`https://github.com/EtkoMcCooty/spellrun/`), zero network calls in headless CI (`DisplayServer.get_name() == "headless"`).

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Layer / Responsibility |
| :--- | :--- | :--- |
| `[M]` | `project.godot` | Track `config/version="1.0.0"` under `[application]` |
| `[M]` | `export_presets.cfg` | Enable `permissions/internet=true` for Android release check |
| `[C]` | `features/update_checker/update_checker.gd` | Pure SemVer/JSON/URL validation + non-blocking `HTTPRequest` client |
| `[C]` | `features/update_checker/update_prompt_dialog.gd` | Modal controller with injectable `url_opener` and `"Update"` / `"Later"` handlers |
| `[C]` | `features/update_checker/update_prompt_dialog.tscn` | Dimmed modal overlay + centered card with `>= 48x48px` buttons |
| `[M]` | `features/hub/hub_screen.tscn` | Embed `UpdatePromptDialog` overlay on `HubScreen` |
| `[M]` | `features/hub/hub_screen.gd` | Expose `show_update_prompt()`, `dismiss_update_prompt()`, and `update_prompt_dismissed` |
| `[M]` | `main.gd` | Run startup check once per launch and manage once-per-launch prompt presentation |
| `[C]` | `tests/unit/test_startup_update_check.gd` | Offline unit, security, UI modal, integration, and layout tests |
| `[M]` | `docs/ROADMAP.md` | Mark `[startup-update-check]` complete (`10 / 11`, `91%`) |
| `[M]` | `CHANGELOG.md` | Plain-language UK English entry under `## [Unreleased]` |

---

## 4. Classes, Functions & Interface Signatures

### 4.1 Pure Helpers & Service (`UpdateChecker`)

| File | Class / Function | Signature | Responsibility & Mutations |
| :--- | :--- | :--- | :--- |
| `features/update_checker/update_checker.gd` | `UpdateChecker.parse_semver` | `static func parse_semver(raw_version: String) -> PackedInt32Array` | Parses `v?X.Y.Z` strictly; returns empty on pre-releases or invalid tokens |
| `features/update_checker/update_checker.gd` | `UpdateChecker.is_newer_version` | `static func is_newer_version(current_ver: String, candidate_ver: String) -> bool` | Compares parsed SemVer tuples cleanly |
| `features/update_checker/update_checker.gd` | `UpdateChecker.is_allowed_release_url` | `static func is_allowed_release_url(url: String) -> bool` | Enforces `https://github.com/EtkoMcCooty/spellrun/` and rejects whitespace/control chars |
| `features/update_checker/update_checker.gd` | `UpdateChecker.evaluate_release_payload` | `static func evaluate_release_payload(raw_text: String, current_ver: String) -> Dictionary` | Parses GitHub `/releases/latest` JSON, filters drafts/prereleases, validates URL |
| `features/update_checker/update_checker.gd` | `UpdateChecker.handle_http_result` | `static func handle_http_result(result: int, response_code: int, body: PackedByteArray, current_ver: String) -> Dictionary` | Fails silently on non-OK HTTP/network results; delegates valid 200 bodies to `evaluate_release_payload` |
| `features/update_checker/update_checker.gd` | `UpdateChecker.check_for_updates` | `func check_for_updates(force_in_headless: bool = false) -> void` | Guarded once per launch; skips network in headless mode unless forced |

### 4.2 Modal & Router Interfaces

| File | Component / Handler | Signature / Props / State | State Transitions & Events |
| :--- | :--- | :--- | :--- |
| `features/update_checker/update_prompt_dialog.gd` | `UpdatePromptDialog` | `show_update(update_info: Dictionary) -> bool`, `dismiss() -> void`, `url_opener: Callable` | Validates release URL before showing; emits `update_requested(url)` or `dismissed()` |
| `features/hub/hub_screen.gd` | `HubScreen` | `signal update_prompt_dismissed`, `show_update_prompt()`, `dismiss_update_prompt()` | Hosts `UpdatePromptDialog` overlay cleanly over all Hub tabs |
| `main.gd` | `Main` | `update_checker: UpdateChecker`, `_pending_update_info`, `_update_prompt_dismissed` | Launches check once in `_ready()`, mounts modal on `HubScreen`, remembers dismissal |

---

## 5. Testing & TDD Verification Hooks

| Test File | Test Level | Red-Phase Failure Condition | Acceptance Verification (Given / When / Then) |
| :--- | :--- | :--- | :--- |
| `tests/unit/test_startup_update_check.gd` | Config & Unit | Missing `config/version`, `permissions/internet=true`, or `UpdateChecker` | **Given** SemVer tags, payloads & HTTP error codes, **When** evaluated, **Then** valid newer releases pass and drafts/prereleases/403/404/unsafe URLs fail silently |
| `tests/unit/test_startup_update_check.gd` | Component & Hub/Main | Missing `UpdatePromptDialog` or Hub/Main wiring | **Given** mocked `update_available` emission on `Main`, **When** `"Later"` is pressed and stage transitions occur, **Then** modal dismisses and does not reappear in the same session |
| `tests/unit/test_startup_update_check.gd` | Layout | Viewport overflow or `< 48px` buttons | **Given** `1280x720` and `1536x720` `SubViewport`s, **When** modal is open, **Then** all controls fit inside screen and `"Update"`/`"Later"` are `>= 48x48px` |
