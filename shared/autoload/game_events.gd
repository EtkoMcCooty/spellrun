extends Node

## Global decoupled event bus registered as the GameEvents autoload singleton.
## Note: Omit class_name so the autoload singleton name is never shadowed.
## Consumers must treat Dictionary and Resource payloads as read-only (clone via clone_deep()).

@warning_ignore("unused_signal")
signal gear_equipped(slot: int, item: GearItemResource)
@warning_ignore("unused_signal")
signal stats_recalculated(stats: MageStats)
@warning_ignore("unused_signal")
signal spell_cast_requested(slot_index: int)
@warning_ignore("unused_signal")
signal spell_cast(spell: SpellResource)
@warning_ignore("unused_signal")
signal spell_equipped(slot_index: int, spell: SpellResource)
@warning_ignore("unused_signal")
signal spell_fused(result_spell: SpellResource, currency_spent: int)
@warning_ignore("unused_signal")
signal currency_changed(new_balance: int, delta: int)
@warning_ignore("unused_signal")
signal stage_requested(stage_id: int)
@warning_ignore("unused_signal")
signal hub_requested
## rewards keys: {"currency": int, "gear_ids": Array[String], "spell_ids": Array[String]}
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
## profile keys: version, currency, owned_gear_ids, equipped_gear_by_slot,
## unlocked_spell_ids, equipped_spell_ids, highest_unlocked_stage
@warning_ignore("unused_signal")
signal save_loaded(profile: Dictionary)

var latest_currency: int = 0


func _ready() -> void:
	if not save_loaded.is_connected(_on_save_loaded):
		save_loaded.connect(_on_save_loaded)
	if not currency_changed.is_connected(_on_currency_changed):
		currency_changed.connect(_on_currency_changed)


func _on_save_loaded(profile: Dictionary) -> void:
	latest_currency = maxi(int(profile.get("currency", 0)), 0)


func _on_currency_changed(new_balance: int, _delta: int) -> void:
	latest_currency = maxi(new_balance, 0)
