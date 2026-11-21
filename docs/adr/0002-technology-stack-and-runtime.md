# [ADR-0002] Technology Stack, Project Tier & Runtime Baseline

* **Status:** Accepted
* **Date:** 2026-11-21
* **Deciders:** Project Owner, Antigravity SDLC Blueprint

## Context & Problem Statement
We are building an offline-first, landscape 2D sidescrolling mage action-RPG targeting Android devices, featuring gear-driven character stats, spell fusion, and boss encounters, with local `.apk` sideloading for physical testing.

## Decision Drivers
* Rapid 2D prototyping with native mobile touch controls and smooth 60 FPS performance on mid-range Android hardware.
* Verified, reproducible headless CI linting and testing without brittle third-party runtime dependencies.
* Integration with configured `blender` MCP (2D sprite-sheet asset generation) and `godot` MCP (scene construction and debugging).

## Considered Options
* Godot Engine `4.7.2.stable` with GDScript 2.0 (Mobile renderer)
* Flutter / Flame Engine (Dart)
* Unity (C#)

## Decision Outcome
Chosen option: "Godot Engine `4.7.2.stable` with GDScript 2.0 (Mobile renderer)", because Godot 4.7.2 is verified and installed locally, provides built-in 2D physics (`CharacterBody2D`), `TileMapLayer`, native `VirtualJoystick` touch controls, first-class `.apk` export via OpenJDK 17, and direct integration with the workspace's `godot` MCP server and `.agents/skills/godot/` guidance. We also adopt **`Prototype` Project Tier** to keep initial specifications and delivery lean (`sdlc-ci` active now; `sdlc-cd` deferred).

### Positive Consequences
* Zero runtime package bloat; core RPG systems compile natively in GDScript 2.0 with strict static typing.
* Built-in headless CLI (`godot --headless`) enables deterministic CI script validation and `SceneTree` unit testing.
* Native Android `.apk` export pipeline supports direct device sideloading.

### Negative Consequences & Trade-offs
* Godot's `--headless` CLI exits `0` even on script errors or failed `assert()`, requiring an explicit `SceneTree` runner (`quit(1 if failed > 0 else 0)`) and log checks in CI.
* Android `.apk` compilation requires OpenJDK 17 and matching `4.7.2.stable` export templates.
