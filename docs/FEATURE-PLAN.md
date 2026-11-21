# Temporary Feature Plan: `[spell-casting-slice]`

> **Branch:** `feat/spell-casting-slice`  
> **Task:** Milestone 2, Task 2 — Active Spell Casting & Combat Projectiles  
> **Status:** In-flight (delete from `main` immediately after PR merge)

## 1. Vertical Slice Scope
- **Shared Contract Alignment (`shared/models/spell_resource.gd`):**
  - Promote `STARTER_SPELL_IDS` (`["firebolt", "frost_shard"]`) onto `SpellResource` and enforce trimmed non-whitespace `id` / `element` invariants.
  - Alias `SaveProfile.STARTER_SPELL_IDS` cleanly so `features/combat_spells/` has zero cross-slice dependency on `features/save_system/`.
- **Data Layer (`assets/vfx/` & `features/combat_spells/data/`):**
  - Blender-rendered `256x64` transparent RGBA 4-frame elemental VFX sprite sheet (`assets/vfx/spell_vfx_sheet.png`).
  - Four `SpellResource` `.tres` definitions (`firebolt.tres`, `frost_shard.tres`, `arcane_nova.tres`, `storm_lance.tres`).
- **Domain & Delivery Layer (`features/combat_spells/`):**
  - Pure `SpellBook` (`RefCounted`) catalogue, unlock tracker, 2-slot active spell bar, `MageStats.compute_effective_cooldown()` scaling, `SpellResource.compute_scaled_damage()` maths, delta cooldown stepping, and `SaveProfile` dictionary hydration.
  - `SpellProjectile` (`Area2D` + `.tscn`) for `projectile` and multi-target piercing `beam` deliveries with deduped hits, knockback, hit-stop, and tiered `GameEvents.feedback_requested` cues.
  - `SpellAoeBurst` (`Area2D` + `.tscn`) for `aoe` radial bursts with expanding `VisualPivot` scale tween, deduped damage/knockback, and symmetric tween/signal cleanup.
  - `SpellCaster` (`Node2D`) listening symmetrically (`_enter_tree()`/`_exit_tree()`) to `GameEvents` (`spell_cast_requested`, `stats_recalculated`, `save_loaded`, `spell_fused`) and input actions (`cast_spell_1`, `cast_spell_2`), duck-typing parent facing direction.
- **Verification (`tests/unit/test_spell_casting_slice.gd`):**
  - Red-Green-Refactor `TestSuite` covering VFX asset, `.tres` loading/cloning, `SpellBook` cooldowns/hydration, projectile/beam/AoE hit physics + knockback + `JuiceHelpers.reset_time_scale()`, and `SpellCaster` event lifecycle.
