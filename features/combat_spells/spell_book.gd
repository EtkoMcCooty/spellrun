class_name SpellBook
extends RefCounted

## Pure headless-safe spell catalogue, 2-slot active spell bar, and cooldown tracker.

const MAX_ACTIVE_SLOTS: int = 2
const SAVE_SCHEMA_VERSION: int = 1
const INVALID_VFX_FRAME: int = -1
const DEFAULT_RESOURCE_PATHS: Array[String] = [
	"res://features/combat_spells/data/firebolt.tres",
	"res://features/combat_spells/data/frost_shard.tres",
	"res://features/combat_spells/data/arcane_nova.tres",
	"res://features/combat_spells/data/storm_lance.tres",
]
const VFX_FRAME_BY_ELEMENT: Dictionary[StringName, int] = {
	&"fire": 0,
	&"frost": 1,
	&"arcane": 2,
	&"storm": 3,
}

var _catalogue: Dictionary[StringName, SpellResource] = {}
var _catalogue_order: Array[StringName] = []
var _unlocked: Dictionary[StringName, bool] = {}
var _equipped_by_slot: Dictionary[int, StringName] = {}
var _cooldowns_by_slot: Dictionary[int, float] = {}


static func get_vfx_frame(element: StringName) -> int:
	if element == &"":
		return INVALID_VFX_FRAME
	return int(VFX_FRAME_BY_ELEMENT.get(element, INVALID_VFX_FRAME))


static func create_with_defaults(load_starter_spells: bool = true) -> SpellBook:
	var book := SpellBook.new()
	for path: String in DEFAULT_RESOURCE_PATHS:
		if not ResourceLoader.exists(path):
			push_warning("SpellBook missing default spell resource: %s" % path)
			continue
		var res: Resource = load(path)
		if not (res is SpellResource) or not book.register_spell(res as SpellResource):
			push_warning("SpellBook failed to register default spell resource: %s" % path)
	if load_starter_spells:
		book._apply_starter_loadout()
	return book


func register_spell(spell: SpellResource) -> bool:
	if spell == null or not spell.is_valid():
		return false
	var clone: SpellResource = spell.clone_deep()
	if clone == null:
		return false
	if not _catalogue.has(clone.id):
		_catalogue_order.append(clone.id)
	_catalogue[clone.id] = clone
	return true


func has_spell(spell_id: StringName) -> bool:
	return _catalogue.has(spell_id)


func get_spell(spell_id: StringName) -> SpellResource:
	var found: SpellResource = _catalogue.get(spell_id, null)
	return found.clone_deep() if found != null else null


func get_all_catalogue_spells() -> Array[SpellResource]:
	var items: Array[SpellResource] = []
	for spell_id: StringName in _catalogue_order:
		var spell: SpellResource = _catalogue.get(spell_id, null)
		if spell == null:
			continue
		var cloned: SpellResource = spell.clone_deep()
		if cloned != null:
			items.append(cloned)
	return items


func unlock_spell(spell_id: StringName) -> bool:
	if not _catalogue.has(spell_id):
		return false
	_unlocked[spell_id] = true
	return true


func is_unlocked(spell_id: StringName) -> bool:
	return _unlocked.get(spell_id, false)


func get_unlocked_ids() -> Array[StringName]:
	var unlocked_list: Array[StringName] = []
	for spell_id: StringName in _catalogue_order:
		if _unlocked.get(spell_id, false):
			unlocked_list.append(spell_id)
	return unlocked_list


func equip_spell_to_slot(slot_index: int, spell_id: StringName) -> bool:
	if slot_index < 0 or slot_index >= MAX_ACTIVE_SLOTS:
		return false
	if not _catalogue.has(spell_id) or not is_unlocked(spell_id):
		return false
	var spell: SpellResource = _catalogue.get(spell_id, null)
	if spell == null or not spell.is_valid():
		return false
	_equipped_by_slot[slot_index] = spell_id
	return true


func get_equipped_spell(slot_index: int) -> SpellResource:
	if not _equipped_by_slot.has(slot_index):
		return null
	return get_spell(_equipped_by_slot[slot_index])


func get_remaining_cooldown(slot_index: int) -> float:
	if slot_index < 0 or slot_index >= MAX_ACTIVE_SLOTS:
		return 0.0
	return maxf(_cooldowns_by_slot.get(slot_index, 0.0), 0.0)


func can_cast_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= MAX_ACTIVE_SLOTS:
		return false
	if not _equipped_by_slot.has(slot_index):
		return false
	var spell: SpellResource = _catalogue.get(_equipped_by_slot[slot_index], null)
	if spell == null or not spell.is_valid():
		return false
	return get_remaining_cooldown(slot_index) <= 0.0


func try_start_cast(slot_index: int, stats: MageStats = null) -> Dictionary:
	if not can_cast_slot(slot_index):
		return {"ok": false}
	var spell: SpellResource = get_equipped_spell(slot_index)
	if spell == null or not spell.is_valid():
		return {"ok": false}
	var safe_stats: MageStats = stats if stats != null else MageStats.new()
	var scaled_damage: float = spell.compute_scaled_damage(safe_stats)
	var effective_cooldown: float = safe_stats.compute_effective_cooldown(spell.cooldown_sec)
	_cooldowns_by_slot[slot_index] = effective_cooldown
	return {
		"ok": true,
		"spell": spell,
		"damage": scaled_damage,
		"cooldown_sec": effective_cooldown,
	}


func step_cooldowns(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	for slot_index: int in _cooldowns_by_slot.keys():
		var remaining: float = _cooldowns_by_slot[slot_index] - delta
		if remaining <= 0.0:
			_cooldowns_by_slot.erase(slot_index)
		else:
			_cooldowns_by_slot[slot_index] = remaining


func apply_save_dictionary(profile_dict: Dictionary) -> void:
	_unlocked.clear()
	_equipped_by_slot.clear()
	_cooldowns_by_slot.clear()

	if profile_dict.has("version") and not _is_supported_save_version(profile_dict["version"]):
		push_warning("SpellBook rejected unsupported save version; restoring starter spells.")
		_apply_starter_loadout()
		return

	var raw_unlocked: Variant = profile_dict.get("unlocked_spell_ids", [])
	if raw_unlocked is Array:
		for entry: Variant in raw_unlocked as Array:
			if entry is String or entry is StringName:
				var spell_id := StringName(String(entry).strip_edges())
				if _catalogue.has(spell_id):
					_unlocked[spell_id] = true

	if _unlocked.is_empty():
		push_warning("SpellBook save contained no valid unlocked spells; restoring starters.")
		_apply_starter_unlocks()

	_apply_equipped_entries(profile_dict.get("equipped_spell_ids", []))


func _apply_starter_unlocks() -> void:
	for raw_id: String in SpellResource.STARTER_SPELL_IDS:
		unlock_spell(StringName(raw_id))


func _apply_starter_loadout() -> void:
	_unlocked.clear()
	_equipped_by_slot.clear()
	_cooldowns_by_slot.clear()
	_apply_starter_unlocks()
	var slot: int = 0
	for raw_id: String in SpellResource.STARTER_SPELL_IDS:
		if slot >= MAX_ACTIVE_SLOTS:
			break
		if equip_spell_to_slot(slot, StringName(raw_id)):
			slot += 1


func _apply_equipped_entries(raw_equipped: Variant) -> void:
	var equipped_slot: int = 0
	if raw_equipped is Array:
		for entry: Variant in raw_equipped as Array:
			if equipped_slot >= MAX_ACTIVE_SLOTS:
				break
			if not (entry is String or entry is StringName):
				continue
			var spell_id := StringName(String(entry).strip_edges())
			if is_unlocked(spell_id) and equip_spell_to_slot(equipped_slot, spell_id):
				equipped_slot += 1
	if _equipped_by_slot.is_empty():
		var unlocked_list: Array[StringName] = get_unlocked_ids()
		if not unlocked_list.is_empty():
			equip_spell_to_slot(0, unlocked_list[0])


func _is_supported_save_version(raw_version: Variant) -> bool:
	if raw_version is int:
		return (raw_version as int) == SAVE_SCHEMA_VERSION
	if raw_version is float:
		var ver_float: float = raw_version
		return is_finite(ver_float) and ver_float == float(SAVE_SCHEMA_VERSION)
	return false
