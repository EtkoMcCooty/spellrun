# [ADR-0003] Offline Save Persistence & Vertical Slice Boundaries

* **Status:** Accepted
* **Date:** 2026-11-21
* **Deciders:** Project Owner, Antigravity SDLC Blueprint

## Context & Problem Statement
A *Monster Hunter*-inspired gear-driven stat system and currency-based spell fusion system require reliable offline persistence on Android and clean separation between RPG domain logic and 2D Godot scene nodes so gameplay calculations remain testable in headless CI.

## Decision Drivers
* `res://` is read-only inside exported Android `.apk` / `.pck` bundles.
* Core stat derivation, fusion recipe resolution, and save serialisation must execute without instantiating graphics/audio scene trees.
* Feature development should stay isolated per domain to prevent spaghetti dependencies across player, UI, stages, and bosses.

## Considered Options
* Scene-coupled scripts writing directly to `res://`
* Vertical Slice Architecture (`res://features/<slice>/`) with pure `Resource` models in `res://shared/` and `user://` JSON persistence

## Decision Outcome
Chosen option: "Vertical Slice Architecture (`res://features/<slice>/`) with pure `Resource` models in `res://shared/` and `user://` JSON persistence", because isolating data contracts in typed `Resource` / `RefCounted` classes makes RPG maths 100% unit-testable in headless `SceneTree` runs, while `user://save_data.json` guarantees writable offline persistence on Android devices.

### Positive Consequences
* Gear stat recalculation and spell fusion logic can be verified deterministically in CI without rendering frames.
* Cross-slice communication flows through typed `GameEvents` signals rather than fragile cross-scene `$NodePath` lookups.
* Missing or corrupt save files fall back cleanly to a starter profile.

### Negative Consequences & Trade-offs
* Shared `.tres` gear/spell templates must be deep-duplicated (`duplicate_deep(Resource.DEEP_DUPLICATE_ALL)`) before any runtime mutation to avoid mutating shared resource caches.
