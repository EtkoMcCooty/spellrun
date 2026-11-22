class_name SpellResource
extends Resource

## Typed spell contract shared across combat casting, fusion, and persistence.

const DELIVERY_PROJECTILE: StringName = &"projectile"
const DELIVERY_AOE: StringName = &"aoe"
const DELIVERY_BEAM: StringName = &"beam"
const VALID_DELIVERY_TYPES: Array[StringName] = [
	DELIVERY_PROJECTILE,
	DELIVERY_AOE,
	DELIVERY_BEAM,
]
const STARTER_SPELL_IDS: Array[String] = ["firebolt", "frost_shard"]
const MAX_ACTIVE_SLOTS: int = 2

@export var id: StringName = &""
@export var display_name: String = ""
@export var element: StringName = &""
@export_range(0.0, 9999.0, 0.5, "or_greater") var base_damage: float = 0.0
@export_range(0.05, 60.0, 0.05, "or_greater") var cooldown_sec: float = 0.5
@export var delivery_type: StringName = DELIVERY_PROJECTILE
@export var is_fused: bool = false


func clone_deep() -> SpellResource:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as SpellResource


func is_valid() -> bool:
	var id_str: String = String(id)
	var el_str: String = String(element)
	var has_id: bool = not id_str.is_empty() and id_str == id_str.strip_edges()
	var has_name: bool = not display_name.strip_edges().is_empty()
	var has_element: bool = not el_str.is_empty() and el_str == el_str.strip_edges()
	var valid_damage: bool = is_finite(base_damage) and base_damage >= 0.0
	var valid_cooldown: bool = is_finite(cooldown_sec) and cooldown_sec > 0.0
	var valid_delivery: bool = delivery_type in VALID_DELIVERY_TYPES
	return (
		has_id and has_name and has_element and valid_damage and valid_cooldown and valid_delivery
	)


func compute_scaled_damage(stats: MageStats) -> float:
	var safe_base: float = maxf(base_damage, 0.0) if is_finite(base_damage) else 0.0
	if stats == null:
		return safe_base
	var safe_power: float = maxf(stats.spell_power, 0.0) if is_finite(stats.spell_power) else 0.0
	return safe_base + safe_power
