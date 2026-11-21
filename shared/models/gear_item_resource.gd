class_name GearItemResource
extends Resource

## Typed RPG gear item resource used to derive mage stats without level scaling.

enum GearSlot {
	WEAPON,
	ROBE,
	HAT,
}

@export var id: StringName = &""
@export var display_name: String = ""
@export var slot: GearSlot = GearSlot.WEAPON
@export var bonus_health: int = 0
@export var bonus_spell_power: float = 0.0
@export var bonus_defence: float = 0.0
@export_range(0.05, 5.0, 0.05, "or_greater") var cast_speed_multiplier: float = 1.0


static func is_valid_slot(slot_value: int) -> bool:
	return slot_value in GearSlot.values()


func clone_deep() -> GearItemResource:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as GearItemResource


func is_valid() -> bool:
	var has_id: bool = not String(id).strip_edges().is_empty()
	var has_name: bool = not display_name.strip_edges().is_empty()
	var valid_slot: bool = is_valid_slot(int(slot))
	var valid_floats: bool = (
		is_finite(bonus_spell_power)
		and is_finite(bonus_defence)
		and is_finite(cast_speed_multiplier)
	)
	return has_id and has_name and valid_slot and valid_floats and cast_speed_multiplier > 0.0
