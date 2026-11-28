# [ADR-0005] Non-Blocking Startup Update Check via Public GitHub Releases API

* **Status:** Accepted (amended by [ADR-0006](0006-in-app-apk-self-updater.md) for in-app APK installation)
* **Date:** 2026-11-28
* **Deciders:** Project Owner, Antigravity SDLC (`sdlc-new-feature`)

## Context & Problem Statement
SpellRun (`Production` tier) distributes signed Android `.apk` releases via `.github/workflows/cd.yml` for direct device sideloading. Because sideloaded `.apk` builds do not receive Play Store auto-updates, testers and players on Android phones need an automatic startup prompt whenever a newer version has been published, while preserving 100% offline-capable gameplay, zero PII collection, and zero embedded secrets.

## Decision Drivers
* **Zero Secrets in Client Artefacts:** The `.apk` must never embed GitHub tokens or credentials. Since `EtkoMcCooty/spellrun` is public, unauthenticated read-only HTTPS requests to GitHub Releases require no secret material.
* **Offline-First Resilience:** Gameplay, saves (`user://save_data.json`), and Sanctuary Hub navigation must continue working with zero blocking overlays or error popups when offline, timed out, or rate-limited (`403`).
* **Secure Update Delivery:** The app must never silently download or execute untrusted binaries; it must enforce `https://`, validate an explicit `https://github.com/EtkoMcCooty/spellrun/` domain allowlist, and hand off installation to the device browser (`OS.shell_open()`) so Android's Package Installer verifies the release APK signature.
* **Minimal Infrastructure Overhead:** Reuse existing SemVer GitHub Releases produced by `.github/workflows/cd.yml` rather than maintaining separate hosting pipelines.

## Considered Options
* **Option 1: Remain 100% network-free (manual GitHub Release checks)** — Zero Android `INTERNET` permission, but sideload testers miss new builds unless they manually visit GitHub.
* **Option 2: Direct unauthenticated HTTPS `GET` to GitHub Releases API (`/repos/EtkoMcCooty/spellrun/releases/latest`)** — Zero secrets, zero additional server/Pages setup, works immediately with `.github/workflows/cd.yml` releases, and degrades silently offline or on API rate limits (`60 req/hr` per IP).
* **Option 3: Static `latest.json` hosted via GitHub Pages** — Avoids GitHub API's `60 req/hr` per-IP limit, but requires enabling GitHub Pages and adding a Pages deployment step to `.github/workflows/cd.yml`.

## Decision Outcome
Chosen option: **Option 2 ("Direct unauthenticated HTTPS `GET` to GitHub Releases API")**, executed once per app launch in the background with a short timeout (`5.0s`), `permissions/internet=true` in `export_presets.cfg`, `application/config/version` tracked in `project.godot`, strict HTTPS domain validation, and a non-blocking modal dialog (`UpdatePromptDialog`) on the Sanctuary Hub offering **"Update"** and **"Later"** (dismissing for the current launch session).

### Positive Consequences
* Android sideload testers see an immediate, clear update prompt on launch whenever a newer SemVer GitHub Release exists.
* Zero secrets or tokens live inside the APK, and Android still verifies the APK signing key during browser-assisted installation.
* Reuses existing `.github/workflows/cd.yml` releases with zero extra infrastructure.

### Negative Consequences & Trade-offs
* Adds `android.permission.INTERNET` (`permissions/internet=true`) solely for this optional startup check; `docs/PRD.md` and `docs/ARCHITECTURE.md` shift from "zero network dependencies" to "100% offline-capable gameplay with an optional startup release check".
* Unauthenticated GitHub API requests share a `60 req/hr` per-IP limit (mitigated by checking only once per launch and failing silently on `403`/network errors).
* Release version bumps (`sdlc-ship`) must keep `application/config/version` in `project.godot` aligned with `export_presets.cfg` (`version/name`).
