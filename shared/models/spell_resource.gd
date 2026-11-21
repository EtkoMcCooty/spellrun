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

@export var id: StringName = &""
@export var display_name: String = ""
@export var element: StringName = &""
@export var base_damage: float = 0.0
@export var cooldown_sec: float = 0.5
@export var delivery_type: StringName = DELIVERY_PROJECTILE
@export var is_fused: bool = false


func clone_deep() -> SpellResource:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as SpellResource


func is_valid() -> bool:
	var has_id: bool = id != &""
	var has_name: bool = not display_name.strip_edges().is_empty()
	var has_element: bool = element != &""
	var valid_delivery: bool = delivery_type in VALID_DELIVERY_TYPES
	return (
		has_id
		and has_name
		and has_element
		and base_damage >= 0.0
		and cooldown_sec > 0.0
		and valid_delivery
	)


func compute_scaled_damage(stats: MageStats) -> float:
	if stats == null:
		return maxf(base_damage, 0.0)
	return maxf(base_damage + stats.spell_power, 0.0)
