# Project Guidelines & Rules

> This file is auto-discovered by the agent environment at workspace root to enforce project constraints, coding standards, and commands across all turns.

> **Project Tier:** Production  
> **Last Dependency & Toolchain Audit:** 2026-11-21 (TTL: 14 days)  

## 1. Project Overview & Architecture
- **Tech Stack:** GDScript 2.0 / Godot Engine `4.7.2.stable` (2D, Mobile renderer, Android-first landscape), Python `3.15` (`gdtoolkit` `4.5.0` for `gdlint`/`gdformat`), OpenJDK `17` LTS (for Android Gradle `.apk` export), plus `blender` MCP (2D sprite-sheet asset generation) and `godot` MCP (scene construction and debugging).
- **Delivery Model:** Client Applications (Mobile) — 100% offline-first single-player Android `.apk` distributed via automated signed GitHub Releases (`.github/workflows/cd.yml`) and direct sideloading for device testing.
- **Local Execution Command:** `godot --path .` (and direct Android `.apk` export for sideloading onto device).

## 2. Coding Standards & Conventions
- **UK English Standard:** Always use UK English / British spelling (`modernise`, `productionise`, `behaviour`, `colour`, `analyse`, `artefact`, `initialise`, `catalogue`, `synchronise`) across all code comments, documentation, UI copy, and generated artefacts.
- **Documentation & Modern Idioms:** Maintain documentation integrity, preserve docstrings, and strictly follow verified Godot 4.7 / GDScript 2.0 idioms in [docs/RESEARCH.md](docs/RESEARCH.md) (full static typing, `Array[T]`, `Dictionary[K, V]`, `@abstract`, `@export`, `@onready`, `Callable` signal connections, `is_inside_tree()` coroutine guards, native `VirtualJoystick`, `TileMapLayer`, `CharacterBody2D` + zero-arg `move_and_slide()`, `create_tween()`, `user://` persistence). Strictly avoid prohibited legacy patterns (`export`/`onready`/`yield()`, string `connect()`, `KinematicBody2D`, monolithic `TileMap`, `Tween` node, bare `assert()` in CI, writing saves to `res://`).
- **Architecture Pattern:** Follow **Vertical Slice Architecture** (organise gameplay domains under `res://features/<slice>/` containing scene UI/presentation, logic, and data, with `res://shared/` for pure `Resource` contracts and event buses).
- Adhere strictly to project architecture patterns documented in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
- **Godot Skills & Game Feel:** When designing, implementing, or reviewing Godot features (`sdlc-build-feature`, `sdlc-write-tests`, `sdlc-code-review`), read and apply the `.agents/skills/godot/` and `.agents/skills/game-feel/` guidelines alongside [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
- **Visual Asset Pipeline (`blender` MCP):** When generating or updating visual game assets (such as sprite sheets for characters, bosses, gear, and spell VFX), use the configured `blender` MCP server.
- **Scene Authoring & Runtime Debugging (`godot` MCP):** When authoring, modifying, or debugging Godot scenes and nodes, use the configured `godot` MCP server (`create_scene`, `add_node`, `load_sprite`, `save_scene`, `run_project`, `get_debug_output`, `update_project_uids`).
- Keep changes atomic, clean, and tested.

## 3. Package Management & Tooling
- **Engine & Tooling Manager:** Godot `4.7.2.stable` (`project.godot`), Python `uv` (`pyproject.toml` + `uv.lock`, pinning `gdtoolkit==4.5.0`).
- Always install/manage Python dev tooling via `uv` (`uv sync --locked --dev`) and keep `.godot/` and `.venv/` excluded from version control (`.godot/export_credentials.cfg` secrets must never be committed).
- Refresh [docs/RESEARCH.md](docs/RESEARCH.md) and the `Last Dependency & Toolchain Audit` date above via `sdlc-research` whenever the 14-day TTL expires.

## 4. Verification & Testing Commands
*(On Windows PowerShell, use `godot_console` instead of `godot` so stdout/stderr appears in the terminal.)*
- **Lint & Format:** `uv run gdlint main.gd features/ shared/ tests/ && uv run gdformat --check main.gd features/ shared/ tests/`
- **Import & Project Integrity Check:** `godot --headless --path . --import && uv run python .agents/skills/godot/godot-nodes-scenes/scripts/check_godot_project.py . --json`
- **Run Tests:** `godot --headless --path . --script res://tests/test_runner.gd` (or `godot_console --headless --path . --script res://tests/test_runner.gd` on Windows)
- **Build Artefact (Smoke Pack / Signed APK):** `godot --headless --path . --quit-after 60` and automated tag-triggered release `.apk` + `.sha256` packaging in `.github/workflows/cd.yml` (paired with `.github/workflows/ci.yml` on PRs/`main`); locally: `godot --headless --path . --export-release "Android" build/android/spellrun.apk`

## 5. User-Facing Changelog & Release Notes
- **Source of Truth:** Maintain plain-language, jargon-free entries in `CHANGELOG.md` (under `## [Unreleased]` during development) for every user-visible feature, change, or fix.
- **Tone (No Technical Jargon):** Describe what the user can now do or what improved in simple, everyday language. Avoid raw git commit messages, internal symbol/class names, git slugs (`[<slug>]`), and PR numbers.
- **Hotfixes:** Urgent fixes and bug patches must explicitly carry the `hotfix:` prefix (e.g. `- hotfix: Fixed spell fusion button failing to deduct currency`).
