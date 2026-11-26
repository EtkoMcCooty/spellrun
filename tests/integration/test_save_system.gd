extends TestSuite


func test_starter_profile_defaults_and_deep_clone() -> bool:
	var starter: SaveProfile = SaveProfile.create_starter()
	assert_eq(starter.version, SaveProfile.SCHEMA_VERSION, "starter schema version matches")
	assert_eq(starter.currency, 0, "starter currency is 0")
	assert_eq(starter.highest_unlocked_stage, 1, "starter stage is 1")
	assert_true(starter.owned_gear_ids.has("wand_apprentice"), "starter owns apprentice wand")
	assert_true(starter.owned_gear_ids.has("robe_initiate"), "starter owns initiate robe")
	assert_true(starter.owned_gear_ids.has("hat_novice"), "starter owns novice hat")
	assert_eq(
		starter.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_apprentice",
		"starter equips apprentice wand in WEAPON slot",
	)
	assert_eq(
		starter.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.ROBE), ""),
		"robe_initiate",
		"starter equips initiate robe in ROBE slot",
	)
	assert_eq(
		starter.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.HAT), ""),
		"hat_novice",
		"starter equips novice hat in HAT slot",
	)
	assert_true(starter.unlocked_spell_ids.has("firebolt"), "starter unlocks firebolt")
	assert_true(starter.unlocked_spell_ids.has("frost_shard"), "starter unlocks frost_shard")
	assert_true(starter.equipped_spell_ids.has("firebolt"), "starter equips firebolt")

	var cloned: SaveProfile = starter.clone_deep()
	assert_ne(cloned, starter, "clone_deep creates distinct SaveProfile instance")
	cloned.currency = 999
	cloned.owned_gear_ids.append("wand_mythic")
	cloned.equipped_gear_by_slot[int(GearItemResource.GearSlot.WEAPON)] = "wand_mythic"
	cloned.unlocked_spell_ids.append("meteor")
	cloned.equipped_spell_ids.append("meteor")
	assert_eq(starter.currency, 0, "starter currency stays isolated after clone mutation")
	assert_false(starter.owned_gear_ids.has("wand_mythic"), "starter gear stays isolated")
	assert_eq(
		starter.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_apprentice",
		"starter equipped slot stays isolated",
	)
	assert_false(starter.unlocked_spell_ids.has("meteor"), "starter spells stay isolated")
	assert_false(starter.equipped_spell_ids.has("meteor"), "starter equipped spells isolated")

	# Verify clone_deep preserves exact raw fields without running schema fallback.
	var unvalidated := SaveProfile.new()
	unvalidated.version = SaveProfile.SCHEMA_VERSION + 1
	unvalidated.currency = 50
	var raw_clone: SaveProfile = unvalidated.clone_deep()
	assert_eq(
		raw_clone.version,
		SaveProfile.SCHEMA_VERSION + 1,
		"clone_deep preserves non-default version",
	)
	assert_eq(raw_clone.owned_gear_ids.size(), 0, "clone_deep preserves empty arrays")

	var exported_dict: Dictionary = starter.to_dictionary()
	exported_dict["currency"] = 1234
	var exported_gear: Array = exported_dict.get("owned_gear_ids", [])
	exported_gear.append("mutated_wand")
	var exported_slots: Dictionary = exported_dict.get("equipped_gear_by_slot", {})
	exported_slots[int(GearItemResource.GearSlot.WEAPON)] = "mutated_wand"
	var exported_unlocked: Array = exported_dict.get("unlocked_spell_ids", [])
	exported_unlocked.append("mutated_spell")
	var exported_equipped: Array = exported_dict.get("equipped_spell_ids", [])
	exported_equipped.append("mutated_spell")
	assert_eq(starter.currency, 0, "to_dictionary isolates scalar fields")
	assert_false(starter.owned_gear_ids.has("mutated_wand"), "to_dictionary isolates gear")
	assert_eq(
		starter.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_apprentice",
		"to_dictionary isolates equipped slots",
	)
	assert_false(
		starter.unlocked_spell_ids.has("mutated_spell"),
		"to_dictionary isolates unlocked spells",
	)
	assert_false(
		starter.equipped_spell_ids.has("mutated_spell"),
		"to_dictionary isolates equipped spells",
	)
	return true


func test_save_and_load_round_trip_preserves_all_fields() -> bool:
	var path: String = "user://test_save_round_trip.json"
	var backup_path: String = "user://test_save_backup.json"
	var nested_path: String = "user://profiles/slot_1.json"
	var writer := SaveManager.new(path)
	writer.delete_save()
	writer.delete_save(backup_path)
	writer.delete_save(nested_path)

	var custom := SaveProfile.new()
	custom.version = SaveProfile.SCHEMA_VERSION
	custom.currency = 100
	custom.owned_gear_ids = ["wand_apprentice", "wand_ember", "robe_silk", "hat_novice"]
	custom.equipped_gear_by_slot = {
		int(GearItemResource.GearSlot.WEAPON): "wand_ember",
		int(GearItemResource.GearSlot.ROBE): "robe_silk",
	}
	custom.unlocked_spell_ids = ["firebolt", "frost_shard", "steam_nova"]
	custom.equipped_spell_ids = ["steam_nova", "firebolt"]
	custom.highest_unlocked_stage = 2

	var save_err: Error = writer.save_profile(custom)
	assert_eq(save_err, OK, "save_profile succeeds to valid user:// path")
	custom.currency = 425
	var overwrite_err: Error = writer.save_profile(custom)
	assert_eq(overwrite_err, OK, "save_profile atomically overwrites existing save file")
	assert_true(FileAccess.file_exists(path), "save file exists on disk after save_profile")

	# Alternate target_path must not overwrite writer.current_profile.
	var backup := SaveProfile.create_starter()
	backup.currency = 999
	assert_eq(writer.save_profile(backup, backup_path), OK, "backup save_profile succeeds")
	assert_eq(writer.get_profile().currency, 425, "backup path leaves current_profile intact")

	# Unsupported version fails cleanly.
	var bad_ver := SaveProfile.create_starter()
	bad_ver.version = SaveProfile.SCHEMA_VERSION + 1
	assert_eq(
		writer.save_profile(bad_ver, backup_path),
		ERR_INVALID_DATA,
		"unsupported schema version rejected by save_profile",
	)

	# Nested directory save & load works cleanly.
	assert_eq(writer.save_profile(custom, nested_path), OK, "nested user:// path creates dir")
	assert_eq(
		writer.load_profile(nested_path, false).currency,
		425,
		"nested user:// save loads accurately",
	)

	var loaded_payload: Dictionary = {}
	var on_loaded := func(profile_dict: Dictionary) -> void:
		loaded_payload.merge(profile_dict, true)
	GameEvents.save_loaded.connect(on_loaded, CONNECT_ONE_SHOT)

	var reader := SaveManager.new(path)
	var restored: SaveProfile = reader.load_profile()
	if GameEvents.save_loaded.is_connected(on_loaded):
		GameEvents.save_loaded.disconnect(on_loaded)

	assert_eq(restored.version, SaveProfile.SCHEMA_VERSION, "restored schema version matches")
	assert_eq(restored.currency, 425, "restored currency preserves value")
	assert_eq(restored.highest_unlocked_stage, 2, "restored stage unlock preserves value")
	assert_eq(restored.owned_gear_ids.size(), 4, "restored owned gear count matches")
	assert_true(restored.owned_gear_ids.has("wand_ember"), "restored owned gear includes ember")
	assert_eq(
		restored.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_ember",
		"restored WEAPON slot restores integer key across JSON round-trip",
	)
	assert_eq(
		restored.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.ROBE), ""),
		"robe_silk",
		"restored ROBE slot restores integer key across JSON round-trip",
	)
	assert_eq(restored.unlocked_spell_ids.size(), 3, "restored unlocked spells count matches")
	assert_eq(restored.equipped_spell_ids, ["steam_nova", "firebolt"], "equipped spells match")
	assert_eq(int(loaded_payload.get("currency", -1)), 425, "GameEvents.save_loaded emitted")

	var del_err: Error = reader.delete_save()
	assert_eq(del_err, OK, "delete_save cleans up test file")
	assert_false(FileAccess.file_exists(path), "test save file removed after delete_save")
	writer.delete_save(backup_path)
	writer.delete_save(nested_path)
	DirAccess.remove_absolute("user://profiles")
	writer.free()
	reader.free()
	return true


func test_missing_or_corrupt_save_recovers_to_starter_profile() -> bool:
	var missing_path: String = "user://test_save_missing.json"
	var corrupt_path: String = "user://test_save_corrupt.json"
	var sanitise_path: String = "user://test_save_sanitise.json"
	var mgr := SaveManager.new(missing_path)
	mgr.delete_save(missing_path)
	mgr.delete_save(corrupt_path)
	mgr.delete_save(sanitise_path)

	var missing_loaded: SaveProfile = mgr.load_profile("", false)
	assert_eq(missing_loaded.currency, 0, "missing file falls back to starter currency")
	assert_eq(missing_loaded.highest_unlocked_stage, 1, "missing file falls back to stage 1")
	assert_true(missing_loaded.owned_gear_ids.has("wand_apprentice"), "missing fallback has wand")

	var corrupt_cases: Array[String] = [
		"",
		"{bad_json",
		"[1, 2, 3]",
		'{"version": 99, "currency": 500}',
	]
	for idx: int in range(corrupt_cases.size()):
		var raw_text: String = corrupt_cases[idx]
		var f: FileAccess = FileAccess.open(corrupt_path, FileAccess.WRITE)
		assert_not_null(f, "opened temp corrupt file case %d" % idx)
		if f != null:
			f.store_string(raw_text)
			f.close()
		var recovered: SaveProfile = mgr.load_profile(corrupt_path, false)
		assert_eq(
			recovered.version,
			SaveProfile.SCHEMA_VERSION,
			"corrupt case %d recovers latest schema version" % idx,
		)
		assert_eq(recovered.currency, 0, "corrupt case %d recovers starter currency" % idx)
		assert_true(
			recovered.owned_gear_ids.has("wand_apprentice"),
			"corrupt case %d recovers starter gear" % idx,
		)

	var dirty_json: String = (
		JSON
		. stringify(
			{
				"version": 1,
				"currency": -50,
				"highest_unlocked_stage": 0,
				"owned_gear_ids": ["wand_apprentice", "", "   ", 123, "wand_apprentice"],
				"equipped_gear_by_slot":
				{
					"0": "wand_apprentice",
					"1": "unowned_robe",
					"0.5": "wand_apprentice",
					"99": "wand_apprentice",
					"999999999999999999999999999": "wand_apprentice",
				},
				"unlocked_spell_ids": ["firebolt", "firebolt"],
				"equipped_spell_ids": ["unowned_spell"],
			}
		)
	)
	var sf: FileAccess = FileAccess.open(sanitise_path, FileAccess.WRITE)
	assert_not_null(sf, "opened temp sanitise test file")
	if sf != null:
		sf.store_string(dirty_json)
		sf.close()
	var sanitised: SaveProfile = mgr.load_profile(sanitise_path, false)
	assert_eq(sanitised.currency, 0, "negative currency clamps to 0")
	assert_eq(sanitised.highest_unlocked_stage, 1, "stage below 1 clamps to 1")
	assert_eq(sanitised.owned_gear_ids, ["wand_apprentice"], "owned gear deduplicated & valid")
	assert_eq(
		sanitised.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_apprentice",
		"valid owned slot 0 preserved",
	)
	assert_false(
		sanitised.equipped_gear_by_slot.has(int(GearItemResource.GearSlot.ROBE)),
		"unowned equipped robe stripped",
	)
	assert_false(sanitised.equipped_gear_by_slot.has(99), "out-of-enum equipped slot stripped")
	assert_eq(sanitised.unlocked_spell_ids, ["firebolt"], "unlocked spells deduplicated")
	assert_eq(
		sanitised.equipped_spell_ids,
		["firebolt"],
		"unowned equipped spell falls back to first unlocked spell",
	)

	# Direct from_dictionary boundary coverage (NAN, INF, 1e25, empty lists, non-dict roots).
	assert_eq(
		SaveProfile.from_dictionary(null).version,
		SaveProfile.SCHEMA_VERSION,
		"null root recovers starter",
	)
	assert_eq(
		SaveProfile.from_dictionary(123).version,
		SaveProfile.SCHEMA_VERSION,
		"int root recovers starter",
	)
	assert_eq(
		SaveProfile.from_dictionary({"version": 1.5, "currency": 50}).currency,
		0,
		"fractional schema version recovers starter",
	)
	assert_eq(
		SaveProfile.from_dictionary({"version": true, "currency": 50}).currency,
		0,
		"bool schema version recovers starter",
	)
	var float_edge: SaveProfile = (
		SaveProfile
		. from_dictionary(
			{
				"version": 1,
				"currency": NAN,
				"highest_unlocked_stage": INF,
				"owned_gear_ids": [],
				"unlocked_spell_ids": [],
			}
		)
	)
	assert_eq(float_edge.currency, 0, "NAN currency recovers cleanly to 0")
	assert_eq(float_edge.highest_unlocked_stage, 1, "INF stage recovers cleanly to 1")
	assert_eq(
		SaveProfile.from_dictionary({"version": 2, "saved_at_unix": -42}).saved_at_unix,
		0,
		"negative saved_at_unix clamps to 0",
	)
	assert_eq(
		SaveProfile.from_dictionary({"version": 2, "saved_at_unix": NAN}).saved_at_unix,
		0,
		"NAN saved_at_unix recovers to 0",
	)
	assert_eq(
		SaveProfile.from_dictionary({"version": 2, "saved_at_unix": 1e25}).saved_at_unix,
		SaveProfile.MAX_SAFE_JSON_INT,
		"1e25 saved_at_unix caps cleanly at MAX_SAFE_JSON_INT",
	)
	assert_eq(
		float_edge.owned_gear_ids.size(),
		SaveProfile.STARTER_GEAR_IDS.size(),
		"empty owned gear falls back to starter",
	)
	assert_eq(
		float_edge.unlocked_spell_ids.size(),
		SaveProfile.STARTER_SPELL_IDS.size(),
		"empty unlocked spells fall back to starter",
	)
	var huge_float: SaveProfile = SaveProfile.from_dictionary({"version": 1, "currency": 1e25})
	assert_eq(
		huge_float.currency,
		SaveProfile.MAX_SAFE_JSON_INT,
		"1e25 currency caps cleanly at MAX_SAFE_JSON_INT without overflow",
	)

	mgr.delete_save(corrupt_path)
	mgr.delete_save(sanitise_path)
	mgr.free()
	return true


func test_res_path_and_traversal_rejected() -> bool:
	assert_true(
		SaveManager.is_valid_user_path("user://save_data.json"), "default user:// path valid"
	)
	assert_true(
		SaveManager.is_valid_user_path("user://profiles/slot_1.json"),
		"nested user:// json path valid",
	)
	assert_false(
		SaveManager.is_valid_user_path("res://save_data.json"), "res:// path strictly rejected"
	)
	assert_false(
		SaveManager.is_valid_user_path("user://../escape.json"), "parent traversal rejected"
	)
	assert_false(
		SaveManager.is_valid_user_path("user://sub/../save.json"), "nested traversal rejected"
	)
	assert_false(SaveManager.is_valid_user_path("user://"), "empty filename rejected")
	assert_false(SaveManager.is_valid_user_path("user://.json"), "empty stem .json rejected")
	assert_false(SaveManager.is_valid_user_path(""), "empty string path rejected")
	assert_false(SaveManager.is_valid_user_path("save_data.json"), "relative path rejected")
	assert_false(
		SaveManager.is_valid_user_path("user://save_data.txt"), "non-json extension rejected"
	)

	var mgr := SaveManager.new("user://test_save_unused.json")
	var starter: SaveProfile = SaveProfile.create_starter()
	starter.currency = 321
	mgr.current_profile = starter.clone_deep()

	assert_eq(
		mgr.save_profile(starter, "res://save_data.json"),
		ERR_INVALID_PARAMETER,
		"save_profile rejects res:// writes",
	)
	assert_eq(
		mgr.save_profile(starter, "user://../escape.json"),
		ERR_INVALID_PARAMETER,
		"save_profile rejects path traversal",
	)
	assert_eq(
		mgr.delete_save("res://save_data.json"),
		ERR_INVALID_PARAMETER,
		"delete_save rejects res:// paths",
	)
	assert_eq(
		mgr.load_profile("res://save_data.json").currency,
		321,
		"invalid load_profile path preserves active current_profile",
	)
	assert_false(FileAccess.file_exists("res://save_data.json"), "res://save_data.json not created")
	mgr.free()
	return true


func test_game_events_integration_and_auto_save() -> bool:
	var path: String = "user://test_save_events.json"
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var mgr := SaveManager.new(path)
	mgr.delete_save()
	tree.root.add_child(mgr)
	await tree.process_frame

	var storm_wand := GearItemResource.new()
	storm_wand.id = &"wand_storm"
	storm_wand.display_name = "Storm Wand"
	storm_wand.slot = GearItemResource.GearSlot.WEAPON
	storm_wand.bonus_spell_power = 18.0

	var wrong_slot_wand := GearItemResource.new()
	wrong_slot_wand.id = &"wand_bad"
	wrong_slot_wand.display_name = "Bad Slot Wand"
	wrong_slot_wand.slot = GearItemResource.GearSlot.HAT

	var arc_blast := SpellResource.new()
	arc_blast.id = &"arc_blast"
	arc_blast.display_name = "Arc Blast"
	arc_blast.element = &"storm"
	arc_blast.base_damage = 35.0
	arc_blast.cooldown_sec = 1.1
	arc_blast.is_fused = true

	var invalid_spell := SpellResource.new()

	GameEvents.currency_changed.emit(-99, -99)
	assert_eq(mgr.get_profile().currency, 0, "negative currency event clamps to 0")
	GameEvents.currency_changed.emit(175, 175)

	GameEvents.gear_equipped.emit(GearItemResource.GearSlot.WEAPON, wrong_slot_wand)
	assert_false(
		mgr.get_profile().owned_gear_ids.has("wand_bad"), "mismatched gear_equipped ignored"
	)
	GameEvents.gear_equipped.emit(GearItemResource.GearSlot.WEAPON, storm_wand)
	GameEvents.gear_equipped.emit(GearItemResource.GearSlot.ROBE, null)
	assert_false(
		mgr.get_profile().equipped_gear_by_slot.has(int(GearItemResource.GearSlot.ROBE)),
		"null gear_equipped unequips slot",
	)

	GameEvents.spell_fused.emit(invalid_spell, 10)
	GameEvents.spell_fused.emit(arc_blast, 50)

	GameEvents.stage_completed.emit(0, {})
	GameEvents.stage_completed.emit(
		2, {"currency": 100, "gear_ids": ["wand_reward", &"hat_reward"]}
	)
	GameEvents.stage_completed.emit(1, {})
	GameEvents.save_requested.emit()

	# Removing from tree disconnects GameEvents handlers cleanly.
	tree.root.remove_child(mgr)
	GameEvents.currency_changed.emit(9999, 9000)
	assert_eq(mgr.get_profile().currency, 175, "_exit_tree disconnects signal updates")
	mgr.free()

	var verifier := SaveManager.new(path)
	var reloaded: SaveProfile = verifier.load_profile("", false)
	assert_eq(reloaded.currency, 175, "currency_changed persisted via save_requested")
	assert_true(reloaded.owned_gear_ids.has("wand_storm"), "equipped gear added to owned list")
	assert_true(reloaded.owned_gear_ids.has("wand_reward"), "stage reward gear persisted")
	assert_true(reloaded.owned_gear_ids.has("hat_reward"), "StringName stage reward persisted")
	assert_eq(
		reloaded.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_storm",
		"gear_equipped persisted in WEAPON slot",
	)
	assert_false(
		reloaded.equipped_gear_by_slot.has(int(GearItemResource.GearSlot.ROBE)),
		"unequipped ROBE slot persisted",
	)
	assert_true(reloaded.unlocked_spell_ids.has("arc_blast"), "spell_fused persisted unlock")
	assert_eq(reloaded.highest_unlocked_stage, 3, "stage_completed non-regressive unlock")

	verifier.delete_save()
	verifier.free()
	return true


func test_main_scene_mounts_and_hydrates_save_manager() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var packed: PackedScene = load("res://main.tscn")
	assert_not_null(packed, "res://main.tscn loads cleanly")
	if packed == null:
		return true

	var main_node: Node = packed.instantiate()
	tree.root.add_child(main_node)
	await tree.process_frame

	var child_mgr: Node = main_node.get_node_or_null("SaveManager")
	assert_true(child_mgr is SaveManager, "Main scene mounts persistent SaveManager child")
	var bound_mgr: Variant = main_node.get("save_manager")
	assert_true(bound_mgr is SaveManager, "Main.save_manager reference is populated on boot")
	if bound_mgr is SaveManager:
		var mgr: SaveManager = bound_mgr as SaveManager
		assert_eq(mgr.get_profile().version, SaveProfile.SCHEMA_VERSION, "boot profile hydrated")

	main_node.queue_free()
	await tree.process_frame
	return true


func test_v1_save_migrates_seamlessly_to_v2() -> bool:
	var path: String = "user://test_save_v1_migrate.json"
	var mgr := SaveManager.new(path)
	mgr.delete_save()

	var v1_payload: String = (
		JSON
		. stringify(
			{
				"version": 1,
				"currency": 310,
				"owned_gear_ids": ["wand_apprentice", "wand_storm", "robe_initiate", "hat_novice"],
				"equipped_gear_by_slot":
				{
					"0": "wand_storm",
					"1": "robe_initiate",
					"2": "hat_novice",
				},
				"unlocked_spell_ids": ["firebolt", "frost_shard", "steam_burst"],
				"equipped_spell_ids": ["steam_burst", "firebolt"],
				"highest_unlocked_stage": 2,
			}
		)
	)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "opened temp v1 save file")
	if file != null:
		file.store_string(v1_payload)
		file.close()

	var migrated: SaveProfile = mgr.load_profile("", false)
	assert_eq(migrated.version, SaveProfile.SCHEMA_VERSION, "v1 save upgrades to schema v2")
	assert_eq(migrated.saved_at_unix, 0, "legacy v1 save without timestamp defaults to 0")
	assert_eq(migrated.currency, 310, "v1 currency preserved after migration")
	assert_eq(migrated.highest_unlocked_stage, 2, "v1 stage unlock preserved after migration")
	assert_true(migrated.owned_gear_ids.has("wand_storm"), "v1 owned gear preserved")
	assert_eq(
		migrated.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_storm",
		"v1 equipped weapon preserved",
	)
	assert_true(migrated.unlocked_spell_ids.has("steam_burst"), "v1 fused spell preserved")
	assert_eq(
		migrated.equipped_spell_ids,
		["steam_burst", "firebolt"],
		"v1 equipped spells preserved",
	)

	assert_eq(mgr.save_profile(migrated), OK, "saving migrated v2 profile succeeds")
	var saved_text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(saved_text)
	assert_true(parsed is Dictionary, "re-saved migrated JSON parses as Dictionary")
	if parsed is Dictionary:
		var parsed_dict: Dictionary = parsed
		assert_eq(int(parsed_dict.get("version", -1)), 2, "re-saved JSON persists version 2")
		assert_true(
			int(parsed_dict.get("saved_at_unix", 0)) > 0,
			"re-saved JSON stamps positive saved_at_unix",
		)

	var reloaded: SaveProfile = mgr.load_profile("", false)
	assert_true(reloaded.saved_at_unix > 0, "reloaded v2 save preserves saved_at_unix")
	assert_eq(reloaded.currency, 310, "reloaded v2 save keeps migrated currency")

	mgr.delete_save()
	mgr.free()
	return true


func test_future_schema_version_rejected() -> bool:
	var path: String = "user://test_save_future_ver.json"
	var mgr := SaveManager.new(path)
	mgr.delete_save()

	for future_ver: int in [3, 99]:
		var from_dict: SaveProfile = SaveProfile.from_dictionary(
			{"version": future_ver, "currency": 777, "highest_unlocked_stage": 2}
		)
		assert_eq(
			from_dict.version,
			SaveProfile.SCHEMA_VERSION,
			"from_dictionary recovers latest schema for future version %d" % future_ver,
		)
		assert_eq(
			from_dict.currency,
			0,
			"from_dictionary rejects future version %d payload" % future_ver,
		)

		var bad_profile := SaveProfile.create_starter()
		bad_profile.version = future_ver
		assert_eq(
			mgr.save_profile(bad_profile),
			ERR_INVALID_DATA,
			"save_profile rejects future schema version %d" % future_ver,
		)
		assert_false(
			FileAccess.file_exists(path),
			"rejected future version %d writes no file" % future_ver,
		)

	var inv := GearInventory.create_with_defaults()
	inv.apply_save_dictionary({"version": 2, "owned_gear_ids": ["wand_apprentice", "wand_storm"]})
	assert_true(inv.is_owned(&"wand_storm"), "GearInventory accepts schema version 2")
	inv.apply_save_dictionary({"version": 3, "owned_gear_ids": ["wand_apprentice", "wand_storm"]})
	assert_false(inv.is_owned(&"wand_storm"), "GearInventory rejects future schema version 3")

	var book := SpellBook.create_with_defaults()
	book.apply_save_dictionary({"version": 2, "unlocked_spell_ids": ["firebolt", "storm_lance"]})
	assert_true(book.is_unlocked(&"storm_lance"), "SpellBook accepts schema version 2")
	book.apply_save_dictionary({"version": 3, "unlocked_spell_ids": ["firebolt", "storm_lance"]})
	assert_false(book.is_unlocked(&"storm_lance"), "SpellBook rejects future schema version 3")

	mgr.delete_save()
	mgr.free()
	return true


func test_backup_created_and_recovers_corrupt_primary() -> bool:
	var path: String = "user://test_save_bak_recover.json"
	var bak_path: String = SaveManager.get_backup_path(path)
	var mgr := SaveManager.new(path)
	mgr.delete_save()

	var profile_a := SaveProfile.create_starter()
	profile_a.currency = 240
	profile_a.highest_unlocked_stage = 2
	profile_a.unlocked_spell_ids = ["firebolt", "frost_shard", "steam_burst"]
	assert_eq(mgr.save_profile(profile_a), OK, "initial profile A save succeeds")
	assert_false(
		FileAccess.file_exists(bak_path), "first save does not create .bak before overwrite"
	)

	var profile_b := SaveProfile.create_starter()
	profile_b.currency = 500
	profile_b.highest_unlocked_stage = 3
	assert_eq(mgr.save_profile(profile_b), OK, "second save succeeds and rotates backup")
	assert_true(FileAccess.file_exists(bak_path), ".bak exists after second save")

	var corrupt_file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(corrupt_file, "opened primary save to simulate corruption")
	if corrupt_file != null:
		corrupt_file.store_string("{broken")
		corrupt_file.close()

	# Saving while primary is corrupt must NOT clobber the valid .bak with corrupt bytes.
	var reader := SaveManager.new(path)
	var recovered: SaveProfile = reader.load_profile("", false)
	assert_eq(recovered.version, SaveProfile.SCHEMA_VERSION, "recovered backup has current schema")
	assert_eq(recovered.currency, 240, "corrupt primary recovers currency from .bak")
	assert_eq(recovered.highest_unlocked_stage, 2, "corrupt primary recovers stage from .bak")
	assert_true(
		recovered.unlocked_spell_ids.has("steam_burst"),
		"corrupt primary recovers unlocked spells from .bak",
	)

	# Verify saving over a corrupt primary preserves valid .bak instead of clobbering it.
	var profile_c := SaveProfile.create_starter()
	profile_c.currency = 888
	assert_eq(mgr.save_profile(profile_c), OK, "saving profile C over corrupt primary succeeds")
	var bak_text: String = FileAccess.get_file_as_string(bak_path)
	assert_ne(bak_text, "{broken", "corrupt primary did not overwrite valid .bak")

	# Future-version primary falls back to valid .bak instead of discarding progression.
	var future_file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if future_file != null:
		future_file.store_string('{"version": 99, "currency": 9999}')
		future_file.close()
	var future_recovered: SaveProfile = reader.load_profile("", false)
	assert_eq(
		future_recovered.currency,
		240,
		"future-version primary recovers valid .bak progression",
	)

	# Missing primary with intact .bak recovers on boot via load_or_init_profile().
	DirAccess.remove_absolute(path)
	var boot_reader := SaveManager.new(path)
	var boot_recovered: SaveProfile = boot_reader.load_or_init_profile(false)
	assert_eq(boot_recovered.currency, 240, "load_or_init_profile recovers intact .bak")
	boot_reader.free()

	mgr.delete_save()
	mgr.free()
	reader.free()
	return true


func test_dual_corrupt_primary_and_backup_falls_back_to_starter() -> bool:
	var path: String = "user://test_save_dual_corrupt.json"
	var bak_path: String = SaveManager.get_backup_path(path)
	var mgr := SaveManager.new(path)
	mgr.delete_save()

	var f_primary: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f_primary != null:
		f_primary.store_string("{broken_primary")
		f_primary.close()
	var f_bak: FileAccess = FileAccess.open(bak_path, FileAccess.WRITE)
	if f_bak != null:
		f_bak.store_string("not_json")
		f_bak.close()

	var recovered: SaveProfile = mgr.load_profile("", false)
	assert_eq(recovered.version, SaveProfile.SCHEMA_VERSION, "dual-corrupt falls back to v2")
	assert_eq(recovered.currency, 0, "dual-corrupt falls back to starter currency")
	assert_eq(recovered.highest_unlocked_stage, 1, "dual-corrupt falls back to stage 1")
	assert_true(recovered.owned_gear_ids.has("wand_apprentice"), "dual-corrupt restores starter")

	mgr.delete_save()
	mgr.free()
	return true


func test_delete_save_removes_primary_tmp_and_bak() -> bool:
	var path: String = "user://test_save_delete_all.json"
	var bak_path: String = SaveManager.get_backup_path(path)
	var tmp_path: String = "%s.tmp" % path
	var bak_tmp_path: String = "%s.tmp" % bak_path
	var mgr := SaveManager.new(path)
	mgr.delete_save()

	var profile := SaveProfile.create_starter()
	assert_eq(mgr.save_profile(profile), OK, "first save for delete test")
	profile.currency = 100
	assert_eq(mgr.save_profile(profile), OK, "second save creates .bak for delete test")

	for extra_path: String in [tmp_path, bak_tmp_path]:
		var tf: FileAccess = FileAccess.open(extra_path, FileAccess.WRITE)
		if tf != null:
			tf.store_string("{}")
			tf.close()

	assert_true(FileAccess.file_exists(path), "primary exists before delete_save")
	assert_true(FileAccess.file_exists(bak_path), ".bak exists before delete_save")
	assert_true(FileAccess.file_exists(tmp_path), ".tmp exists before delete_save")
	assert_true(FileAccess.file_exists(bak_tmp_path), ".bak.tmp exists before delete_save")

	assert_eq(mgr.delete_save(), OK, "delete_save removes primary, .tmp, and .bak")
	assert_false(FileAccess.file_exists(path), "primary removed after delete_save")
	assert_false(FileAccess.file_exists(bak_path), ".bak removed after delete_save")
	assert_false(FileAccess.file_exists(tmp_path), ".tmp removed after delete_save")
	assert_false(FileAccess.file_exists(bak_tmp_path), ".bak.tmp removed after delete_save")

	mgr.free()
	return true
