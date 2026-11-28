# [ADR-0006] In-App APK Self-Updater via Native Android Package Installer

* **Status:** Accepted
* **Date:** 2026-11-28
* **Deciders:** Project Owner, Antigravity SDLC (`sdlc-new-feature`)

## Context & Problem Statement
[ADR-0005](0005-non-blocking-startup-update-check.md) introduced a non-blocking startup check against the public GitHub Releases API that notifies players when a newer release exists and hands off installation to the device browser via `OS.shell_open()`. In practice, testers and players want updates to happen from **within SpellRun** (downloaded in-app and installed in-place over the existing package without manually navigating a browser or file manager), whilst preserving `user://save_data.json`, zero embedded secrets, and strict APK integrity guarantees.

Because non-rooted Android does not allow an unprivileged third-party app to silently overwrite its own `.apk` binary without an OS installation confirmation sheet, SpellRun must combine an in-app downloader and cryptographic verifier in GDScript with a minimal native Android bridge capable of invoking Android's Package Installer over a `FileProvider` `content://` URI.

## Decision Drivers
* **Android OS Security Boundaries:** Modern Android (API 26+) requires `android.permission.REQUEST_INSTALL_PACKAGES` (plus the user's one-time *"Install unknown apps"* toggle) and forbids sharing raw `file://` URIs across processes, requiring `androidx.core.content.FileProvider` (`content://` URIs) to launch `Intent.ACTION_VIEW` for `application/vnd.android.package-archive`.
* **Stock Export Template Limitation:** Godot 4.7 prebuilt Android export templates (`gradle_build/use_gradle_build=false`) do not expose configurable `FileProvider` XML path declarations or custom native `GodotPlugin` bindings for invoking the Android package installer intent from GDScript.
* **Cryptographic Integrity & Domain Isolation:** Every downloaded `.apk` must originate strictly from `https://github.com/EtkoMcCooty/spellrun/releases/download/`, obey a bounded file-size limit inside `user://updates/`, and pass full `HashingContext.HASH_SHA256` verification against the release's `.apk.sha256` artefact before launching the installer.
* **Save Continuity & Bootstrap Path:** Signing releases consistently with the same CI release keystore guarantees Android upgrades in-place whilst keeping `user://save_data.json` intact. Players need one manual sideload of `v1.2.0` to install the native updater capability, after which all future releases upgrade in-place from inside the app.
* **Zero Bloat in Version Control:** Do not commit prebuilt `.aar` binaries or unpacked Godot `android/build/` template source trees to git; store only our lightweight Java plugin and manifest overlay cleanly under `android_plugins/spellrun_updater/` (excluded from Godot resource import via `.gdignore`) and assemble the Gradle build deterministically in `.github/workflows/cd.yml`.

## Considered Options
* **Option 1: Retain Browser Handoff (`OS.shell_open()` from ADR-0005)** — Requires no Gradle build or native Android plugin, but forces users out to a browser download and manual file-manager installation on every release.
* **Option 2: Silent In-App `.pck` Content Hot-Patching** — Loads script/scene/asset `.pck` packs via `ProjectSettings.load_resource_pack()` without an OS prompt, but cannot upgrade the native Godot runtime, Android manifest permissions, icons, or the OS-visible Android `versionCode` / `versionName`.
* **Option 3: In-App APK Download + SHA-256 Verification + Lightweight Java Godot v2 Android Plugin (`SpellRunUpdater`) with Gradle Build Export** — Downloads `.apk` and `.apk.sha256` in-app into `user://updates/` with live progress, verifies the SHA-256 digest in GDScript, prompts for *"Install unknown apps"* permission if disabled, and triggers Android's native **"Update this app?"** sheet directly over SpellRun.

## Decision Outcome
Chosen option: **Option 3 ("In-App APK Download + SHA-256 Verification + Lightweight Java Godot v2 Android Plugin with Gradle Build Export")**, amending [ADR-0005](0005-non-blocking-startup-update-check.md)'s installation handoff whilst retaining its unauthenticated GitHub Releases API check, `5.0s` check timeout, SemVer comparison, and silent offline fallback.

Additionally, SpellRun adds a compact manual **"Updates"** button in the `HubScreen` header alongside the automatic startup check so players can inspect version status or initiate an in-app update on demand without leaving the Sanctuary Hub. On non-Android platforms (Windows/Linux/headless), the updater cleanly falls back to `OS.shell_open()` against the allowlisted release URL.

### Positive Consequences
* Android players download, verify, and initiate full in-place `.apk` upgrades directly inside SpellRun with live progress feedback and zero browser or file-manager steps.
* `user://save_data.json` and rolling `.bak` saves remain intact across in-place upgrades signed by the existing release keystore.
* Cryptographic SHA-256 verification and strict `https://github.com/EtkoMcCooty/spellrun/releases/download/` allowlisting protect against corrupted downloads and tampered URLs.
* Repository history remains free of committed `.aar` binaries or generated Android SDK build trees.

### Negative Consequences & Trade-offs
* Switches Android exports in `export_presets.cfg` from legacy prebuilt templates to `gradle_build/use_gradle_build=true`, adding Android SDK (`platforms;android-36`, `build-tools`) provisioning and Gradle build time to `.github/workflows/cd.yml` and local APK builds.
* Adds `android.permission.REQUEST_INSTALL_PACKAGES` and dedicated `SpellRunUpdateFileProvider` (`${applicationId}.updater.fileprovider`) scoped strictly to `updates/` via `<files-path name="updates_internal" path="updates/" />` and `<external-files-path name="updates_external" path="updates/" />`; first-time updaters must toggle *"Allow from this source"* once in Android Settings.
* Requires one final manual sideload of `v1.2.0` onto devices running `v1.1.x` before in-app installation becomes active for subsequent releases.
