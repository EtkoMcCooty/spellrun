# Codebase Productionisation Plan (`docs/PRODUCTIONISATION-PLAN.md`)

> [!IMPORTANT]
> **Temporary In-Flight Future-State Artefact:** Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`, `docs/TEST-PLAN.md`) remains locked to the **current `Prototype` baseline** while productionisation is in flight. Once all hardening, coverage, CD provisioning, and deep review gates pass in Step 5 (Cutover & Cleanup Gate), `Project Tier` is promoted to `Production`, canonical docs are updated, a permanent ADR is recorded, and **this file MUST be deleted**.

*Initiated on: 2026-11-25 | Ecosystem: GDScript 2.0 / Godot Engine 4.7.2.stable (Android 2D) | Transition: `Prototype` -> `Production` | Research Audit: 2026-11-21 (TTL: 14 days — Fresh)*  
*Branch: `chore/productionise`*

---

## 1. Prototype Baseline & Productionisation Scope

- **Current Project Tier:** `Prototype`
- **Target Project Tier:** `Production`
- **Delivery Model & Release Target:** Offline-first Android 2D RPG — automated keystore-signed `.apk` releases (`build/android/spellrun.apk`) published to GitHub Releases for direct sideloading.
- **Existing Baseline Inventory:**
  - CI Pipeline (`.github/workflows/ci.yml`): Present and configured (`gdlint`, `gdformat --check`, `godot --headless --import`, `check_godot_project.py`, headless `SceneTree` tests, and `--quit-after 60` boot check).
  - CD Pipeline (`.github/workflows/cd.yml`): Absent (`Prototype` tier — to be provisioned via `sdlc-cd` in Slice C).
  - Existing Test Baseline: **961 passing assertions across 9 test suites (0 failures)** via `godot_console --headless --path . --script res://tests/test_runner.gd`; `uv run gdlint` and `uv run gdformat --check` pass cleanly across all 40 GDScript files.
- **Core Productionisation Gaps:**
  1. **Save System Resilience (`features/save_system/`):** Currently supports schema `v1` only with atomic `.tmp` rename writes, lacking a rolling `.bak` last-known-good backup recovery path when the primary save file is corrupted or unreadable, and lacking forward schema migration (`v1 -> v2`) preserving existing player progression without data loss.
  2. **Android Release Polish (`export_presets.cfg`, `project.godot`, `assets/icons/`):** Missing custom launcher icon (`192x192`), Android adaptive icons (`432x432` foreground, background, and monochrome), and boot splash screen imagery.
  3. **Continuous Delivery & Signing Pipeline (`.github/workflows/cd.yml`):** No automated tag-triggered release pipeline exists to decode Android keystore secrets into ephemeral `.godot/export_credentials.cfg`, build signed release `.apk` artefacts, generate `.sha256` checksums, extract dynamic release notes from `CHANGELOG.md`, and publish GitHub Releases.
  4. **Canonical Specifications & Governance:** `GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/TEST-PLAN.md`, and `docs/adr/` are still scoped to `Prototype` tier (to be promoted in Step 5 Cutover once all gates are green).

---

## 2. Upstream Research & Production Standards

*(Verified from `docs/RESEARCH.md` — audited 2026-11-21, within 14-day TTL)*

- **Verified Runtime & Toolchain Versions:**
  - **Engine & Language:** Godot Engine `4.7.2.stable` / GDScript 2.0 (`Mobile` renderer, Android API 36 target, `arm64-v8a` release `.apk` via `export_presets.cfg`)
  - **Lint & Format:** Python `3.15` (`uv` package manager, `pyproject.toml` + `uv.lock`, `gdtoolkit==4.5.0` for `gdlint` and `gdformat`)
  - **Android Build JDK:** OpenJDK `17` LTS (required baseline for Godot 4.7 Android exports)
  - **GitHub Actions Runner:** `ubuntu-26.04`
- **Target GitHub Actions & Runtime Tokens (for `sdlc-ci` & `sdlc-cd`):**
  - `{{ACTIONS_CHECKOUT_VERSION}}`: `v7` (`actions/checkout@v7`)
  - `{{ACTIONS_UPLOAD_ARTIFACT_VERSION}}`: `v7` (`actions/upload-artifact@v7`)
  - `{{ACTIONS_DOWNLOAD_ARTIFACT_VERSION}}`: `v8` (`actions/download-artifact@v8`)
  - `{{ACTIONS_SETUP_PYTHON_VERSION}}`: `v7` (`actions/setup-python@v7`)
  - `{{ACTIONS_SETUP_JAVA_VERSION}}`: `v6` (`actions/setup-java@v6`)
  - `{{GH_RELEASE_ACTION_VERSION}}`: `v3` (`softprops/action-gh-release@v3`)
  - Godot & `uv` helpers: `chickensoft-games/setup-godot@v2`, `astral-sh/setup-uv@1db35dd8eee11c5894872e0b383ae6c406cf738d # v10.4.0`
- **Required GitHub Repository Secrets & Environments (`.github/workflows/cd.yml`):**
  - `ANDROID_KEYSTORE_BASE64`: Base64-encoded Android release `.keystore`/`.jks` file written ephemerally on the runner during CD.
  - `ANDROID_KEYSTORE_USER`: Android release keystore alias (`keystore/release_user` in ephemeral `.godot/export_credentials.cfg`).
  - `ANDROID_KEYSTORE_PASSWORD`: Android release keystore / key password (`keystore/release_password` in ephemeral `.godot/export_credentials.cfg`).
  - `GITHUB_TOKEN`: Built-in GitHub Actions token (`contents: write` scoped strictly to release job) for publishing GitHub Releases.

---

## 3. Non-Functional Requirements (NFR) Hardening Checklist

### 3.1 Security & Access Control
- [x] Verify zero secrets, passwords, or local machine paths exist in `export_presets.cfg` or `project.godot`.
- [x] Keep `.godot/export_credentials.cfg`, `*.keystore`, and `*.jks` strictly gitignored; construct `.godot/export_credentials.cfg` ephemerally in `.github/workflows/cd.yml` from repository secrets and clean it up after export.
- [x] Enforce strict `user://`-only save path validation (`SaveManager.is_valid_user_path()`), rejecting `res://`, directory traversal (`..`), and control characters across primary, `.tmp`, and `.bak` files.
- [x] Audit `pyproject.toml` / `uv.lock` and project tooling for zero critical/high vulnerabilities or deprecated dependencies (`latest-deps`).

### 3.2 Save Resilience & Error Boundaries
- [x] Upgrade `SaveProfile` to `SCHEMA_VERSION = 2` with deterministic `v1 -> v2` forward migration preserving `currency`, `owned_gear_ids`, `equipped_gear_by_slot`, `unlocked_spell_ids`, `equipped_spell_ids`, and `highest_unlocked_stage`.
- [x] Reject unsupported future schema versions (`version > SCHEMA_VERSION` or `< 1`) cleanly, falling back to `.bak` recovery (if valid) or starter profile without data corruption.
- [x] Implement rolling `.bak` last-known-good backup in `SaveManager`: rotate prior valid primary save to `<save_path>.bak` before overwriting via atomic `<save_path>.tmp` rename, automatically recover from `.bak` when primary JSON is corrupted/truncated, and delete `.tmp`/`.bak` cleanly in `delete_save()`.

### 3.3 Android Release Polish & Diagnostics
- [x] Generate and import bespoke SpellRun branding under `assets/icons/`: `192x192` main launcher icon, `432x432` Android adaptive foreground/background/monochrome icons, and landscape boot splash image.
- [x] Wire `assets/icons/` paths cleanly into `export_presets.cfg` (`launcher_icons/*`, `splash_screen/icon`, `splash_screen/background_color`) and `project.godot` (`application/config/icon`, `application/boot_splash/image`, `application/boot_splash/bg_color`).
- [x] Ensure save warnings, export errors, and CI test failures emit clear contextual diagnostics with zero PII or secret leakage.

### 3.4 Build & Performance Gate
- [x] Verify clean execution across `uv run gdlint`, `uv run gdformat --check`, `godot --headless --path . --import`, `check_godot_project.py --json`, full `tests/test_runner.gd`, and `godot --headless --path . --quit-after 60`.
- [ ] Verify release `.apk` packaging (`godot --headless --path . --export-release "Android" build/android/spellrun.apk`) and SHA-256 checksum generation.

---

## 4. Test Coverage Expansion Matrix

*(To be expanded in Slice B via `sdlc-write-tests` before finalising `docs/TEST-PLAN.md` at Step 5)*

| Test Layer | Prototype Baseline | Target Production Scope | Suite Path / Command | Status |
| :--- | :--- | :--- | :--- | :--- |
| **Unit Tests** | 776 assertions across 7 unit suites | Retain all unit coverage + add release asset, icon dimension, and `export_presets.cfg` secret-hygiene assertions | `tests/unit/test_release_assets.gd` + `tests/unit/*.gd` (`godot_console --headless --path . --script res://tests/test_runner.gd`) | `[x]` |
| **Integration & Save Resilience Tests** | 113 assertions in `test_save_system.gd` | Expand with `v1 -> v2` schema migration, `.bak` backup creation & corruption recovery, future-version rejection, and `.tmp`/`.bak` cleanup | `tests/integration/test_save_system.gd` | `[x]` |
| **E2E Smoke & Boot Tests** | 72 assertions in `test_e2e_progression_smoke.gd` | Full progression loop (Stage 1 -> Boss 1 -> gear/fusion -> `v2` save/reload -> Stage 2 -> Boss 2) + headless `--quit-after 60` clean boot | `tests/smoke/test_e2e_progression_smoke.gd` & `godot_console --headless --path . --quit-after 60` | `[x]` |
| **Failure & Security Paths** | Basic corruption & `res://` rejection | Corrupt primary + intact `.bak` recovery, dual-corrupt fallback, oversized payload cap, path traversal rejection, zero hardcoded secrets in `export_presets.cfg` | `tests/integration/test_save_system.gd` & `tests/unit/test_release_assets.gd` | `[x]` |

- **Target Coverage Threshold:** 100% pass rate across all unit, integration, release-asset, and E2E smoke suites; 0 `SCRIPT ERROR` / `ERROR:` lines in headless logs; 0 `gdlint`/`gdformat` issues.
- **Verification Command:** `godot_console --headless --path . --script res://tests/test_runner.gd`

---

## 5. Productionisation Execution Ledger (Ordered Slices)

### Slice A: Save Resilience, Schema Migration & Android Release Polish
- [x] Implement `SaveProfile` `SCHEMA_VERSION = 2` (`v1 -> v2` migration + future-version guard) and `SaveManager` rolling `.bak` backup + corruption recovery + `.tmp`/`.bak` cleanup.
- [x] Generate SpellRun Android launcher icon (`192x192`), adaptive foreground/background/monochrome icons (`432x432`), and boot splash asset under `assets/icons/`, run `--import`, and wire into `export_presets.cfg` and `project.godot`.
- [x] Confirm Vertical Slice boundaries remain decoupled and clean.
- [x] Commit: `refactor(productionise): harden architecture, security invariants, and error handling`

### Slice B: Test Suite Expansion (`sdlc-write-tests`)
- [x] Expand `tests/integration/test_save_system.gd` with `v1 -> v2` migration, `.bak` recovery on primary corruption, future-version rejection, and `.bak`/`.tmp` deletion checks.
- [x] Author `tests/unit/test_release_assets.gd` verifying Android icon/splash asset existence, dimensions, `export_presets.cfg` non-secret hygiene, and `project.godot` wiring.
- [x] Run full verification suite (`gdlint`, `gdformat --check`, `check_godot_project.py`, full `test_runner.gd`) and resolve any surfaced defects strictly via `sdlc-bug-hunt`.
- [x] Commit: `test(productionise): expand unit, integration, and e2e test coverage`

### Slice C: Continuous Delivery Provisioning (`sdlc-cd`)
- [x] Audit `.github/workflows/ci.yml` (`sdlc-ci`) against `docs/RESEARCH.md` tokens and ensure release-asset/test coverage runs cleanly.
- [x] Invoke `sdlc-cd` to generate `.github/workflows/cd.yml` triggered on `v*` tags: verifies lint/tests, installs Godot `4.7.2` + export templates + OpenJDK `17`, reconstructs ephemeral `.godot/export_credentials.cfg` from GitHub Secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`), builds signed `build/android/spellrun.apk` + `.sha256`, extracts release notes from `CHANGELOG.md`, and publishes GitHub Release via `softprops/action-gh-release@v3`.
- [x] Commit: `ci(productionise): provision continuous delivery pipeline via sdlc-cd`

### Slice D: Deep Review & Dependency Hygiene (`sdlc-code-review --deep` & `latest-deps`)
- [x] Run `latest-deps` check (`uv` dependencies, `gdtoolkit`, Godot `4.7.2` strict warning flags, zero deprecation warnings, zero static errors).
- [x] Execute `sdlc-code-review --deep` (Data, Architecture, and Logic layers) and remediate **all P0 and P1 findings**.
- [ ] Verify clean headless boot check (`godot_console --headless --path . --quit-after 60`) and local Android `.apk` export build.

---

## 6. Step 5 Cutover & Cleanup Checklist
- [ ] Author permanent ADR `docs/adr/0004-productionise-tier-upgrade.md` (capturing `Prototype` -> `Production` decision drivers, `v2` save backup resilience, Android signed-APK CD pipeline, and trade-offs) and register in `docs/adr/README.md`.
- [ ] Promote future state to canonical documentation via `sdlc-update-docs` Stage 2:
  - [ ] Update `GEMINI.md`: change `> **Project Tier:** Prototype` to `> **Project Tier:** Production`, add Production verification/build commands, and refresh `> **Last Dependency & Toolchain Audit:** 2026-11-25 (TTL: 14 days)` if refreshed.
  - [ ] Expand `docs/PRD.md`: promote `Project Tier: Production`, add full Gherkin scenarios and Production NFRs (save resilience, keystore hygiene, Android release packaging).
  - [ ] Update `docs/ARCHITECTURE.md`: document `v2` save migration/backup resilience, `assets/icons/`, `.github/workflows/cd.yml`, and required GitHub Secrets.
  - [ ] Update `docs/TEST-PLAN.md`, `docs/ROADMAP.md`, and `docs/BRAINSTORM.md` tier metadata where applicable.
- [ ] **Delete `docs/PRODUCTIONISATION-PLAN.md`** cleanly (`git rm -f` / `Remove-Item`) so zero temporary planning debt remains.
- [ ] Commit cutover (`docs(evolve): complete productionise cutover, record adr, and remove temporary plan`), merge `chore/productionise` -> `main`, and resume **`sdlc-ship`** to cut the first Production release (`v1.0.0`).
