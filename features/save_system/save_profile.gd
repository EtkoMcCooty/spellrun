class_name SaveProfile
extends Resource

## Versioned offline save profile matching docs/ARCHITECTURE.md Section 3.3.

const MIN_SUPPORTED_SCHEMA_VERSION: int = 1
const SCHEMA_VERSION: int = 2
const STARTER_GEAR_IDS: Array[String] = GearItemResource.STARTER_GEAR_IDS
const STARTER_SPELL_IDS: Array[String] = SpellResource.STARTER_SPELL_IDS
const STARTER_STAGE: int = 1
const MAX_SAFE_JSON_INT: int = 9007199254740991

@export var version: int = SCHEMA_VERSION
@export var saved_at_unix: int = 0
@export var currency: int = 0
@export var owned_gear_ids: Array[String] = []
@export var equipped_gear_by_slot: Dictionary[int, String] = {}
@export var unlocked_spell_ids: Array[String] = []
@export var equipped_spell_ids: Array[String] = []
@export var highest_unlocked_stage: int = STARTER_STAGE


static func create_starter() -> SaveProfile:
	var profile := SaveProfile.new()
	profile.version = SCHEMA_VERSION
	profile.saved_at_unix = 0
	profile.currency = 0
	profile.owned_gear_ids.assign(STARTER_GEAR_IDS)
	profile.equipped_gear_by_slot = {
		int(GearItemResource.GearSlot.WEAPON): "wand_apprentice",
		int(GearItemResource.GearSlot.ROBE): "robe_initiate",
		int(GearItemResource.GearSlot.HAT): "hat_novice",
	}
	profile.unlocked_spell_ids.assign(STARTER_SPELL_IDS)
	profile.equipped_spell_ids.assign(STARTER_SPELL_IDS.slice(0, SpellResource.MAX_ACTIVE_SLOTS))
	profile.highest_unlocked_stage = STARTER_STAGE
	return profile


static func parse_schema_version(raw_version: Variant) -> int:
	if raw_version is int:
		return raw_version as int
	if raw_version is float:
		var ver_float: float = raw_version
		if (
			is_finite(ver_float)
			and ver_float >= -2147483648.0
			and ver_float <= 2147483647.0
			and ver_float == floor(ver_float)
		):
			return int(ver_float)
		return -1
	return -1


static func is_supported_version(raw_version: Variant) -> bool:
	var ver: int = parse_schema_version(raw_version)
	return ver >= MIN_SUPPORTED_SCHEMA_VERSION and ver <= SCHEMA_VERSION


static func migrate_dictionary(data: Dictionary) -> Dictionary:
	var migrated: Dictionary = data.duplicate(true)
	var ver: int = parse_schema_version(data.get("version", -1))
	if ver == 1:
		migrated["version"] = SCHEMA_VERSION
		migrated["saved_at_unix"] = data.get("saved_at_unix", 0)
	return migrated


static func from_dictionary(raw: Variant) -> SaveProfile:
	if not (raw is Dictionary):
		push_warning("SaveProfile expected Dictionary root; falling back to starter profile.")
		return create_starter()

	var data: Dictionary = raw
	if not is_supported_version(data.get("version", -1)):
		push_warning("SaveProfile schema version mismatch; falling back to starter profile.")
		return create_starter()

	var migrated: Dictionary = migrate_dictionary(data)
	var profile := SaveProfile.new()
	profile.version = SCHEMA_VERSION
	profile.saved_at_unix = _sanitise_int(migrated.get("saved_at_unix", 0), 0, 0)
	profile.currency = _sanitise_int(migrated.get("currency", 0), 0, 0)
	profile.highest_unlocked_stage = _sanitise_int(
		migrated.get("highest_unlocked_stage", STARTER_STAGE),
		STARTER_STAGE,
		STARTER_STAGE,
	)

	profile.owned_gear_ids = _sanitise_string_list(migrated.get("owned_gear_ids", []))
	if profile.owned_gear_ids.is_empty():
		profile.owned_gear_ids.assign(STARTER_GEAR_IDS)

	profile.equipped_gear_by_slot = _sanitise_equipped_gear(
		migrated.get("equipped_gear_by_slot", {}),
		profile.owned_gear_ids,
	)

	profile.unlocked_spell_ids = _sanitise_string_list(migrated.get("unlocked_spell_ids", []))
	if profile.unlocked_spell_ids.is_empty():
		profile.unlocked_spell_ids.assign(STARTER_SPELL_IDS)

	var unlocked_set: Dictionary[String, bool] = {}
	for unlocked_id: String in profile.unlocked_spell_ids:
		unlocked_set[unlocked_id] = true

	var candidate_spells: Array[String] = _sanitise_string_list(
		migrated.get("equipped_spell_ids", [])
	)
	var valid_equipped: Array[String] = []
	for spell_id: String in candidate_spells:
		if valid_equipped.size() >= SpellResource.MAX_ACTIVE_SLOTS:
			break
		if unlocked_set.has(spell_id):
			valid_equipped.append(spell_id)
	if valid_equipped.is_empty():
		valid_equipped.append(profile.unlocked_spell_ids[0])
	profile.equipped_spell_ids = valid_equipped
	return profile


static func _sanitise_int(raw_value: Variant, min_value: int, fallback: int) -> int:
	if raw_value is int:
		return clampi(raw_value as int, min_value, MAX_SAFE_JSON_INT)
	if raw_value is float:
		var num: float = raw_value
		if not is_finite(num):
			return fallback
		if num <= float(min_value):
			return min_value
		if num >= float(MAX_SAFE_JSON_INT):
			return MAX_SAFE_JSON_INT
		return maxi(int(num), min_value)
	return fallback


static func _sanitise_string_list(raw_list: Variant) -> Array[String]:
	var cleaned: Array[String] = []
	if not (raw_list is Array):
		return cleaned
	var seen: Dictionary[String, bool] = {}
	var items: Array = raw_list
	for entry: Variant in items:
		if not (entry is String or entry is StringName):
			continue
		var text: String = String(entry).strip_edges()
		if not text.is_empty() and not seen.has(text):
			seen[text] = true
			cleaned.append(text)
	return cleaned


static func _sanitise_equipped_gear(
	raw_slots: Variant, owned_gear: Array[String]
) -> Dictionary[int, String]:
	var sanitised: Dictionary[int, String] = {}
	if not (raw_slots is Dictionary):
		return sanitised
	var owned_set: Dictionary[String, bool] = {}
	for owned_id: String in owned_gear:
		owned_set[owned_id] = true
	var slots_dict: Dictionary = raw_slots
	for raw_key: Variant in slots_dict:
		var slot_id: int = GearItemResource.parse_slot_key(raw_key)
		if not GearItemResource.is_valid_slot(slot_id):
			continue
		var raw_gear: Variant = slots_dict[raw_key]
		if not (raw_gear is String or raw_gear is StringName):
			continue
		var gear_id: String = String(raw_gear).strip_edges()
		if gear_id.is_empty() or not owned_set.has(gear_id) or sanitised.has(slot_id):
			continue
		sanitised[slot_id] = gear_id
	return sanitised


func to_dictionary() -> Dictionary:
	var gear_copy: Array[String] = []
	gear_copy.assign(owned_gear_ids)
	var unlocked_copy: Array[String] = []
	unlocked_copy.assign(unlocked_spell_ids)
	var equipped_spells_copy: Array[String] = []
	equipped_spells_copy.assign(equipped_spell_ids)
	return {
		"version": version,
		"saved_at_unix": saved_at_unix,
		"currency": currency,
		"owned_gear_ids": gear_copy,
		"equipped_gear_by_slot": equipped_gear_by_slot.duplicate(),
		"unlocked_spell_ids": unlocked_copy,
		"equipped_spell_ids": equipped_spells_copy,
		"highest_unlocked_stage": highest_unlocked_stage,
	}


func sanitised() -> SaveProfile:
	return SaveProfile.from_dictionary(to_dictionary())


func clone_deep() -> SaveProfile:
	var cloned: SaveProfile = duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as SaveProfile
	if cloned != null:
		return cloned
	var copy := SaveProfile.new()
	copy.version = version
	copy.saved_at_unix = saved_at_unix
	copy.currency = currency
	copy.owned_gear_ids.assign(owned_gear_ids)
	copy.equipped_gear_by_slot = equipped_gear_by_slot.duplicate()
	copy.unlocked_spell_ids.assign(unlocked_spell_ids)
	copy.equipped_spell_ids.assign(equipped_spell_ids)
	copy.highest_unlocked_stage = highest_unlocked_stage
	return copy
