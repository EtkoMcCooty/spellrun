class_name GearItemResource
extends Resource

## Typed RPG gear item resource used to derive mage stats without level scaling.

enum GearSlot {
	WEAPON,
	ROBE,
	HAT,
}

const STARTER_GEAR_IDS: Array[String] = ["wand_apprentice", "robe_initiate", "hat_novice"]

@export var id: StringName = &""
@export var display_name: String = ""
@export var slot: GearSlot = GearSlot.WEAPON
@export var bonus_health: int = 0
@export var bonus_spell_power: float = 0.0
@export var bonus_defence: float = 0.0
@export_range(0.05, 5.0, 0.05, "or_greater") var cast_speed_multiplier: float = 1.0


static func is_valid_slot(slot_value: int) -> bool:
	return slot_value in GearSlot.values()


static func parse_slot_key(raw_key: Variant) -> int:
	if raw_key is int:
		return raw_key as int
	if raw_key is float:
		var num: float = raw_key
		if is_finite(num) and floorf(num) == num and num >= 0.0 and num <= 2147483647.0:
			return int(num)
		return -1
	if raw_key is String or raw_key is StringName:
		var raw_str: String = String(raw_key)
		var key_str: String = raw_str.strip_edges()
		if key_str == raw_str and key_str.length() <= 10 and key_str.is_valid_int():
			var parsed: int = int(key_str)
			if parsed >= 0 and str(parsed) == key_str:
				return parsed
	return -1


func clone_deep() -> GearItemResource:
	return duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as GearItemResource


func is_valid() -> bool:
	var id_str: String = String(id)
	var has_id: bool = not id_str.is_empty() and id_str == id_str.strip_edges()
	var has_name: bool = not display_name.strip_edges().is_empty()
	var valid_slot: bool = is_valid_slot(int(slot))
	var valid_floats: bool = (
		is_finite(bonus_spell_power)
		and is_finite(bonus_defence)
		and is_finite(cast_speed_multiplier)
	)
	return has_id and has_name and valid_slot and valid_floats and cast_speed_multiplier > 0.0
