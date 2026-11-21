extends TestSuite


func test_starter_profile_defaults_and_deep_clone() -> bool:
	var starter: SaveProfile = SaveProfile.create_starter()
	assert_eq(starter.version, SaveProfile.SCHEMA_VERSION, "starter schema version is 1")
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
	assert_eq(starter.currency, 0, "starter currency stays isolated after clone mutation")
	assert_false(starter.owned_gear_ids.has("wand_mythic"), "starter gear stays isolated")
	assert_eq(
		starter.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_apprentice",
		"starter equipped slot stays isolated",
	)
	assert_false(starter.unlocked_spell_ids.has("meteor"), "starter spells stay isolated")

	var exported_dict: Dictionary = starter.to_dictionary()
	exported_dict["currency"] = 1234
	var exported_gear: Array = exported_dict.get("owned_gear_ids", [])
	exported_gear.append("mutated_wand")
	assert_eq(starter.currency, 0, "to_dictionary isolates scalar fields")
	assert_false(starter.owned_gear_ids.has("mutated_wand"), "to_dictionary isolates arrays")
	return true


func test_save_and_load_round_trip_preserves_all_fields() -> bool:
	var path: String = "user://test_save_round_trip.json"
	var writer := SaveManager.new(path)
	writer.delete_save()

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

	var loaded_payload: Dictionary = {}
	var on_loaded := func(profile_dict: Dictionary) -> void:
		loaded_payload.merge(profile_dict, true)
	GameEvents.save_loaded.connect(on_loaded)

	var reader := SaveManager.new(path)
	var restored: SaveProfile = reader.load_profile()
	GameEvents.save_loaded.disconnect(on_loaded)

	assert_eq(restored.version, 1, "restored schema version matches")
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
	writer.free()
	reader.free()
	return true


func test_missing_or_corrupt_save_recovers_to_starter_profile() -> bool:
	var missing_path: String = "user://test_save_missing.json"
	var mgr := SaveManager.new(missing_path)
	mgr.delete_save()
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
	var corrupt_path: String = "user://test_save_corrupt.json"
	for idx: int in range(corrupt_cases.size()):
		var raw_text: String = corrupt_cases[idx]
		var f: FileAccess = FileAccess.open(corrupt_path, FileAccess.WRITE)
		assert_not_null(f, "opened temp corrupt file case %d" % idx)
		if f != null:
			f.store_string(raw_text)
			f.close()
		var recovered: SaveProfile = mgr.load_profile(corrupt_path, false)
		assert_eq(recovered.version, 1, "corrupt case %d recovers version 1" % idx)
		assert_eq(recovered.currency, 0, "corrupt case %d recovers starter currency" % idx)
		assert_true(
			recovered.owned_gear_ids.has("wand_apprentice"),
			"corrupt case %d recovers starter gear" % idx,
		)

	var sanitise_path: String = "user://test_save_sanitise.json"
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
					"99": "wand_apprentice",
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
	assert_false(SaveManager.is_valid_user_path(""), "empty string path rejected")
	assert_false(SaveManager.is_valid_user_path("save_data.json"), "relative path rejected")
	assert_false(
		SaveManager.is_valid_user_path("user://save_data.txt"), "non-json extension rejected"
	)

	var mgr := SaveManager.new("user://test_save_unused.json")
	var starter: SaveProfile = SaveProfile.create_starter()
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

	var arc_blast := SpellResource.new()
	arc_blast.id = &"arc_blast"
	arc_blast.display_name = "Arc Blast"
	arc_blast.element = &"storm"
	arc_blast.base_damage = 35.0
	arc_blast.cooldown_sec = 1.1
	arc_blast.is_fused = true

	GameEvents.currency_changed.emit(175, 175)
	GameEvents.gear_equipped.emit(GearItemResource.GearSlot.WEAPON, storm_wand)
	GameEvents.spell_fused.emit(arc_blast, 50)
	GameEvents.stage_completed.emit(1, {"currency": 100})
	GameEvents.save_requested.emit()

	mgr.queue_free()
	await tree.process_frame

	var verifier := SaveManager.new(path)
	var reloaded: SaveProfile = verifier.load_profile("", false)
	assert_eq(reloaded.currency, 175, "currency_changed persisted via save_requested")
	assert_true(reloaded.owned_gear_ids.has("wand_storm"), "equipped gear added to owned list")
	assert_eq(
		reloaded.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_storm",
		"gear_equipped persisted in WEAPON slot",
	)
	assert_true(reloaded.unlocked_spell_ids.has("arc_blast"), "spell_fused persisted unlock")
	assert_eq(reloaded.highest_unlocked_stage, 2, "stage_completed unlocked stage 2")

	verifier.delete_save()
	verifier.free()
	return true
