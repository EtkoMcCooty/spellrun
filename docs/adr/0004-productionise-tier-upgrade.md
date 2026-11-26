# [ADR-0004] Upgrade Project Tier from Prototype to Production

* **Status:** Accepted
* **Date:** 2026-11-26
* **Deciders:** Project Owner, Antigravity SDLC Evolve (`productionise`)

## Context & Problem Statement
All 8/8 Prototype roadmap slices (`Milestone 1` through `Milestone 3`) are complete and verified in headless CI. To distribute **SpellRun** reliably beyond local development builds, the project needs to graduate from `Prototype` tier to `Production` tier—eliminating single-file save corruption risk, adding branded Android launcher and splash screen assets, tightening release hygiene tests, and provisioning an automated Continuous Delivery pipeline for signed Android `.apk` releases on GitHub Releases.

## Decision Drivers
* **Offline Save Durability:** Players on mobile devices must never lose progression if a save write is interrupted or a legacy `v1` save exists on disk.
* **Zero-Secret Signing Hygiene:** Android release keystores and passwords must never enter version control (`export_presets.cfg` or Git history), whilst still enabling automated signed `.apk` builds on SemVer tags.
* **Android Release Polish:** Production sideloading requires dedicated `192x192` launcher icons, `432x432` adaptive icons (foreground, background, monochrome), and boot splash imagery.
* **Strict Release Verification:** Every release artefact must pass `gdlint`, `gdformat --check`, `check_godot_project.py`, all headless `SceneTree` suites, and `--quit-after 60` smoke boot before packaging and publication.

## Considered Options
* **Option 1: Remain on `Prototype` tier with manual local APK exports** — Lowest immediate effort, but lacks rolling `.bak` save recovery, forward schema migration, branded Android icons, and reproducible tag-triggered Continuous Delivery.
* **Option 2: Upgrade to `Production` tier targeting GitHub Releases signed `.apk` CD (`cd.yml`)** — Hardens offline save persistence (`v1 -> v2` + `.bak`), delivers custom Android icons/splash, expands test coverage, and provisions `.github/workflows/cd.yml` for automated signed `.apk` + `.sha256` GitHub Releases whilst keeping Google Play `.aab` as a clean future extension.
* **Option 3: Target both GitHub Releases `.apk` and Google Play `.aab` upfront** — Adds Gradle `.aab` build tooling, Play Console onboarding/closed-testing prerequisites, and dual signing-key management before an account is configured.

## Decision Outcome
Chosen option: **Option 2 ("Upgrade to `Production` tier targeting GitHub Releases signed `.apk` CD")**, because it satisfies every reliability, security, and release-polish requirement for direct Android sideloading immediately whilst keeping the export preset cleanly extensible to `.aab` later.

### Before / After Matrix

| Dimension | Before (`Prototype` Tier) | After (`Production` Tier) |
| :--- | :--- | :--- |
| **Project Tier (`GEMINI.md`)** | `Prototype` | `Production` |
| **Save Schema & Recovery** | `SCHEMA_VERSION = 1`; atomic `.tmp` write only (corrupt primary wiped to starter) | `SCHEMA_VERSION = 2` (`saved_at_unix`), deterministic `v1 -> v2` migration, rolling `.bak` backup & recovery, future-version rejection (`v3+`) |
| **Android Release Assets** | Unset launcher/adaptive icons and default splash screen | Custom `assets/icons/` (`192x192` launcher, `432x432` adaptive foreground/background/monochrome, `512x512` splash) wired in `export_presets.cfg` & `project.godot` |
| **Automated Test Suite** | 961 assertions across 9 suites | 1,065 assertions across 10 suites (`test_release_assets.gd` + expanded save resilience & `.bak` boot recovery tests in `test_save_system.gd`) |
| **Delivery Pipeline** | `.github/workflows/ci.yml` only (`cd.yml` absent) | `.github/workflows/ci.yml` + tag-triggered `.github/workflows/cd.yml` (ephemeral keystore signing, signed `.apk` + `.sha256`, 3-tier changelog, GitHub Release) |

### Positive Consequences
* Legacy `v1` player saves upgrade transparently to `v2` without losing currency, gear, spells, or unlocked stages, and corrupted primary saves recover from `.bak`.
* Release `.apk` builds are reproducible, verified in CI prior to signing, checksummed (`sha256sum`), and completely free of committed keystore secrets.
* Pushing any `v*.*.*` tag automatically publishes a signed `.apk` GitHub Release with curated release notes from `CHANGELOG.md`.

### Negative Consequences & Trade-offs
* Maintainers must configure three GitHub repository secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_USER`, `ANDROID_KEYSTORE_PASSWORD`) before tag-triggered CD signing succeeds.
* Save schema range constants (`1..2`) are maintained independently in `SaveProfile`, `GearInventory`, and `SpellBook` to preserve strict Vertical Slice decoupling across `features/*`.
* Google Play Console `.aab` packaging is deferred to a future milestone when store publication is desired.
