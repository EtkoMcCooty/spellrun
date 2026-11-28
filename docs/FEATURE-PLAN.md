> [!WARNING]
> **TEMPORARY IN-FLIGHT ARTEFACT (`docs/FEATURE-PLAN.md`):** This document is a just-in-time (JIT) technical blueprint for the active feature slice while work is in flight. Canonical project documentation (`GEMINI.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md`) remains locked to the current state of `main`. **Delete this file immediately upon PR merge** and run `sdlc-update-docs` to reconcile canonical documentation.

# Feature Plan: [android-apk-installer-plugin] Native Android v2 Installer Plugin, Gradle Export & CD Pipeline

> **Task Slug:** `[android-apk-installer-plugin]`  
> **Branch:** `feat/android-apk-installer-plugin`  
> **Milestone:** Milestone 5: In-App APK Self-Updater  
> **Status:** In Progress  
> **Created:** 2026-11-28  
> **Artefact Location:** `docs/FEATURE-PLAN.md` (temporary — delete upon PR merge)  
> **Architecture Decision Records (ADRs):** `docs/adr/0006-in-app-apk-self-updater.md`

---

## 1. Objective & PRD Alignment

Deliver the native Android runtime layer and Gradle build pipeline required by `NativeUpdaterBridge` (`[in-app-update-downloader]`): a lightweight Java 17 Godot v2 Android plugin (`SpellRunUpdater`), scoped `FileProvider` (`SpellRunUpdateFileProvider` limited strictly to `updates/`), deterministic Gradle template overlay tooling (`prepare_gradle_build.py`), `export_presets.cfg` Gradle Build enablement (`REQUEST_INSTALL_PACKAGES`), and `.github/workflows/cd.yml` Android SDK `android-36` + Gradle APK packaging.

* **Linked User Story:** *As a mobile player sideloading SpellRun on Android, I want SpellRun to trigger the native Android installer sheet directly over the app without opening a browser or file manager while preserving my local save data.*
* **Target Acceptance Scenarios (Gherkin):**
  ```gherkin
  Scenario: Verified APK launches native Android installer via FileProvider content URI
    Given the player has downloaded and SHA-256-verified an APK under user://updates/
    When NativeUpdaterBridge calls SpellRunUpdater.installApk(globalPath)
    Then SpellRunUpdater verifies canonical containment under updates/, checks canRequestPackageInstalls(),
    And opens Android's Package Installer sheet over a content:// URI without leaving the app

  Scenario: Automated CD produces signed Gradle-built APK bundling SpellRunUpdater
    Given GitHub Actions cd.yml runs on a SemVer release tag
    When prepare_gradle_build.py overlays android_plugins/spellrun_updater onto Godot 4.7.2's android_source.zip
    Then export_presets.cfg builds a signed APK containing SpellRunUpdater, FileProvider paths, and REQUEST_INSTALL_PACKAGES
  ```

---

## 2. Architecture & Tech Stack Alignment

* **Architecture Pattern:** Lightweight inline Godot v2 Android plugin overlaid into generated Gradle `android/build/` at build time (`android/` strictly gitignored; zero checked-in binary `.aar` files).
* **Target Slice:** `android_plugins/spellrun_updater/`, `export_presets.cfg`, `.gitignore`, `.github/workflows/cd.yml`.
* **Runtime Security Boundary:**
  * `SpellRunUpdateFileProvider extends FileProvider` avoids manifest provider class/authority collisions (`${applicationId}.updater.fileprovider`).
  * `res/xml/spellrun_updater_paths.xml` exposes only `<files-path name="updates_internal" path="updates/" />` and `<external-files-path name="updates_external" path="updates/" />`.
  * `SpellRunUpdater.installApk()` checks `canRequestPackageInstalls()`, resolves `canonicalFile`, rejects paths outside canonical `updates/`, and requires `.apk` extension before `FileProvider.getUriForFile`.
* **Verified Toolchain (`android_source.zip` `4.7.2.stable`):** `androidGradlePlugin 8.6.1`, `compileSdk 36`, `targetSdk 36`, `buildTools 36.1.0`, `javaVersion VERSION_17`, `editor_settings-4.7.tres`.

---

## 3. File Matrix (Create, Modify, Delete)

| Action | File Path | Responsibility |
| :--- | :--- | :--- |
| `[C]` | `android_plugins/spellrun_updater/.gdignore` | Exclude native Java/XML sources from Godot resource import |
| `[C]` | `android_plugins/spellrun_updater/src/main/java/com/emccooty/spellrun/updater/SpellRunUpdateFileProvider.java` | Isolated `FileProvider` subclass for APK updates |
| `[C]` | `android_plugins/spellrun_updater/src/main/java/com/emccooty/spellrun/updater/SpellRunUpdater.java` | Godot v2 `GodotPlugin` (`canRequestPackageInstalls`, `openInstallPermissionSettings`, `installApk`) |
| `[C]` | `android_plugins/spellrun_updater/src/main/res/xml/spellrun_updater_paths.xml` | Restrict `FileProvider` strictly to `updates/` paths |
| `[C]` | `android_plugins/spellrun_updater/manifest_overlay.xml` | Permission, provider, and `org.godotengine.plugin.v2.SpellRunUpdater` metadata overlay |
| `[C]` | `android_plugins/spellrun_updater/prepare_gradle_build.py` | Idempotent `android_source.zip` unpacker + XML manifest merger + overlay copier |
| `[M]` | `.gitignore` | Exclude generated `android/` Gradle build directory from Git |
| `[M]` | `export_presets.cfg` | Enable `gradle_build/use_gradle_build=true` + `REQUEST_INSTALL_PACKAGES` permission |
| `[M]` | `.github/workflows/cd.yml` | Add Android SDK setup (`android-36`, `36.1.0`), `editor_settings-4.7.tres`, Gradle prepare, APK content check |
| `[M]` | `docs/ROADMAP.md` & `CHANGELOG.md` | Mark `[android-apk-installer-plugin]` complete (`13 / 13`, `100%`) |
| `[C]` | `tests/unit/test_android_apk_installer_plugin.gd` | Contract/config/workflow tests guarding plugin, provider paths, presets, and CD workflow |

---

## 4. Interfaces & Contracts

- **Java Singleton `SpellRunUpdater` (`com.emccooty.spellrun.updater.SpellRunUpdater`)**:
  - `public String getPluginName()` -> `"SpellRunUpdater"`
  - `@UsedByGodot public boolean canRequestPackageInstalls()`
  - `@UsedByGodot public boolean openInstallPermissionSettings()`
  - `@UsedByGodot public boolean installApk(String apkPath)`
- **`prepare_gradle_build.py`**:
  - CLI: `prepare_gradle_build.py --project-root <dir> [--template-zip <zip>] [--godot-version 4.7.2.stable] [--clean]`
  - Validates resulting `AndroidManifest.xml`, Java source copy, `spellrun_updater_paths.xml`, `.gdignore`, and `.build_version`.

---

## 5. Verification Plan

1. **Red Phase:** `godot_console --headless --path . --script res://tests/test_runner.gd -- --suite=test_android_apk_installer_plugin.gd` fails on missing plugin/config/CD items.
2. **Green Phase + Local Java/Gradle Compile:**
   - Run `uv run python android_plugins/spellrun_updater/prepare_gradle_build.py --project-root . --godot-version 4.7.2.stable --clean` (and verify idempotent second run).
   - Compile `SpellRunUpdater.java` & `SpellRunUpdateFileProvider.java` cleanly via Gradle (`.\gradlew.bat compileStandardReleaseJavaWithJavac processStandardReleaseMainManifest`) or JDK 17 `javac` against Android 36 + Godot 4.7.2 libraries.
3. **Full Suite & Lint:** `gdlint`, `gdformat --check`, `check_godot_project.py`, `test_runner.gd`, and `--quit-after 60` pass with 0 errors.
