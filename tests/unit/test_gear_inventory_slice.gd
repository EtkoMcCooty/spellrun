extends TestSuite

const GEAR_TRES_PATHS: Dictionary[StringName, String] = {
	&"wand_apprentice": "res://features/gear_inventory/data/wand_apprentice.tres",
	&"wand_storm": "res://features/gear_inventory/data/wand_storm.tres",
	&"robe_initiate": "res://features/gear_inventory/data/robe_initiate.tres",
	&"robe_astral": "res://features/gear_inventory/data/robe_astral.tres",
	&"hat_novice": "res://features/gear_inventory/data/hat_novice.tres",
	&"hat_archmage": "res://features/gear_inventory/data/hat_archmage.tres",
}


func _load_icon_sheet() -> Texture2D:
	return load("res://assets/sprites/gear_icons_sheet.png") as Texture2D


func _load_gear_tres(path: String) -> GearItemResource:
	return load(path) as GearItemResource


func _load_panel_scene() -> PackedScene:
	return load("res://features/gear_inventory/gear_inventory_panel.tscn") as PackedScene


func _load_player_scene() -> PackedScene:
	return load("res://features/player/player_mage.tscn") as PackedScene


func _make_custom_wand(gear_id: StringName, health_bonus: int = 5) -> GearItemResource:
	var item := GearItemResource.new()
	item.id = gear_id
	item.display_name = "Custom %s" % String(gear_id)
	item.slot = GearItemResource.GearSlot.WEAPON
	item.bonus_health = health_bonus
	item.bonus_spell_power = 4.0
	item.bonus_defence = 1.0
	item.cast_speed_multiplier = 1.0
	return item


func test_gear_tres_resources_and_icon_sheet_load() -> bool:
	var icon_sheet: Texture2D = _load_icon_sheet()
	assert_not_null(icon_sheet, "Blender gear_icons_sheet.png loads as Texture2D")
	if icon_sheet != null:
		assert_eq(icon_sheet.get_width(), 384, "gear_icons_sheet width is 384px (6x64)")
		assert_eq(icon_sheet.get_height(), 64, "gear_icons_sheet height is 64px")

	assert_eq(
		GearInventory.get_icon_frame(&""),
		GearInventory.INVALID_ICON_FRAME,
		"Empty gear_id returns INVALID_ICON_FRAME (-1)",
	)
	assert_eq(
		GearInventory.get_icon_frame(&"unknown_gear"),
		GearInventory.INVALID_ICON_FRAME,
		"Unknown gear_id returns INVALID_ICON_FRAME (-1)",
	)

	assert_eq(GearItemResource.parse_slot_key(0), 0, "parse_slot_key accepts int")
	assert_eq(GearItemResource.parse_slot_key(1.0), 1, "parse_slot_key accepts whole float")
	assert_eq(GearItemResource.parse_slot_key("2"), 2, "parse_slot_key accepts canonical string")
	assert_eq(GearItemResource.parse_slot_key(" 0 "), -1, "parse_slot_key rejects padded string")
	assert_eq(GearItemResource.parse_slot_key("+0"), -1, "parse_slot_key rejects +0 string")
	assert_eq(GearItemResource.parse_slot_key("00"), -1, "parse_slot_key rejects 00 string")
	assert_eq(GearItemResource.parse_slot_key(NAN), -1, "parse_slot_key rejects NaN")

	var padded := GearItemResource.new()
	padded.id = &" wand_bad "
	padded.display_name = "Bad Wand"
	assert_false(padded.is_valid(), "GearItemResource rejects leading/trailing ID whitespace")

	var expected_slots: Dictionary[StringName, int] = {
		&"wand_apprentice": int(GearItemResource.GearSlot.WEAPON),
		&"wand_storm": int(GearItemResource.GearSlot.WEAPON),
		&"robe_initiate": int(GearItemResource.GearSlot.ROBE),
		&"robe_astral": int(GearItemResource.GearSlot.ROBE),
		&"hat_novice": int(GearItemResource.GearSlot.HAT),
		&"hat_archmage": int(GearItemResource.GearSlot.HAT),
	}

	for gear_id: StringName in GEAR_TRES_PATHS:
		var path: String = GEAR_TRES_PATHS[gear_id]
		var res: GearItemResource = _load_gear_tres(path)
		assert_not_null(res, "Gear .tres loads cleanly: %s" % path)
		if res == null:
			continue
		assert_true(res.is_valid(), "Gear .tres passes is_valid(): %s" % gear_id)
		assert_eq(res.id, gear_id, "Gear .tres id matches key: %s" % gear_id)
		assert_eq(int(res.slot), expected_slots[gear_id], "Gear .tres slot matches: %s" % gear_id)

		var clone: GearItemResource = res.clone_deep()
		assert_not_null(clone, "clone_deep returns valid GearItemResource")
		if clone != null:
			var original_power: float = res.bonus_spell_power
			clone.bonus_spell_power += 99.0
			assert_approx(
				res.bonus_spell_power,
				original_power,
				0.001,
				"Mutating clone_deep does not alter loaded .tres template",
			)
	return true


func test_gear_inventory_catalogue_ownership_and_stat_derivation() -> bool:
	var bare_inv := GearInventory.create_with_defaults(false)
	assert_true(bare_inv.get_owned_ids().is_empty(), "create_with_defaults(false) owns nothing")
	var base_stats: MageStats = bare_inv.get_current_stats()
	assert_eq(base_stats.max_health, 100, "Empty loadout max_health equals base 100")
	assert_approx(base_stats.spell_power, 10.0, 0.001, "Empty loadout spell_power equals 10.0")
	assert_approx(base_stats.defence, 0.0, 0.001, "Empty loadout defence equals 0.0")
	assert_approx(base_stats.cast_speed_multiplier, 1.0, 0.001, "Empty cast speed equals 1.0")

	assert_false(bare_inv.register_item(null), "register_item(null) rejected")
	assert_false(
		bare_inv.register_item(GearItemResource.new()),
		"register_item rejects empty invalid resource",
	)
	assert_true(
		bare_inv.get_owned_items_for_slot(99).is_empty(),
		"Invalid slot 99 returns empty owned item array",
	)

	var custom: GearItemResource = _make_custom_wand(&"wand_test_slot_shift", 20)
	assert_true(bare_inv.register_item(custom), "Custom gear registers cleanly")
	custom.bonus_health = 999
	assert_eq(
		bare_inv.get_item(&"wand_test_slot_shift").bonus_health,
		20,
		"register_item clones input to isolate caller mutations",
	)
	bare_inv.unlock_item(&"wand_test_slot_shift")
	bare_inv.equip_item(&"wand_test_slot_shift")
	var re_slot: GearItemResource = _make_custom_wand(&"wand_test_slot_shift", 25)
	re_slot.slot = GearItemResource.GearSlot.HAT
	bare_inv.register_item(re_slot)
	assert_null(
		bare_inv.get_equipped_item(GearItemResource.GearSlot.WEAPON),
		"Re-registering equipped ID under new slot evicts stale WEAPON entry",
	)

	var inv := GearInventory.create_with_defaults(true)
	assert_eq(inv.get_all_catalogue_items().size(), 6, "Catalogue registers all 6 gear items")
	assert_eq(inv.get_owned_ids().size(), 3, "Starter loadout owns 3 items")
	assert_true(inv.is_owned(&"wand_apprentice"), "Starter owns wand_apprentice")
	assert_true(inv.is_owned(&"robe_initiate"), "Starter owns robe_initiate")
	assert_true(inv.is_owned(&"hat_novice"), "Starter owns hat_novice")
	assert_false(inv.is_owned(&"wand_storm"), "Starter does not own wand_storm initially")

	var starter_stats: MageStats = inv.get_current_stats()
	assert_eq(starter_stats.max_health, 135, "Starter max_health sums to 135")
	assert_approx(starter_stats.spell_power, 18.0, 0.001, "Starter spell_power sums to 18.0")
	assert_approx(starter_stats.defence, 6.0, 0.001, "Starter defence sums to 6.0")
	assert_approx(starter_stats.cast_speed_multiplier, 1.05, 0.001, "Starter cast speed is 1.05")

	# Unowned and unknown items cannot be equipped.
	assert_false(inv.equip_item(&"wand_storm"), "Unowned item cannot be equipped")
	assert_false(inv.equip_item(&"nonexistent_gear"), "Unknown item cannot be equipped")
	assert_eq(
		inv.get_equipped_item(GearItemResource.GearSlot.WEAPON).id,
		&"wand_apprentice",
		"Failed equip preserves existing weapon",
	)

	# Unlock upgrades and verify preview + stat deltas before equipping.
	assert_true(inv.unlock_item(&"wand_storm"), "Unlock wand_storm succeeds")
	assert_true(inv.unlock_item(&"robe_astral"), "Unlock robe_astral succeeds")
	assert_true(inv.unlock_item(&"hat_archmage"), "Unlock hat_archmage succeeds")
	assert_false(inv.unlock_item(&"nonexistent_gear"), "Unlocking unknown item returns false")

	var preview_storm: MageStats = inv.preview_stats_with_item(&"wand_storm")
	assert_eq(preview_storm.max_health, 145, "preview_stats_with_item computes +10 HP")
	assert_approx(preview_storm.spell_power, 31.0, 0.001, "preview_stats_with_item computes 31 SP")

	var deltas: Dictionary[StringName, float] = inv.compute_stat_deltas_for_item(&"wand_storm")
	assert_approx(deltas.get(&"max_health", 0.0), 10.0, 0.001, "wand_storm delta health +10")
	assert_approx(deltas.get(&"spell_power", 0.0), 13.0, 0.001, "wand_storm delta SP +13")
	assert_approx(deltas.get(&"defence", 0.0), 2.0, 0.001, "wand_storm delta defence +2")
	assert_approx(
		deltas.get(&"cast_speed_multiplier", 0.0),
		0.15,
		0.001,
		"wand_storm delta cast_speed +0.15",
	)

	assert_true(inv.equip_item(&"wand_storm"), "Equip wand_storm succeeds")
	var downgrade_deltas: Dictionary[StringName, float] = inv.compute_stat_deltas_for_item(
		&"wand_apprentice"
	)
	assert_approx(
		downgrade_deltas.get(&"max_health", 0.0), -10.0, 0.001, "Downgrade delta health -10"
	)
	assert_approx(
		downgrade_deltas.get(&"spell_power", 0.0), -13.0, 0.001, "Downgrade delta spell_power -13"
	)

	assert_true(inv.equip_item(&"robe_astral"), "Equip robe_astral succeeds")
	assert_true(inv.equip_item(&"hat_archmage"), "Equip hat_archmage succeeds")

	var upgraded_stats: MageStats = inv.get_current_stats()
	assert_eq(upgraded_stats.max_health, 205, "Upgraded max_health sums to 205")
	assert_approx(upgraded_stats.spell_power, 50.0, 0.001, "Upgraded spell_power sums to 50.0")
	assert_approx(upgraded_stats.defence, 18.0, 0.001, "Upgraded defence sums to 18.0")
	assert_approx(upgraded_stats.cast_speed_multiplier, 1.50, 0.001, "Upgraded speed is 1.50")

	var preview_unequip: MageStats = inv.preview_stats_with_unequip(
		GearItemResource.GearSlot.WEAPON
	)
	assert_eq(preview_unequip.max_health, 195, "preview_stats_with_unequip computes 195 HP")
	var unequip_deltas: Dictionary[StringName, float] = inv.compute_stat_deltas_for_unequip(
		GearItemResource.GearSlot.WEAPON
	)
	assert_approx(unequip_deltas.get(&"max_health", 0.0), -10.0, 0.001, "Unequip delta HP -10")
	assert_approx(unequip_deltas.get(&"spell_power", 0.0), -18.0, 0.001, "Unequip delta SP -18")
	assert_true(inv.unequip_slot(GearItemResource.GearSlot.WEAPON), "Unequipping weapon succeeds")
	assert_null(
		inv.get_equipped_item(GearItemResource.GearSlot.WEAPON),
		"Weapon slot becomes null after unequip",
	)
	assert_false(
		inv.unequip_slot(GearItemResource.GearSlot.WEAPON),
		"Unequipping already empty slot returns false",
	)

	# Verify getter clone_deep isolation across all getter methods.
	var catalogue_items: Array[GearItemResource] = inv.get_all_catalogue_items()
	catalogue_items[0].bonus_health = 9999
	var fetched: GearItemResource = inv.get_item(&"robe_astral")
	var equipped_robe: GearItemResource = inv.get_equipped_item(GearItemResource.GearSlot.ROBE)
	var slot_robes: Array[GearItemResource] = inv.get_owned_items_for_slot(
		GearItemResource.GearSlot.ROBE
	)
	slot_robes[0].bonus_spell_power = 9999.0
	var fetched_stats: MageStats = inv.get_current_stats()
	fetched.bonus_health = 9999
	equipped_robe.bonus_defence = 9999.0
	fetched_stats.max_health = 9999
	assert_eq(inv.get_item(&"robe_astral").bonus_health, 60, "get_item isolates internal catalogue")
	assert_approx(
		inv.get_equipped_item(GearItemResource.GearSlot.ROBE).bonus_defence,
		10.0,
		0.001,
		"get_equipped_item isolates internal loadout",
	)
	assert_eq(inv.get_current_stats().max_health, 195, "get_current_stats returns fresh MageStats")

	# Verify apply_save_dictionary handles slot mismatches, unowned equips, floats & schema versions.
	(
		inv
		. apply_save_dictionary(
			{
				"version": 1,
				"owned_gear_ids": ["wand_apprentice", "wand_storm", "fake_id"],
				"equipped_gear_by_slot":
				{
					0.0: "wand_storm",
					"0": "wand_apprentice",
					"1": "wand_storm",
					"2": "hat_novice",
					-1: "wand_apprentice",
					" 1 ": "robe_initiate",
				},
			}
		)
	)
	assert_true(inv.is_owned(&"wand_storm"), "apply_save_dictionary keeps valid owned item")
	assert_false(inv.is_owned(&"fake_id"), "apply_save_dictionary ignores unknown item")
	assert_eq(
		inv.get_equipped_item(GearItemResource.GearSlot.WEAPON).id,
		&"wand_storm",
		"apply_save_dictionary accepts float key and ignores duplicate string key override",
	)
	assert_null(
		inv.get_equipped_item(GearItemResource.GearSlot.ROBE),
		"apply_save_dictionary rejects slot-mismatched wand_storm in ROBE slot",
	)
	assert_null(
		inv.get_equipped_item(GearItemResource.GearSlot.HAT),
		"apply_save_dictionary rejects unowned hat_novice in HAT slot",
	)

	inv.apply_save_dictionary({"version": 99, "owned_gear_ids": ["wand_storm"]})
	assert_true(
		inv.is_owned(&"wand_apprentice") and not inv.is_owned(&"wand_storm"),
		"Unsupported schema version restores starter loadout safely",
	)

	inv.apply_save_dictionary({"owned_gear_ids": [], "equipped_gear_by_slot": "corrupt"})
	assert_true(
		inv.is_owned(&"wand_apprentice") and inv.is_owned(&"hat_novice"),
		"Empty/corrupt save dict falls back safely to starter ownership",
	)
	return true


func test_gear_inventory_panel_responsive_layout_and_delta_preview() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var panel_scene: PackedScene = _load_panel_scene()
	assert_not_null(panel_scene, "gear_inventory_panel.tscn loads cleanly")
	if panel_scene == null:
		return true

	# Multi-aspect responsive containment check with 10+ overflow items in ScrollContainer.
	var sizes: Array[Vector2i] = [
		Vector2i(1280, 720),
		Vector2i(1536, 720),
		Vector2i(1280, 960),
	]
	for vp_size: Vector2i in sizes:
		var vp := SubViewport.new()
		vp.size = vp_size
		tree.root.add_child(vp)
		var panel: GearInventoryPanel = panel_scene.instantiate() as GearInventoryPanel
		vp.add_child(panel)
		await tree.process_frame
		for idx: int in range(10):
			var extra_id := StringName("extra_wand_%d" % idx)
			panel.inventory.register_item(_make_custom_wand(extra_id, idx + 1))
			panel.inventory.unlock_item(extra_id)
		panel.refresh_ui()
		await tree.process_frame
		await tree.process_frame

		var safe_margin: Control = panel.get_node("SafeMargin") as Control
		var screen_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		assert_true(
			screen_rect.encloses(safe_margin.get_global_rect()),
			"SafeMargin fits inside %s with 10+ items" % vp_size,
		)
		var scroll_box: ScrollContainer = (
			panel.get_node("SafeMargin/MainLayout/ContentColumns/ItemsColumn/ItemListScroll")
			as ScrollContainer
		)
		assert_true(
			screen_rect.encloses(scroll_box.get_global_rect()),
			"ItemListScroll fits inside %s with 10+ items" % vp_size,
		)
		for node: Node in panel.find_children("*", "Control", true, false):
			var ctrl: Control = node as Control
			if not ctrl.is_visible_in_tree():
				continue
			if ctrl == panel.item_list_container or panel.item_list_container.is_ancestor_of(ctrl):
				if ctrl is Button:
					assert_true(
						ctrl.size.x >= 48.0 and ctrl.size.y >= 48.0,
						"Candidate button %s meets 48dp touch size" % ctrl.name,
					)
				continue
			assert_true(
				screen_rect.encloses(ctrl.get_global_rect()),
				"GearInventoryPanel control %s fits inside %s" % [ctrl.name, vp_size],
			)
		vp.queue_free()
		await tree.process_frame

	# Multi-instance AtlasTexture isolation & empty slot preview visibility.
	var panel_a: GearInventoryPanel = panel_scene.instantiate() as GearInventoryPanel
	var panel_b: GearInventoryPanel = panel_scene.instantiate() as GearInventoryPanel
	tree.root.add_child(panel_a)
	tree.root.add_child(panel_b)
	await tree.process_frame

	var robe_btn: Button = panel_a.robe_slot_button
	var hat_btn: Button = panel_a.hat_slot_button
	var icon_a: TextureRect = panel_a.gear_icon_rect
	var icon_b: TextureRect = panel_b.gear_icon_rect
	var delta_label: Label = panel_a.delta_preview_label

	assert_true(icon_a.texture is AtlasTexture, "GearIconRect uses AtlasTexture")
	var atlas_a: AtlasTexture = icon_a.texture as AtlasTexture
	var atlas_b: AtlasTexture = icon_b.texture as AtlasTexture
	assert_eq(
		atlas_a.atlas.resource_path,
		"res://assets/sprites/gear_icons_sheet.png",
		"GearIconRect binds Blender gear_icons_sheet.png",
	)
	assert_ne(atlas_a, atlas_b, "resource_local_to_scene isolates AtlasTexture across instances")

	robe_btn.pressed.emit()
	assert_eq(
		panel_a.selected_slot,
		int(GearItemResource.GearSlot.ROBE),
		"RobeSlotButton switches selected_slot to ROBE",
	)
	assert_approx(atlas_a.region.position.x, 128.0, 0.01, "Robe slot sets frame 2 (x=128)")
	assert_approx(
		atlas_b.region.position.x,
		0.0,
		0.01,
		"Updating panel A does not mutate panel B AtlasTexture region",
	)

	hat_btn.pressed.emit()
	assert_eq(
		panel_a.selected_slot,
		int(GearItemResource.GearSlot.HAT),
		"HatSlotButton switches selected_slot to HAT",
	)
	assert_approx(atlas_a.region.position.x, 256.0, 0.01, "Hat slot sets frame 4 (x=256)")

	# Clicking dynamic candidate button, select_candidate guards, cross-slot unequip & focus.
	panel_a.unlock_item(&"wand_storm")
	panel_a.select_slot(int(GearItemResource.GearSlot.WEAPON))
	var apprentice_btn: Button = (
		panel_a.item_list_container.get_node_or_null("ItemBtn_wand_apprentice") as Button
	)
	assert_not_null(apprentice_btn, "ItemListContainer builds dynamic ItemBtn_wand_apprentice")
	assert_true(
		panel_a.equip_selected_button.disabled,
		"EquipSelectedButton disabled when currently equipped wand_apprentice is selected",
	)
	var storm_btn: Button = (
		panel_a.item_list_container.get_node_or_null("ItemBtn_wand_storm") as Button
	)
	assert_not_null(storm_btn, "ItemListContainer builds dynamic ItemBtn_wand_storm")
	if storm_btn != null:
		storm_btn.grab_focus()
		storm_btn.pressed.emit()
	assert_eq(panel_a.selected_candidate_id, &"wand_storm", "Dynamic button selects wand_storm")
	assert_false(
		panel_a.equip_selected_button.disabled,
		"EquipSelectedButton enables for owned unequipped wand_storm",
	)
	assert_approx(atlas_a.region.position.x, 64.0, 0.01, "Selecting wand_storm previews frame 1")
	assert_true(
		delta_label.text.contains("+10") and delta_label.text.contains("+13"),
		"DeltaPreviewLabel displays positive HP (+10) and SP (+13) deltas",
	)

	var vp_focus: Control = panel_a.get_viewport().gui_get_focus_owner()
	assert_true(
		vp_focus != null and panel_a.item_list_container.is_ancestor_of(vp_focus),
		"Rebuilding candidate list preserves focus inside ItemListContainer",
	)

	# Cross-slot unequip keeps active WEAPON slot and selected candidate coherent.
	assert_true(
		panel_a.unequip_slot(int(GearItemResource.GearSlot.ROBE)),
		"Cross-slot unequip(ROBE) succeeds",
	)
	assert_eq(
		panel_a.selected_slot,
		int(GearItemResource.GearSlot.WEAPON),
		"Cross-slot unequip keeps active slot WEAPON",
	)
	assert_eq(
		panel_a.selected_candidate_id,
		&"wand_storm",
		"Cross-slot unequip preserves selected_candidate_id",
	)

	# Unknown select_candidate is rejected; unequipped empty inventory hides GearIconRect.
	panel_a.select_candidate(&"nonexistent_wand")
	assert_eq(panel_a.selected_candidate_id, &"wand_storm", "Unknown candidate ID is ignored")

	var empty_inv := GearInventory.create_with_defaults(false)
	panel_a.set_inventory(empty_inv)
	assert_false(icon_a.visible, "Empty slot with zero owned items hides GearIconRect")
	assert_true(
		panel_a.unequip_slot_button.disabled,
		"UnequipSlotButton disabled when active slot is empty",
	)

	# Verify Android safe-area inset scaling & delta formatting normalisation.
	panel_a.apply_safe_area_margins(
		Vector2i(1600, 720), Rect2i(120, 0, 2160, 1080), Vector2i(2400, 1080)
	)
	assert_eq(panel_a.safe_margin.get_theme_constant("margin_left"), 80, "Scaled safe left=80")
	assert_eq(panel_a.safe_margin.get_theme_constant("margin_right"), 80, "Scaled safe right=80")

	var edge_text: String = GearInventoryPanel.format_stat_deltas(
		{&"max_health": NAN, &"spell_power": -0.0, &"defence": INF, &"cast_speed_multiplier": -0.0}
	)
	assert_false(
		edge_text.contains("-0.0") or edge_text.to_lower().contains("nan"),
		"format_stat_deltas normalises -0.0 and non-finite inputs cleanly",
	)
	var neg_text: String = GearInventoryPanel.format_stat_deltas(
		{
			&"max_health": -10.0,
			&"spell_power": -5.0,
			&"defence": 0.0,
			&"cast_speed_multiplier": -0.1
		}
	)
	assert_true(
		neg_text.contains("-10") and neg_text.contains("-5"),
		"format_stat_deltas formats negative deltas accurately",
	)

	panel_a.queue_free()
	panel_b.queue_free()
	await tree.process_frame
	return true


func test_gear_inventory_panel_events_and_signal_lifecycle() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var panel_scene: PackedScene = _load_panel_scene()
	var player_scene: PackedScene = _load_player_scene()
	assert_not_null(panel_scene, "gear_inventory_panel.tscn loads for event test")
	assert_not_null(player_scene, "player_mage.tscn loads for stats sync verification")
	if panel_scene == null or player_scene == null:
		return true

	var bus: Node = tree.root.get_node_or_null("GameEvents")
	assert_not_null(bus, "GameEvents autoload present for gear inventory integration")
	if bus == null:
		return true

	var save_path: String = "user://test_gear_slice_save.json"
	var save_mgr := SaveManager.new(save_path)
	save_mgr.delete_save()
	tree.root.add_child(save_mgr)
	assert_eq(
		save_mgr.save_profile(SaveProfile.create_starter()),
		OK,
		"SaveManager persists initial starter profile cleanly",
	)

	var player: PlayerMage = player_scene.instantiate() as PlayerMage
	tree.root.add_child(player)

	var vp: Viewport = tree.root
	var base_vp_size_conns: int = vp.size_changed.get_connections().size()
	var base_save_loaded_conns: int = Signal(bus, &"save_loaded").get_connections().size()
	var base_stage_completed_conns: int = Signal(bus, &"stage_completed").get_connections().size()

	var panel: GearInventoryPanel = panel_scene.instantiate() as GearInventoryPanel
	tree.root.add_child(panel)
	await tree.process_frame
	var in_tree_vp_size_conns: int = vp.size_changed.get_connections().size()

	# Unlock wand_storm via GameEvents.stage_completed reward.
	Signal(bus, &"stage_completed").emit(1, {"currency": 50, "gear_ids": ["wand_storm"]})
	assert_true(
		panel.inventory.is_owned(&"wand_storm"),
		"stage_completed reward unlocks wand_storm in GearInventoryPanel",
	)

	# Verify UI refreshes BEFORE signals fire and GameEvents updates PlayerMage + SaveManager.
	var equipped_events: Array[int] = [0]
	var stats_events: Array[int] = [0]
	var sync_health_on_emit: Array[String] = [""]
	var on_equipped := func(_slot: int, _item: GearItemResource) -> void: equipped_events[0] += 1
	var on_stats := func(_stats: MageStats) -> void: stats_events[0] += 1
	var on_loadout := func(_slot: int, _item: GearItemResource, _stats: MageStats) -> void:
		sync_health_on_emit[0] = panel.health_stat_label.text
	Signal(bus, &"gear_equipped").connect(on_equipped)
	Signal(bus, &"stats_recalculated").connect(on_stats)
	panel.loadout_changed.connect(on_loadout)

	panel.select_slot(int(GearItemResource.GearSlot.WEAPON))
	panel.select_candidate(&"wand_storm")
	panel.equip_selected_button.pressed.emit()

	assert_eq(equipped_events[0], 1, "EquipSelectedButton emits GameEvents.gear_equipped")
	assert_eq(stats_events[0], 1, "EquipSelectedButton emits GameEvents.stats_recalculated")
	assert_eq(
		sync_health_on_emit[0],
		"Health: 145",
		"HealthStatLabel updates before loadout_changed emits",
	)
	assert_eq(player.current_stats.max_health, 145, "PlayerMage syncs max_health to 145")
	assert_approx(player.current_stats.spell_power, 31.0, 0.001, "PlayerMage syncs SP to 31.0")

	var reload_verifier := SaveManager.new(save_path)
	var disk_profile: SaveProfile = reload_verifier.load_profile("", false)
	reload_verifier.free()
	assert_eq(
		disk_profile.equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_storm",
		"Auto-saved profile on disk records wand_storm in WEAPON slot",
	)

	panel.unequip_slot_button.pressed.emit()
	assert_eq(equipped_events[0], 2, "UnequipSlotButton emits GameEvents.gear_equipped")
	assert_eq(stats_events[0], 2, "UnequipSlotButton emits GameEvents.stats_recalculated")
	assert_false(
		save_mgr.get_profile().equipped_gear_by_slot.has(int(GearItemResource.GearSlot.WEAPON)),
		"SaveManager erases WEAPON slot on unequip",
	)

	if panel.loadout_changed.is_connected(on_loadout):
		panel.loadout_changed.disconnect(on_loadout)
	if Signal(bus, &"gear_equipped").is_connected(on_equipped):
		Signal(bus, &"gear_equipped").disconnect(on_equipped)
	if Signal(bus, &"stats_recalculated").is_connected(on_stats):
		Signal(bus, &"stats_recalculated").disconnect(on_stats)

	(
		Signal(bus, &"save_loaded")
		. emit(
			{
				"owned_gear_ids": ["wand_apprentice", "wand_storm", "robe_initiate", "hat_novice"],
				"equipped_gear_by_slot":
				{"0": "wand_apprentice", "1": "robe_initiate", "2": "hat_novice"},
			}
		)
	)
	assert_eq(
		panel.inventory.get_equipped_item(GearItemResource.GearSlot.WEAPON).id,
		&"wand_apprentice",
		"save_loaded hydrates panel equipped WEAPON slot",
	)
	assert_eq(player.current_stats.max_health, 135, "save_loaded broadcasts recalculated stats")

	# Verify _exit_tree disconnects button signals, viewport listener, and GameEvents cleanly.
	tree.root.remove_child(panel)
	await tree.process_frame
	assert_eq(
		panel.weapon_slot_button.pressed.get_connections().size(),
		0,
		"_exit_tree disconnects WeaponSlotButton",
	)
	assert_eq(
		panel.robe_slot_button.pressed.get_connections().size(),
		0,
		"_exit_tree disconnects RobeSlotButton",
	)
	assert_eq(
		panel.hat_slot_button.pressed.get_connections().size(),
		0,
		"_exit_tree disconnects HatSlotButton",
	)
	assert_eq(
		panel.unequip_slot_button.pressed.get_connections().size(),
		0,
		"_exit_tree disconnects UnequipSlotButton",
	)
	assert_eq(
		panel.equip_selected_button.pressed.get_connections().size(),
		0,
		"_exit_tree disconnects EquipSelectedButton",
	)
	assert_eq(
		vp.size_changed.get_connections().size(),
		base_vp_size_conns,
		"_exit_tree disconnects viewport.size_changed",
	)
	assert_false(
		vp.size_changed.is_connected(Callable(panel, &"_sync_display_safe_area")),
		"_exit_tree disconnects panel safe-area viewport listener",
	)
	assert_eq(
		Signal(bus, &"save_loaded").get_connections().size(),
		base_save_loaded_conns,
		"_exit_tree disconnects GameEvents.save_loaded",
	)
	assert_eq(
		Signal(bus, &"stage_completed").get_connections().size(),
		base_stage_completed_conns,
		"_exit_tree disconnects GameEvents.stage_completed",
	)

	tree.root.add_child(panel)
	await tree.process_frame
	assert_eq(
		panel.weapon_slot_button.pressed.get_connections().size(),
		1,
		"_enter_tree restores WeaponSlotButton once",
	)
	assert_eq(
		panel.equip_selected_button.pressed.get_connections().size(),
		1,
		"_enter_tree restores EquipSelectedButton once",
	)
	assert_eq(
		vp.size_changed.get_connections().size(),
		in_tree_vp_size_conns,
		"_enter_tree restores single viewport.size_changed count without leaks",
	)
	assert_true(
		vp.size_changed.is_connected(Callable(panel, &"_sync_display_safe_area")),
		"_enter_tree restores panel safe-area viewport listener",
	)
	assert_eq(
		Signal(bus, &"save_loaded").get_connections().size(),
		base_save_loaded_conns + 1,
		"_enter_tree restores single save_loaded connection",
	)

	panel.queue_free()
	player.queue_free()
	save_mgr.delete_save()
	save_mgr.queue_free()
	await tree.process_frame
	return true
