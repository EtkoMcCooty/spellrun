class_name GearInventory
extends RefCounted

## Pure headless-safe gear catalogue, ownership tracker, and live MageStats calculator.

const ICON_SIZE_PX: int = 64
const DEFAULT_RESOURCE_PATHS: Array[String] = [
	"res://features/gear_inventory/data/wand_apprentice.tres",
	"res://features/gear_inventory/data/wand_storm.tres",
	"res://features/gear_inventory/data/robe_initiate.tres",
	"res://features/gear_inventory/data/robe_astral.tres",
	"res://features/gear_inventory/data/hat_novice.tres",
	"res://features/gear_inventory/data/hat_archmage.tres",
]
const ICON_FRAME_BY_ID: Dictionary[StringName, int] = {
	&"wand_apprentice": 0,
	&"wand_storm": 1,
	&"robe_initiate": 2,
	&"robe_astral": 3,
	&"hat_novice": 4,
	&"hat_archmage": 5,
}

var _catalogue: Dictionary[StringName, GearItemResource] = {}
var _catalogue_order: Array[StringName] = []
var _owned: Dictionary[StringName, bool] = {}
var _equipped_by_slot: Dictionary[int, StringName] = {}


static func get_icon_frame(gear_id: StringName) -> int:
	return int(ICON_FRAME_BY_ID.get(gear_id, 0))


static func create_with_defaults(load_starter_loadout: bool = true) -> GearInventory:
	var inv := GearInventory.new()
	for path: String in DEFAULT_RESOURCE_PATHS:
		var res: Resource = load(path)
		if res is GearItemResource:
			inv.register_item(res as GearItemResource)
	if load_starter_loadout:
		for raw_id: String in SaveProfile.STARTER_GEAR_IDS:
			var gear_id := StringName(raw_id)
			if inv.unlock_item(gear_id):
				inv.equip_item(gear_id)
	return inv


func register_item(item: GearItemResource) -> bool:
	if item == null or not item.is_valid():
		return false
	var clone: GearItemResource = item.clone_deep()
	if clone == null:
		return false
	if not _catalogue.has(clone.id):
		_catalogue_order.append(clone.id)
	_catalogue[clone.id] = clone
	return true


func has_item(gear_id: StringName) -> bool:
	return _catalogue.has(gear_id)


func get_item(gear_id: StringName) -> GearItemResource:
	var found: GearItemResource = _catalogue.get(gear_id, null)
	return found.clone_deep() if found != null else null


func get_all_catalogue_items() -> Array[GearItemResource]:
	var items: Array[GearItemResource] = []
	for gear_id: StringName in _catalogue_order:
		var item: GearItemResource = _catalogue.get(gear_id, null)
		if item != null:
			items.append(item.clone_deep())
	return items


func unlock_item(gear_id: StringName) -> bool:
	if not _catalogue.has(gear_id):
		return false
	_owned[gear_id] = true
	return true


func is_owned(gear_id: StringName) -> bool:
	return _owned.get(gear_id, false)


func get_owned_ids() -> Array[StringName]:
	var owned_list: Array[StringName] = []
	for gear_id: StringName in _catalogue_order:
		if _owned.get(gear_id, false):
			owned_list.append(gear_id)
	return owned_list


func get_owned_items_for_slot(slot: int) -> Array[GearItemResource]:
	var items: Array[GearItemResource] = []
	if not GearItemResource.is_valid_slot(slot):
		return items
	for gear_id: StringName in _catalogue_order:
		if not _owned.get(gear_id, false):
			continue
		var item: GearItemResource = _catalogue.get(gear_id, null)
		if item != null and int(item.slot) == slot:
			items.append(item.clone_deep())
	return items


func equip_item(gear_id: StringName) -> bool:
	if not _catalogue.has(gear_id) or not is_owned(gear_id):
		return false
	var item: GearItemResource = _catalogue[gear_id]
	if item == null or not item.is_valid():
		return false
	_equipped_by_slot[int(item.slot)] = gear_id
	return true


func unequip_slot(slot: int) -> bool:
	if not GearItemResource.is_valid_slot(slot) or not _equipped_by_slot.has(slot):
		return false
	_equipped_by_slot.erase(slot)
	return true


func get_equipped_item(slot: int) -> GearItemResource:
	if not _equipped_by_slot.has(slot):
		return null
	return get_item(_equipped_by_slot[slot])


func get_equipped_map() -> Dictionary[int, GearItemResource]:
	var equipped_map: Dictionary[int, GearItemResource] = {}
	for slot_key: int in _equipped_by_slot:
		var item: GearItemResource = get_item(_equipped_by_slot[slot_key])
		if item != null:
			equipped_map[slot_key] = item
	return equipped_map


func get_current_stats() -> MageStats:
	return MageStats.compute_from_gear(get_equipped_map())


func preview_stats_with_item(candidate_id: StringName) -> MageStats:
	var preview_map: Dictionary[int, GearItemResource] = get_equipped_map()
	var candidate: GearItemResource = get_item(candidate_id)
	if candidate != null and candidate.is_valid():
		preview_map[int(candidate.slot)] = candidate
	return MageStats.compute_from_gear(preview_map)


func preview_stats_with_unequip(slot: int) -> MageStats:
	var preview_map: Dictionary[int, GearItemResource] = get_equipped_map()
	preview_map.erase(slot)
	return MageStats.compute_from_gear(preview_map)


func compute_stat_deltas_for_item(candidate_id: StringName) -> Dictionary[StringName, float]:
	var current_stats: MageStats = get_current_stats()
	var next_stats: MageStats = preview_stats_with_item(candidate_id)
	return next_stats.delta_against(current_stats)


func compute_stat_deltas_for_unequip(slot: int) -> Dictionary[StringName, float]:
	var current_stats: MageStats = get_current_stats()
	var next_stats: MageStats = preview_stats_with_unequip(slot)
	return next_stats.delta_against(current_stats)


func apply_save_dictionary(profile_dict: Dictionary) -> void:
	_owned.clear()
	_equipped_by_slot.clear()

	var raw_owned: Variant = profile_dict.get("owned_gear_ids", [])
	if raw_owned is Array:
		for entry: Variant in raw_owned as Array:
			if entry is String or entry is StringName:
				var gear_id := StringName(String(entry).strip_edges())
				if _catalogue.has(gear_id):
					_owned[gear_id] = true

	if _owned.is_empty():
		for starter_id: String in SaveProfile.STARTER_GEAR_IDS:
			unlock_item(StringName(starter_id))

	var raw_equipped: Variant = profile_dict.get("equipped_gear_by_slot", {})
	if raw_equipped is Dictionary:
		_apply_equipped_entries(raw_equipped as Dictionary)


func _apply_equipped_entries(raw_equipped: Dictionary) -> void:
	for raw_slot: Variant in raw_equipped:
		var slot_int: int = _parse_slot_key(raw_slot)
		if not GearItemResource.is_valid_slot(slot_int):
			continue
		var raw_id: Variant = raw_equipped[raw_slot]
		if not (raw_id is String or raw_id is StringName):
			continue
		var gear_id := StringName(String(raw_id).strip_edges())
		var item: GearItemResource = _catalogue.get(gear_id, null)
		if item != null and is_owned(gear_id) and int(item.slot) == slot_int:
			_equipped_by_slot[slot_int] = gear_id


func _parse_slot_key(raw_slot: Variant) -> int:
	if raw_slot is int:
		return raw_slot as int
	if raw_slot is String or raw_slot is StringName:
		var text: String = String(raw_slot).strip_edges()
		if text.is_valid_int():
			return text.to_int()
	return -1
