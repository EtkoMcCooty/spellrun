class_name SaveManager
extends Node

## Offline local JSON save manager persisting player progression strictly under user://.

const DEFAULT_SAVE_PATH: String = "user://save_data.json"
const MAX_SAVE_FILE_BYTES: int = 1048576

@export var save_path: String = DEFAULT_SAVE_PATH
var current_profile: SaveProfile = SaveProfile.create_starter()


func _init(custom_save_path: String = DEFAULT_SAVE_PATH) -> void:
	save_path = custom_save_path


func _enter_tree() -> void:
	_connect_events()


func _exit_tree() -> void:
	_disconnect_events()


static func get_backup_path(path: String) -> String:
	return "%s.bak" % path


static func is_valid_user_path(path: String) -> bool:
	var trimmed: String = path.strip_edges()
	if path.is_empty() or path != trimmed or not path.begins_with("user://"):
		return false
	if path.contains("\n") or path.contains("\r") or path.contains("\t"):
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
	var leaf: String = segments[segments.size() - 1]
	return not leaf.get_basename().is_empty()


func get_profile() -> SaveProfile:
	return _ensure_profile().clone_deep()


func save_profile(profile: SaveProfile = null, target_path: String = "") -> Error:
	var effective_path: String = save_path if target_path.is_empty() else target_path
	if not is_valid_user_path(effective_path):
		push_warning("SaveManager rejected invalid save path: %s" % effective_path)
		return ERR_INVALID_PARAMETER

	var active_profile: SaveProfile = profile if profile != null else _ensure_profile()
	if not SaveProfile.is_supported_version(active_profile.version):
		push_warning(
			"SaveManager rejected unsupported profile schema version: %d" % active_profile.version
		)
		return ERR_INVALID_DATA
	var normalised: SaveProfile = active_profile.sanitised()
	var now_unix: int = maxi(int(Time.get_unix_time_from_system()), 1)
	normalised.saved_at_unix = maxi(normalised.saved_at_unix, now_unix)

	var parent_dir: String = effective_path.get_base_dir()
	if not parent_dir.is_empty() and parent_dir != "user://" and parent_dir != "user:/":
		var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
		if mkdir_err != OK:
			push_warning(
				"SaveManager could not create directory %s (err=%d)" % [parent_dir, mkdir_err]
			)
			return mkdir_err

	var payload: String = JSON.stringify(normalised.to_dictionary(), "\t")
	var write_err: Error = _write_atomic_json(effective_path, payload)
	if write_err != OK:
		return write_err

	if effective_path == save_path:
		current_profile = normalised.clone_deep()
	return OK


func _write_atomic_json(effective_path: String, payload: String) -> Error:
	_rotate_backup_if_valid(effective_path)
	return _write_atomic_bytes(effective_path, payload.to_utf8_buffer())


func _rotate_backup_if_valid(effective_path: String) -> void:
	if not FileAccess.file_exists(effective_path):
		return
	if _try_read_and_parse_profile(effective_path) == null:
		return
	var src: FileAccess = FileAccess.open(effective_path, FileAccess.READ)
	if src == null:
		return
	var src_len: int = src.get_length()
	if src_len <= 0 or src_len > MAX_SAVE_FILE_BYTES:
		src.close()
		return
	var raw_bytes: PackedByteArray = src.get_buffer(src_len)
	var read_err: Error = src.get_error()
	src.close()
	if raw_bytes.is_empty() or (read_err != OK and read_err != ERR_FILE_EOF):
		return
	var bak_path: String = get_backup_path(effective_path)
	var bak_err: Error = _write_atomic_bytes(bak_path, raw_bytes)
	if bak_err != OK:
		push_warning("SaveManager failed to rotate backup %s (err=%d)" % [bak_path, bak_err])


func _write_atomic_bytes(target_path: String, bytes: PackedByteArray) -> Error:
	var tmp_path: String = "%s.tmp" % target_path
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		if open_err == OK:
			open_err = ERR_FILE_CANT_OPEN
		push_warning("SaveManager failed to open %s (err=%d)" % [tmp_path, open_err])
		return open_err

	var write_ok: bool = file.store_buffer(bytes)
	file.flush()
	var write_err: Error = file.get_error()
	file.close()
	if not write_ok or write_err != OK:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		var err_code: Error = write_err if write_err != OK else ERR_FILE_CANT_WRITE
		push_warning("SaveManager failed to write %s (err=%d)" % [tmp_path, err_code])
		return err_code

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err != OK:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		push_warning("SaveManager failed atomic rename to %s (err=%d)" % [target_path, rename_err])
		return rename_err

	return OK


func load_profile(source_path: String = "", emit_event: bool = true) -> SaveProfile:
	var effective_path: String = save_path if source_path.is_empty() else source_path
	if not is_valid_user_path(effective_path):
		push_warning("SaveManager rejected invalid load path: %s" % effective_path)
		return _ensure_profile().clone_deep()

	var loaded: SaveProfile = null
	if not FileAccess.file_exists(effective_path):
		push_warning("Save file missing at %s; initialising starter profile." % effective_path)
	else:
		loaded = _try_read_and_parse_profile(effective_path)

	if loaded == null:
		var bak_path: String = get_backup_path(effective_path)
		if FileAccess.file_exists(bak_path):
			loaded = _try_read_and_parse_profile(bak_path)
			if loaded != null:
				push_warning("SaveManager recovered profile from backup %s." % bak_path)

	if loaded == null:
		loaded = SaveProfile.create_starter()

	current_profile = loaded.clone_deep()
	if emit_event:
		_emit_save_loaded()
	return current_profile.clone_deep()


func load_or_init_profile(emit_event: bool = true) -> SaveProfile:
	if is_valid_user_path(save_path) and FileAccess.file_exists(save_path):
		return load_profile(save_path, emit_event)
	var bak_path: String = get_backup_path(save_path)
	if is_valid_user_path(save_path) and FileAccess.file_exists(bak_path):
		return load_profile(save_path, emit_event)
	current_profile = SaveProfile.create_starter()
	if emit_event:
		_emit_save_loaded()
	return current_profile.clone_deep()


func delete_save(target_path: String = "") -> Error:
	var effective_path: String = save_path if target_path.is_empty() else target_path
	if not is_valid_user_path(effective_path):
		return ERR_INVALID_PARAMETER
	var bak_path: String = get_backup_path(effective_path)
	var candidates: Array[String] = [
		effective_path,
		"%s.tmp" % effective_path,
		bak_path,
		"%s.tmp" % bak_path,
	]
	var first_err: Error = OK
	for candidate: String in candidates:
		if FileAccess.file_exists(candidate):
			var err: Error = DirAccess.remove_absolute(candidate)
			if err != OK and first_err == OK:
				first_err = err
	return first_err


func _read_raw_save_text(effective_path: String) -> String:
	var file: FileAccess = FileAccess.open(effective_path, FileAccess.READ)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		push_warning(
			(
				"Save file unreadable at %s (err=%d); initialising starter profile."
				% [effective_path, open_err]
			)
		)
		return ""

	var file_bytes: int = file.get_length()
	if file_bytes > MAX_SAVE_FILE_BYTES:
		file.close()
		push_warning(
			"Save file at %s exceeds size limit; initialising starter profile." % effective_path
		)
		return ""

	var raw_text: String = file.get_as_text()
	var read_err: Error = file.get_error()
	file.close()
	if read_err != OK and read_err != ERR_FILE_EOF:
		push_warning(
			(
				"Save file read failed at %s (err=%d); initialising starter profile."
				% [effective_path, read_err]
			)
		)
		return ""

	if raw_text.strip_edges().is_empty():
		push_warning("Save file empty at %s; initialising starter profile." % effective_path)
		return ""

	return raw_text


func _try_read_and_parse_profile(effective_path: String) -> SaveProfile:
	var raw_text: String = _read_raw_save_text(effective_path)
	if raw_text.is_empty():
		return null

	var json := JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK:
		push_warning(
			(
				"Save file corrupt at %s (%s); initialising starter profile."
				% [effective_path, json.get_error_message()]
			)
		)
		return null

	if not (json.data is Dictionary):
		push_warning("SaveProfile expected Dictionary root; falling back to starter profile.")
		return null

	var root_dict: Dictionary = json.data
	if not SaveProfile.is_supported_version(root_dict.get("version", -1)):
		push_warning("SaveProfile schema version mismatch; falling back to starter profile.")
		return null

	return SaveProfile.from_dictionary(root_dict)


func _ensure_profile() -> SaveProfile:
	if current_profile == null:
		current_profile = SaveProfile.create_starter()
	return current_profile


func _get_event_bus() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameEvents")


func _emit_save_loaded() -> void:
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"save_loaded"):
		Signal(bus, &"save_loaded").emit(current_profile.to_dictionary())


func _event_bindings(bus: Node) -> Array[Array]:
	return [
		[Signal(bus, &"save_requested"), _on_save_requested],
		[Signal(bus, &"currency_changed"), _on_currency_changed],
		[Signal(bus, &"gear_equipped"), _on_gear_equipped],
		[Signal(bus, &"spell_equipped"), _on_spell_equipped],
		[Signal(bus, &"spell_fused"), _on_spell_fused],
		[Signal(bus, &"stage_completed"), _on_stage_completed],
	]


func _connect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	for binding: Array in _event_bindings(bus):
		var sig: Signal = binding[0]
		var handler: Callable = binding[1]
		if bus.has_signal(sig.get_name()) and not sig.is_connected(handler):
			sig.connect(handler)


func _disconnect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	for binding: Array in _event_bindings(bus):
		var sig: Signal = binding[0]
		var handler: Callable = binding[1]
		if bus.has_signal(sig.get_name()) and sig.is_connected(handler):
			sig.disconnect(handler)


func _on_currency_changed(new_balance: int, _delta: int) -> void:
	var profile: SaveProfile = _ensure_profile()
	profile.currency = clampi(new_balance, 0, SaveProfile.MAX_SAFE_JSON_INT)


func _on_gear_equipped(slot: int, item: GearItemResource) -> void:
	if not GearItemResource.is_valid_slot(slot):
		return
	var profile: SaveProfile = _ensure_profile()
	if item == null:
		profile.equipped_gear_by_slot.erase(slot)
		return
	if not item.is_valid() or int(item.slot) != slot:
		return
	var gear_id: String = String(item.id).strip_edges()
	if not (gear_id in profile.owned_gear_ids):
		profile.owned_gear_ids.append(gear_id)
	profile.equipped_gear_by_slot[slot] = gear_id


func _on_spell_equipped(slot_index: int, spell: SpellResource) -> void:
	if slot_index < 0 or slot_index >= SpellResource.MAX_ACTIVE_SLOTS:
		return
	if spell == null or not spell.is_valid():
		return
	var profile: SaveProfile = _ensure_profile()
	var spell_id: String = String(spell.id).strip_edges()
	if spell_id.is_empty():
		return
	if not (spell_id in profile.unlocked_spell_ids):
		profile.unlocked_spell_ids.append(spell_id)
	var slots: Array[String] = []
	for idx: int in range(SpellResource.MAX_ACTIVE_SLOTS):
		if idx < profile.equipped_spell_ids.size():
			slots.append(String(profile.equipped_spell_ids[idx]).strip_edges())
		else:
			slots.append("")
	var prev_in_target: String = slots[slot_index]
	for other_idx: int in range(SpellResource.MAX_ACTIVE_SLOTS):
		if other_idx != slot_index and slots[other_idx] == spell_id:
			slots[other_idx] = prev_in_target
			break
	slots[slot_index] = spell_id
	if slots[0].is_empty() and not profile.unlocked_spell_ids.is_empty():
		var fallback: String = String(profile.unlocked_spell_ids[0]).strip_edges()
		if not fallback.is_empty() and fallback != spell_id:
			slots[0] = fallback
	var updated: Array[String] = []
	for entry: String in slots:
		if not entry.is_empty() and not (entry in updated):
			updated.append(entry)
	profile.equipped_spell_ids = updated


func _on_spell_fused(result_spell: SpellResource, _currency_spent: int) -> void:
	if result_spell == null or not result_spell.is_valid():
		return
	var profile: SaveProfile = _ensure_profile()
	var spell_id: String = String(result_spell.id).strip_edges()
	if not (spell_id in profile.unlocked_spell_ids):
		profile.unlocked_spell_ids.append(spell_id)


func _on_stage_completed(stage_id: int, rewards: Dictionary) -> void:
	if stage_id < 1:
		return
	var profile: SaveProfile = _ensure_profile()
	var next_stage: int = mini(stage_id, SaveProfile.MAX_SAFE_JSON_INT - 1) + 1
	profile.highest_unlocked_stage = maxi(profile.highest_unlocked_stage, next_stage)
	var raw_gear_ids: Variant = rewards.get("gear_ids", [])
	if raw_gear_ids is Array:
		for entry: Variant in raw_gear_ids:
			if not (entry is String or entry is StringName):
				continue
			var gear_id: String = String(entry).strip_edges()
			if not gear_id.is_empty() and not (gear_id in profile.owned_gear_ids):
				profile.owned_gear_ids.append(gear_id)
	var raw_spell_ids: Variant = rewards.get("spell_ids", [])
	if raw_spell_ids is Array:
		for entry: Variant in raw_spell_ids:
			if not (entry is String or entry is StringName):
				continue
			var spell_id: String = String(entry).strip_edges()
			if not spell_id.is_empty() and not (spell_id in profile.unlocked_spell_ids):
				profile.unlocked_spell_ids.append(spell_id)


func _on_save_requested() -> void:
	save_profile()
