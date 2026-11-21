extends Node

## Global decoupled event bus registered as the GameEvents autoload singleton.
## Note: Omit class_name so the autoload singleton name is never shadowed.

@warning_ignore("unused_signal")
signal gear_equipped(slot: int, item: GearItemResource)
@warning_ignore("unused_signal")
signal stats_recalculated(stats: MageStats)
@warning_ignore("unused_signal")
signal spell_cast_requested(slot_index: int)
@warning_ignore("unused_signal")
signal spell_cast(spell: SpellResource)
@warning_ignore("unused_signal")
signal spell_fused(result_spell: SpellResource, currency_spent: int)
@warning_ignore("unused_signal")
signal currency_changed(new_balance: int, delta: int)
@warning_ignore("unused_signal")
signal stage_requested(stage_id: int)
@warning_ignore("unused_signal")
signal hub_requested
@warning_ignore("unused_signal")
signal stage_completed(stage_id: int, rewards: Dictionary)
@warning_ignore("unused_signal")
signal boss_defeated(boss_id: StringName, stage_id: int)
@warning_ignore("unused_signal")
signal player_defeated(stage_id: int)
@warning_ignore("unused_signal")
signal feedback_requested(tier: StringName, world_position: Vector2)
@warning_ignore("unused_signal")
signal save_requested
@warning_ignore("unused_signal")
signal save_loaded(profile: Dictionary)
