class_name GearInventory
extends RefCounted

## Pure headless-safe gear catalogue, ownership tracker, and live MageStats calculator.

const ICON_SIZE_PX: int = 64
const INVALID_ICON_FRAME: int = -1
const MIN_SAVE_SCHEMA_VERSION: int = 1
const MAX_SAVE_SCHEMA_VERSION: int = 2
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
	if gear_id == &"":
		return INVALID_ICON_FRAME
	return int(ICON_FRAME_BY_ID.get(gear_id, INVALID_ICON_FRAME))


static func create_with_defaults(load_starter_loadout: bool = true) -> GearInventory:
	var inv := GearInventory.new()
	for path: String in DEFAULT_RESOURCE_PATHS:
		if not ResourceLoader.exists(path):
			push_warning("GearInventory missing default gear resource: %s" % path)
			continue
		var res: Resource = load(path)
		if not (res is GearItemResource) or not inv.register_item(res as GearItemResource):
			push_warning("GearInventory failed to register default gear resource: %s" % path)
	if load_starter_loadout:
		inv._apply_starter_loadout()
	return inv


func register_item(item: GearItemResource) -> bool:
	if item == null or not item.is_valid():
		return false
	var clone: GearItemResource = item.clone_deep()
	if clone == null:
		return false
	for equipped_slot: int in _equipped_by_slot.keys():
		if _equipped_by_slot[equipped_slot] == clone.id and equipped_slot != int(clone.slot):
			_equipped_by_slot.erase(equipped_slot)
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
		if item == null:
			continue
		var cloned: GearItemResource = item.clone_deep()
		if cloned != null:
			items.append(cloned)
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
			var cloned: GearItemResource = item.clone_deep()
			if cloned != null:
				items.append(cloned)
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

	if profile_dict.has("version") and not _is_supported_save_version(profile_dict["version"]):
		push_warning("GearInventory rejected unsupported save version; restoring starter gear.")
		_apply_starter_loadout()
		return

	var raw_owned: Variant = profile_dict.get("owned_gear_ids", [])
	if raw_owned is Array:
		for entry: Variant in raw_owned as Array:
			if entry is String or entry is StringName:
				var gear_id := StringName(String(entry).strip_edges())
				if _catalogue.has(gear_id):
					_owned[gear_id] = true

	if _owned.is_empty():
		push_warning("GearInventory save contained no valid owned gear; restoring starter items.")
		_apply_starter_ownership()

	var raw_equipped: Variant = profile_dict.get("equipped_gear_by_slot", {})
	if raw_equipped is Dictionary:
		_apply_equipped_entries(raw_equipped as Dictionary)


func _apply_starter_ownership() -> void:
	for raw_id: String in GearItemResource.STARTER_GEAR_IDS:
		unlock_item(StringName(raw_id))


func _apply_starter_loadout() -> void:
	_owned.clear()
	_equipped_by_slot.clear()
	for raw_id: String in GearItemResource.STARTER_GEAR_IDS:
		var gear_id := StringName(raw_id)
		if unlock_item(gear_id):
			equip_item(gear_id)


func _is_supported_save_version(raw_version: Variant) -> bool:
	if raw_version is int:
		var ver_int: int = raw_version
		return ver_int >= MIN_SAVE_SCHEMA_VERSION and ver_int <= MAX_SAVE_SCHEMA_VERSION
	if raw_version is float:
		var ver_float: float = raw_version
		return (
			is_finite(ver_float)
			and ver_float >= float(MIN_SAVE_SCHEMA_VERSION)
			and ver_float <= float(MAX_SAVE_SCHEMA_VERSION)
			and ver_float == floor(ver_float)
		)
	return false


func _apply_equipped_entries(raw_equipped: Dictionary) -> void:
	for raw_slot: Variant in raw_equipped:
		var slot_int: int = GearItemResource.parse_slot_key(raw_slot)
		if not GearItemResource.is_valid_slot(slot_int):
			continue
		if _equipped_by_slot.has(slot_int):
			continue
		var raw_id: Variant = raw_equipped[raw_slot]
		if not (raw_id is String or raw_id is StringName):
			continue
		var gear_id := StringName(String(raw_id).strip_edges())
		var item: GearItemResource = _catalogue.get(gear_id, null)
		if item != null and is_owned(gear_id) and int(item.slot) == slot_int:
			_equipped_by_slot[slot_int] = gear_id
