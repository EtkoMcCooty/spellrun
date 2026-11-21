# Technology & Domain Research Brief (`docs/RESEARCH.md`)

> **Last Dependency & Toolchain Audit:** 2026-11-21 (TTL: 14 days)  
> **Target Ecosystem:** GDScript 2.0 / Godot Engine 4.7.2 (2D, Android-first)  
> **Research Mode:** Full Discovery  

---

## 1. Executive Summary & Domain Landscape
- **Project Problem Domain:** Offline-first 2D sidescrolling mage action-RPG for Android (landscape orientation) featuring gear-driven character stats (inspired by *Monster Hunter*), 2 progressive stages with escalating boss fights, and a currency-driven spell fusion system, backed by Blender MCP sprite-sheet generation and Godot MCP scene/runtime tooling.
- **Key Architectural Challenges:**
  1. Decoupling gear-derived stat calculation, spell fusion recipes, and local save persistence from 2D scene tree nodes so core RPG logic is unit-testable in headless CI (`godot --headless`).
  2. Delivering responsive 60 FPS mobile touch controls (using Godot 4.7's native `VirtualJoystick`), landscape camera framing, and tactile game feel across diverse Android aspect ratios and safe areas.
  3. Automating Godot headless asset/script compilation (`.godot/` import cache + explicit `SceneTree.quit(exit_code)` test runner) and Android `.apk` export builds using OpenJDK 17 and matching Godot `4.7.2.stable` export templates.

---

## 2. Target Language & Runtime Baseline (Pillar 1 — Mandatory First Step)

> [!IMPORTANT]
> Always verify the latest stable or active LTS language release **before** selecting frameworks, packages, or idioms.

| Language / Runtime | Verified Latest Stable / Active LTS | Placeholder Token | Channel & Support Window | Justification |
| :--- | :--- | :--- | :--- | :--- |
| **Godot Engine / GDScript 2.0** | `4.7.2.stable` (released 2026-08-18; local MCP verified `4.7.2.stable.official.ed1daf0bf`) | `N/A (engine pinned in project.godot & setup-godot)` | Current stable 4.7.x branch (4.8 in beta/preview) | Official upstream stable release; matches installed Godot binary and `.agents/skills/godot/` guidance |
| **Python (CI Linting Tooling)** | `3.15.2` (released 2026-10-25; `3.14` default on `ubuntu-26.04`) | `{{PYTHON_VERSION}}` | Latest stable (`3.15.x` active) | Runs `gdtoolkit` (`gdlint` and `gdformat`) and `.agents/skills/godot/godot-nodes-scenes` project checks in CI |
| **Java (Android APK Build JDK)** | `17` (Android Gradle Plugin baseline; `25` is latest Java LTS) | `{{JAVA_VERSION}}` | Active LTS (`17` required by Godot 4 Android Gradle pipeline) | Official Godot 4.7 Android export toolchain requirement for Gradle builds and `.apk` signing |

---

## 3. Target Language Best Practices & Modern Idioms (Pillar 2)

### 3.1 Modern Language Syntax & Release Idioms
- **Release-Specific Features (GDScript 2.0 / Godot 4.7):**
  - Full static typing on members, parameters, and return types, including typed arrays (`Array[SpellResource]`) and typed dictionaries (`Dictionary[StringName, Resource]`, Godot 4.4+).
  - `@abstract` base classes and methods (Godot 4.5+) for shared spell/enemy/boss contracts, alongside `@export`, `@export_range`, `@onready`, and `@warning_ignore`.
  - Godot 4.7 behaviour updates: overridden methods inherit parent return-type contracts and must return a value on every path; assigning single elements of packed arrays does not invoke property setters (reassign the full packed array instead); native `VirtualJoystick` (`Control`) handles mobile touch movement without third-party plugins.
  - First-class `Callable` signal connections (`signal_name.connect(_on_handler)`), `await` coroutines guarded by `is_inside_tree()`, and `SceneTreeTimer` (`get_tree().create_timer(...)`) for safe delays.
  - Deep-copy shared `.tres` templates with `resource.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)` (or `duplicate(true)`) before mutating gear or spell instances at runtime.
- **Code Blueprint:**
  ```gdscript
  class_name MageStats
  extends Resource

  @export var max_health: int = 100
  @export var spell_power: float = 10.0

  static func compute_from_gear(gear_slots: Dictionary[StringName, Resource]) -> MageStats:
      var stats := MageStats.new()
      for slot: StringName in gear_slots:
          var piece := gear_slots[slot]
          if piece != null:
              stats.max_health += int(piece.get("bonus_health"))
              stats.spell_power += float(piece.get("bonus_power"))
      return stats
  ```

### 3.2 Strict Typing, Compiler & Linter Flags
- **Type Safety Configuration (`project.godot`):** Enable `debug/gdscript/warnings/untyped_declaration`, `unsafe_property_access`, and `unsafe_method_access` as Warn (`1`) or Error (`2`); retain `inference_on_variant` as Error (`2`, default) and use typed maths helpers (`maxi`, `maxf`, `clampf`, `absf`) rather than Variant-returning `max`/`min`/`clamp`/`abs`.
- **Formatter & Linter Standard:** `gdtoolkit` (`gdlint` + `gdformat`) via `gdtoolkit==4.*`, paired with headless project import (`godot --headless --path . --import`), project script compile verification (`check_scripts_compile.gd`), `.tscn`/`.tres` integrity checks (`check_godot_project.py`), and a headless `SceneTree` test runner returning explicit `quit(1 if failed > 0 else 0)`.

### 3.3 Module Layout & Packaging Standards
- **Vertical Slice Alignment:** Organise gameplay domains under `res://features/<slice>/` (e.g., `features/player/`, `features/combat_spells/`, `features/spell_fusion/`, `features/gear_inventory/`, `features/stages/`, `features/bosses/`, `features/touch_hud/`, `features/save_system/`), with `res://shared/` for pure data `Resource` contracts and event buses, and `res://tests/` for headless unit, resource, and layout suites.
- **Manifest Standard:** `project.godot` (`config/features=PackedStringArray("4.7", "Mobile")`), `export_presets.cfg` (non-secret Android export metadata; credentials excluded in `.godot/export_credentials.cfg`), and PEP 621 `pyproject.toml` + `uv.lock` (`uv` package manager) pinning `gdtoolkit==4.5.0`.

### 3.4 Prohibited Legacy Language Habits
- ❌ `export var x` / `onready var n` / `tool` -> ✅ `@export var x` / `@onready var n` / `@tool`
- ❌ `yield(obj, "signal")` -> ✅ `await obj.signal` (with `is_inside_tree()` guard after resumption)
- ❌ `obj.connect("sig", self, "_on_sig")` -> ✅ `obj.sig.connect(_on_sig)`
- ❌ `var x := dict.get("k", 0)` or `:= clamp(...)` (Variant inference error) -> ✅ `var x: int = dict.get("k", 0)` / `clampf(...)`
- ❌ Untyped `5 / 2` expecting float -> ✅ Explicit `5 / 2.0` or `float(a) / b`

---

## 4. Framework & Package Version Matrix (Pillar 3)

| Layer / Role | Recommended Package / Tool | Verified Version | Registry & Health Status | Justification |
| :--- | :--- | :--- | :--- | :--- |
| **Primary Engine** | Godot Engine (2D + GDScript 2.0) | `4.7.2.stable` | Official stable release (2026-08-18); matches local MCP `4.7.2.stable` | Native 2D physics, `TileMapLayer`, `VirtualJoystick`, `Tween`, and Android export pipeline |
| **Lint & Format** | `gdtoolkit` (`gdlint`, `gdformat`) | `4.5.0` (`gdtoolkit==4.*`) | Active on PyPI; compatible with Python 3.10–3.15 & Godot 4 | Enforces consistent GDScript formatting and static style checks in CI |
| **Testing & Quality** | Headless `SceneTree` Runner (+ optional `gdUnit4`) | Built-in `4.7.2` CLI (`gdUnit4` `v6.2.3` optional) | Built-in zero-dependency runner; `gdUnit4` `v6.2.3` active on GitHub | Built-in `SceneTree` runner directly follows `.agents/skills/godot/godot-gdscript-headless-testing/` with reliable exit codes; `gdUnit4` `v6.2.3` available if richer assertions are needed |
| **Local Persistence** | Godot `ResourceSaver` / `JSON` / `ConfigFile` (`user://`) | Built-in `4.7.2` | Core engine API | Zero external dependencies; offline-first local save under `user://` (writable on Android) |
| **Asset & Scene Tooling** | `blender` MCP + `godot` MCP | Configured local MCP servers | Active in workspace environment | Generates 2D sprite sheets via Blender and authors/validates `.tscn` scenes via Godot MCP |
| **CI Godot Setup** | `chickensoft-games/setup-godot` / `firebelley/godot-export` | `v2` (`v2.4.3`) / `v8.0.0` | Active GitHub Actions releases (2026) | Installs exact `4.7.2` headless binary and export templates in GitHub Actions |

---

## 5. Deprecation Traps & Ecosystem Gotchas (Pillar 4)

### 5.1 Forbidden Deprecations & Anti-Patterns

> [!CAUTION]
> LLM training weights frequently recall obsolete Godot 3.x and early 4.x APIs. The following legacy patterns are **strictly prohibited** in this repository:

| ❌ Forbidden / Deprecated Pattern | ✅ Current Modern Standard | Reason / Breaking Change Context |
| :--- | :--- | :--- |
| `KinematicBody2D` / `move_and_slide(vel, Vector2.UP)` | `CharacterBody2D` with `velocity` property + zero-arg `move_and_slide()` | Removed in Godot 4.0; `KinematicBody2D` does not parse. |
| Monolithic `TileMap` multi-layer node | Separate `TileMapLayer` nodes per layer | `TileMap` deprecated in Godot 4.3+; `TileMapLayer` simplifies Z-index, collision, and scripting. |
| `AnimatedSprite` / `Particles2D` / `Tween` node | `AnimatedSprite2D` / `GPUParticles2D` / `create_tween()` | Replaced in Godot 4.x scene tree and animation APIs. |
| Custom touch-joystick math plugin for basic movement | Godot 4.7 built-in `VirtualJoystick` node | Built into Godot 4.7 (`Control` node) with Input Map action emulation and signals (`flicked`, `tapped`, `released`). |
| Relying on `godot --headless` exit code alone | Explicit `quit(1 if failed > 0 else 0)` + `grep` log check | Godot exits `0` even on `SCRIPT ERROR` or failed `assert()`; bare `assert()` halts before `quit()` and hangs CI. |
| Writing saves to `res://` | Save exclusively to `user://` | `res://` is read-only inside exported Android `.apk` / `.pck` bundles. |
| Committing `.godot/export_credentials.cfg` | Keep `.godot/` in `.gitignore`; inject keystore secrets via CI env | Keystore passwords and signing keys are stored in `.godot/export_credentials.cfg`. |

### 5.2 Ecosystem Pitfalls, Build Prerequisites & Security Invariants
- **Platform / OS Gotcha:** Android exports in Godot 4.7 target **API 36 (Android 16)** by default and require **OpenJDK 17** (newer JDK 21/25 releases can break Gradle compatibility) alongside Android SDK Platform-Tools, Build-Tools (`36.x`), and Command-line Tools. Landscape HUDs must use `canvas_items` / `expand` stretch settings and respect device safe areas (`DisplayServer.get_display_safe_area()`).
- **Build / Code-Gen Prerequisite:** On every fresh clone or CI checkout (where `.godot/` is absent), run `godot --headless --path . --import` before compiling scripts or running tests so `class_name` registrations and imported textures resolve. Non-resource files (`.json`, `.csv`, etc.) must be listed in `export_presets.cfg` `include_filter` to survive `.apk` / `.pck` packaging.
- **Security Invariant:** Offline-only single-player architecture—no remote auth tokens, secrets, or Android signing keystores may ever be committed to Git.

---

## 6. GitHub Actions & Toolchain Placeholder Matrix (Pillar 5)

> [!IMPORTANT]
> `sdlc-ci` and `sdlc-cd` workflow templates contain **zero hardcoded versions** and hydrate strictly from the 18 tokens below. Always verify active stack tokens and shared GitHub Actions directly against upstream releases. Mark non-applicable stack-only tokens as `N/A (unused stack)` unless verified for polyglot support.

### 6.1 GitHub Actions Placeholders (11 Tokens)

| Placeholder Token | Upstream Action Repository | Verified Version / Tag | Usage Context |
| :--- | :--- | :--- | :--- |
| `{{ACTIONS_CHECKOUT_VERSION}}` | `actions/checkout` | `v7` | Repository checkout in CI & CD workflows (`v7.0.1` latest) |
| `{{ACTIONS_UPLOAD_ARTIFACT_VERSION}}` | `actions/upload-artifact` | `v7` | Build artefact upload between jobs (`.apk` / `.pck` / test logs; `v7.0.2` latest) |
| `{{ACTIONS_DOWNLOAD_ARTIFACT_VERSION}}` | `actions/download-artifact` | `v8` | Build artefact download for release packaging |
| `{{ACTIONS_SETUP_NODE_VERSION}}` | `actions/setup-node` | `N/A (unused stack)` | Node.js / TypeScript workflow setup |
| `{{ACTIONS_SETUP_PYTHON_VERSION}}` | `actions/setup-python` | `v7` | Python workflow setup for `gdtoolkit` (`gdlint` / `gdformat`; `v7.1.0` latest) |
| `{{ACTIONS_SETUP_GO_VERSION}}` | `actions/setup-go` | `N/A (unused stack)` | Go workflow setup |
| `{{ACTIONS_SETUP_JAVA_VERSION}}` | `actions/setup-java` | `v6` | Java JDK 17 setup for Godot Android `.apk` export/signing (`v6.0.0` latest) |
| `{{FLUTTER_ACTION_VERSION}}` | `subosito/flutter-action` | `N/A (unused stack)` | Flutter SDK workflow setup |
| `{{RUST_TOOLCHAIN_ACTION_VERSION}}` | `dtolnay/rust-toolchain` | `N/A (unused stack)` | Rust toolchain installation |
| `{{RUST_CACHE_ACTION_VERSION}}` | `Swatinem/rust-cache` | `N/A (unused stack)` | Cargo dependency & build cache |
| `{{GH_RELEASE_ACTION_VERSION}}` | `softprops/action-gh-release` | `v3` | Automated GitHub Release creation (`sdlc-cd` if upgraded to Production; `v3.0.3` latest) |

*(Stack-specific Godot CI helpers verified for custom workflow steps: `chickensoft-games/setup-godot@v2` (`v2.4.3`), `firebelley/godot-export@v8.0.0`, and `godot-gdunit-labs/gdUnit4-action@v1`.)*

### 6.2 Language, Runtime & Runner Placeholders (7 Tokens)

| Placeholder Token | Target Runtime / Toolchain | Verified Stable / LTS Version | Channel / Notes |
| :--- | :--- | :--- | :--- |
| `{{UBUNTU_RUNNER}}` | GitHub Actions Ubuntu Runner | `ubuntu-26.04` | Active GA LTS runner image (`actions/runner-images`, GA Sept 2026; `ubuntu-24.04` fallback) |
| `{{NODE_VERSION}}` | Node.js | `N/A (unused stack)` | Not used by Godot GDScript project |
| `{{PYTHON_VERSION}}` | Python | `3.15` | Latest stable CPython (`3.15.2` released 2026-10-25) for `gdtoolkit==4.*` |
| `{{GO_VERSION}}` | Go | `N/A (unused stack)` | Not used by Godot GDScript project |
| `{{JAVA_VERSION}}` | Java (JDK) | `17` | Required Eclipse Temurin LTS baseline for Godot 4.7 Android Gradle export (`25` is latest Java LTS) |
| `{{FLUTTER_VERSION}}` | Flutter SDK | `N/A (unused stack)` | Not used by Godot GDScript project |
| `{{RUST_TOOLCHAIN}}` | Rust Toolchain | `N/A (unused stack)` | Not used by Godot GDScript project |

---

## 7. Handoff & Root `GEMINI.md` Synchronisation
- [x] Updated `> **Last Dependency & Toolchain Audit:** 2026-11-21 (TTL: 14 days)` in `docs/RESEARCH.md`.
- [ ] Root `GEMINI.md` does not yet exist — queued for creation and synchronisation in `sdlc-blueprint`.
- [x] Ready for `sdlc-blueprint` / `sdlc-ci` template hydration.
