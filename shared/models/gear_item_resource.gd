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
@export var cast_speed_multiplier: float = 1.0


func clone_deep() -> GearItemResource:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as GearItemResource


func is_valid() -> bool:
	var has_id: bool = id != &""
	var has_name: bool = not display_name.strip_edges().is_empty()
	var valid_slot: bool = slot in [GearSlot.WEAPON, GearSlot.ROBE, GearSlot.HAT]
	return has_id and has_name and valid_slot and cast_speed_multiplier > 0.0
