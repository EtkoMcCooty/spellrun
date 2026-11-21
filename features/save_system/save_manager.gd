class_name SaveManager
extends Node

## Offline local JSON save manager persisting player progression strictly under user://.

const DEFAULT_SAVE_PATH: String = "user://save_data.json"

var save_path: String = DEFAULT_SAVE_PATH
var current_profile: SaveProfile = SaveProfile.create_starter()


func _init(custom_save_path: String = DEFAULT_SAVE_PATH) -> void:
	save_path = custom_save_path


func _ready() -> void:
	_connect_events()


func _exit_tree() -> void:
	_disconnect_events()


static func is_valid_user_path(path: String) -> bool:
	var trimmed: String = path.strip_edges()
	if path.is_empty() or path != trimmed or not path.begins_with("user://"):
		return false
	var relative: String = path.substr("user://".length())
	if relative.is_empty() or not relative.ends_with(".json"):
		return false
	if relative.contains("\\") or relative.contains(":"):
		return false
	var segments: PackedStringArray = relative.split("/")
	for segment: String in segments:
		if segment.is_empty() or segment == "." or segment == "..":
			return false
	return true


func save_profile(profile: SaveProfile = null, target_path: String = "") -> Error:
	var effective_path: String = save_path if target_path.is_empty() else target_path
	if not is_valid_user_path(effective_path):
		push_warning("SaveManager rejected invalid save path: %s" % effective_path)
		return ERR_INVALID_PARAMETER

	var active_profile: SaveProfile = profile if profile != null else current_profile
	if active_profile == null:
		active_profile = SaveProfile.create_starter()

	var parent_dir: String = effective_path.get_base_dir()
	if not parent_dir.is_empty() and parent_dir != "user://" and parent_dir != "user:/":
		var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
		if mkdir_err != OK:
			push_warning(
				"SaveManager could not create directory %s (err=%d)" % [parent_dir, mkdir_err]
			)
			return mkdir_err

	var tmp_path: String = "%s.tmp" % effective_path
	var payload: String = JSON.stringify(active_profile.to_dictionary(), "\t")
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		push_warning("SaveManager failed to open %s (err=%d)" % [tmp_path, open_err])
		return open_err
	file.store_string(payload)
	file.close()

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, effective_path)
	if rename_err != OK:
		DirAccess.remove_absolute(tmp_path)
		push_warning(
			"SaveManager failed atomic rename to %s (err=%d)" % [effective_path, rename_err]
		)
		return rename_err

	current_profile = active_profile.clone_deep()
	return OK


func load_profile(source_path: String = "", emit_event: bool = true) -> SaveProfile:
	var effective_path: String = save_path if source_path.is_empty() else source_path
	var loaded: SaveProfile = null

	if not is_valid_user_path(effective_path):
		push_warning("SaveManager rejected invalid load path: %s" % effective_path)
		loaded = SaveProfile.create_starter()
	elif not FileAccess.file_exists(effective_path):
		push_warning("Save file missing at %s; initialising starter profile." % effective_path)
		loaded = SaveProfile.create_starter()
	else:
		var raw_text: String = FileAccess.get_file_as_string(effective_path)
		if raw_text.strip_edges().is_empty():
			push_warning("Save file empty at %s; initialising starter profile." % effective_path)
			loaded = SaveProfile.create_starter()
		else:
			var json := JSON.new()
			var parse_err: Error = json.parse(raw_text)
			if parse_err != OK:
				push_warning(
					(
						"Save file corrupt at %s (%s); initialising starter profile."
						% [effective_path, json.get_error_message()]
					)
				)
				loaded = SaveProfile.create_starter()
			else:
				loaded = SaveProfile.from_dictionary(json.data)

	current_profile = loaded.clone_deep()
	if emit_event and is_instance_valid(GameEvents):
		GameEvents.save_loaded.emit(current_profile.to_dictionary())
	return current_profile.clone_deep()


func delete_save(target_path: String = "") -> Error:
	var effective_path: String = save_path if target_path.is_empty() else target_path
	if not is_valid_user_path(effective_path):
		return ERR_INVALID_PARAMETER
	var tmp_path: String = "%s.tmp" % effective_path
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)
	if not FileAccess.file_exists(effective_path):
		return OK
	return DirAccess.remove_absolute(effective_path)


func _connect_events() -> void:
	if not is_instance_valid(GameEvents):
		return
	if not GameEvents.save_requested.is_connected(_on_save_requested):
		GameEvents.save_requested.connect(_on_save_requested)
	if not GameEvents.currency_changed.is_connected(_on_currency_changed):
		GameEvents.currency_changed.connect(_on_currency_changed)
	if not GameEvents.gear_equipped.is_connected(_on_gear_equipped):
		GameEvents.gear_equipped.connect(_on_gear_equipped)
	if not GameEvents.spell_fused.is_connected(_on_spell_fused):
		GameEvents.spell_fused.connect(_on_spell_fused)
	if not GameEvents.stage_completed.is_connected(_on_stage_completed):
		GameEvents.stage_completed.connect(_on_stage_completed)


func _disconnect_events() -> void:
	if not is_instance_valid(GameEvents):
		return
	if GameEvents.save_requested.is_connected(_on_save_requested):
		GameEvents.save_requested.disconnect(_on_save_requested)
	if GameEvents.currency_changed.is_connected(_on_currency_changed):
		GameEvents.currency_changed.disconnect(_on_currency_changed)
	if GameEvents.gear_equipped.is_connected(_on_gear_equipped):
		GameEvents.gear_equipped.disconnect(_on_gear_equipped)
	if GameEvents.spell_fused.is_connected(_on_spell_fused):
		GameEvents.spell_fused.disconnect(_on_spell_fused)
	if GameEvents.stage_completed.is_connected(_on_stage_completed):
		GameEvents.stage_completed.disconnect(_on_stage_completed)


func _on_currency_changed(new_balance: int, _delta: int) -> void:
	current_profile.currency = maxi(new_balance, 0)


func _on_gear_equipped(slot: int, item: GearItemResource) -> void:
	if not GearItemResource.is_valid_slot(slot):
		return
	if item == null or not item.is_valid() or int(item.slot) != slot:
		return
	var gear_id: String = String(item.id).strip_edges()
	if not (gear_id in current_profile.owned_gear_ids):
		current_profile.owned_gear_ids.append(gear_id)
	current_profile.equipped_gear_by_slot[slot] = gear_id


func _on_spell_fused(result_spell: SpellResource, _currency_spent: int) -> void:
	if result_spell == null or not result_spell.is_valid():
		return
	var spell_id: String = String(result_spell.id).strip_edges()
	if not (spell_id in current_profile.unlocked_spell_ids):
		current_profile.unlocked_spell_ids.append(spell_id)


func _on_stage_completed(stage_id: int, _rewards: Dictionary) -> void:
	if stage_id < 1:
		return
	current_profile.highest_unlocked_stage = maxi(
		current_profile.highest_unlocked_stage, stage_id + 1
	)


func _on_save_requested() -> void:
	save_profile()
