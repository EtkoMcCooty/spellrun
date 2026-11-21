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


func test_gear_tres_resources_and_icon_sheet_load() -> bool:
	var icon_sheet: Texture2D = _load_icon_sheet()
	assert_not_null(icon_sheet, "Blender gear_icons_sheet.png loads as Texture2D")
	if icon_sheet != null:
		assert_eq(icon_sheet.get_width(), 384, "gear_icons_sheet width is 384px (6x64)")
		assert_eq(icon_sheet.get_height(), 64, "gear_icons_sheet height is 64px")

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

		# Verify clone_deep isolation protects shared .tres templates.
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
	var inv := GearInventory.create_with_defaults(true)
	assert_not_null(inv, "GearInventory.create_with_defaults returns instance")
	assert_eq(inv.get_all_catalogue_items().size(), 6, "Catalogue registers all 6 gear items")

	# Verify starter ownership and starter equipped loadout stats.
	assert_true(inv.is_owned(&"wand_apprentice"), "Starter owns wand_apprentice")
	assert_true(inv.is_owned(&"robe_initiate"), "Starter owns robe_initiate")
	assert_true(inv.is_owned(&"hat_novice"), "Starter owns hat_novice")
	assert_false(inv.is_owned(&"wand_storm"), "Starter does not own wand_storm initially")

	var starter_stats: MageStats = inv.get_current_stats()
	assert_eq(starter_stats.max_health, 135, "Starter max_health sums to 135")
	assert_approx(starter_stats.spell_power, 18.0, 0.001, "Starter spell_power sums to 18.0")
	assert_approx(starter_stats.defence, 6.0, 0.001, "Starter defence sums to 6.0")
	assert_approx(
		starter_stats.cast_speed_multiplier,
		1.05,
		0.001,
		"Starter cast_speed_multiplier sums to 1.05",
	)

	# Unowned and unknown items cannot be equipped.
	assert_false(inv.equip_item(&"wand_storm"), "Unowned item cannot be equipped")
	assert_false(inv.equip_item(&"nonexistent_gear"), "Unknown item cannot be equipped")
	assert_eq(
		inv.get_equipped_item(GearItemResource.GearSlot.WEAPON).id,
		&"wand_apprentice",
		"Failed equip preserves existing weapon",
	)

	# Unlock upgrades and verify stat delta computation before equipping.
	assert_true(inv.unlock_item(&"wand_storm"), "Unlock wand_storm succeeds")
	assert_true(inv.unlock_item(&"robe_astral"), "Unlock robe_astral succeeds")
	assert_true(inv.unlock_item(&"hat_archmage"), "Unlock hat_archmage succeeds")
	assert_false(inv.unlock_item(&"nonexistent_gear"), "Unlocking unknown item returns false")

	var deltas: Dictionary[StringName, float] = inv.compute_stat_deltas_for_item(&"wand_storm")
	assert_approx(deltas.get(&"max_health", 0.0), 10.0, 0.001, "wand_storm delta health +10")
	assert_approx(deltas.get(&"spell_power", 0.0), 13.0, 0.001, "wand_storm delta spell_power +13")
	assert_approx(deltas.get(&"defence", 0.0), 2.0, 0.001, "wand_storm delta defence +2")
	assert_approx(
		deltas.get(&"cast_speed_multiplier", 0.0),
		0.15,
		0.001,
		"wand_storm delta cast_speed +0.15",
	)

	# Equip full upgraded gear set and verify derived MageStats totals.
	assert_true(inv.equip_item(&"wand_storm"), "Equip wand_storm succeeds")
	assert_true(inv.equip_item(&"robe_astral"), "Equip robe_astral succeeds")
	assert_true(inv.equip_item(&"hat_archmage"), "Equip hat_archmage succeeds")

	var upgraded_stats: MageStats = inv.get_current_stats()
	assert_eq(upgraded_stats.max_health, 205, "Upgraded max_health sums to 205")
	assert_approx(upgraded_stats.spell_power, 50.0, 0.001, "Upgraded spell_power sums to 50.0")
	assert_approx(upgraded_stats.defence, 18.0, 0.001, "Upgraded defence sums to 18.0")
	assert_approx(
		upgraded_stats.cast_speed_multiplier,
		1.50,
		0.001,
		"Upgraded cast_speed_multiplier sums to 1.50",
	)

	# Verify unequip delta preview & actual unequip.
	var unequip_deltas: Dictionary[StringName, float] = inv.compute_stat_deltas_for_unequip(
		GearItemResource.GearSlot.WEAPON
	)
	assert_approx(
		unequip_deltas.get(&"max_health", 0.0), -10.0, 0.001, "Unequipping wand_storm loses 10 HP"
	)
	assert_approx(
		unequip_deltas.get(&"spell_power", 0.0),
		-18.0,
		0.001,
		"Unequipping wand_storm loses 18 SP",
	)
	assert_true(inv.unequip_slot(GearItemResource.GearSlot.WEAPON), "Unequipping weapon succeeds")
	assert_null(
		inv.get_equipped_item(GearItemResource.GearSlot.WEAPON),
		"Weapon slot becomes null after unequip",
	)
	assert_false(
		inv.unequip_slot(GearItemResource.GearSlot.WEAPON),
		"Unequipping already empty slot returns false",
	)

	# Verify getter clone_deep isolation.
	var fetched: GearItemResource = inv.get_item(&"robe_astral")
	var equipped_robe: GearItemResource = inv.get_equipped_item(GearItemResource.GearSlot.ROBE)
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

	# Verify apply_save_dictionary handles both valid data and corrupt/unknown IDs cleanly.
	(
		inv
		. apply_save_dictionary(
			{
				"owned_gear_ids": ["wand_apprentice", "wand_storm", "fake_id"],
				"equipped_gear_by_slot": {"0": "wand_storm", "1": "unknown_robe"},
			}
		)
	)
	assert_true(inv.is_owned(&"wand_storm"), "apply_save_dictionary keeps valid owned item")
	assert_false(inv.is_owned(&"fake_id"), "apply_save_dictionary ignores unknown item")
	assert_eq(
		inv.get_equipped_item(GearItemResource.GearSlot.WEAPON).id,
		&"wand_storm",
		"apply_save_dictionary restores equipped string-keyed slot",
	)
	assert_null(
		inv.get_equipped_item(GearItemResource.GearSlot.ROBE),
		"apply_save_dictionary ignores unknown equipped item",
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

	# Multi-aspect responsive containment check (16:9, ultrawide, 4:3)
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
		await tree.process_frame

		var safe_margin: Control = panel.get_node("SafeMargin") as Control
		var screen_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		assert_true(
			screen_rect.encloses(safe_margin.get_global_rect()),
			"SafeMargin fits inside %s" % vp_size,
		)
		for node: Node in panel.find_children("*", "Control", true, false):
			var ctrl: Control = node as Control
			if ctrl.is_visible_in_tree():
				assert_true(
					screen_rect.encloses(ctrl.get_global_rect()),
					"GearInventoryPanel control %s fits inside %s" % [ctrl.name, vp_size],
				)
		vp.queue_free()
		await tree.process_frame

	# Interactive slot switching, icon AtlasTexture region updates, and DeltaPreviewLabel formatting
	var live_panel: GearInventoryPanel = panel_scene.instantiate() as GearInventoryPanel
	tree.root.add_child(live_panel)
	await tree.process_frame

	var robe_btn: Button = (
		live_panel.get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/RobeSlotButton")
		as Button
	)
	var hat_btn: Button = (
		live_panel.get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/HatSlotButton")
		as Button
	)
	var icon_rect: TextureRect = (
		live_panel.get_node("SafeMargin/MainLayout/HeaderRow/GearIconRect") as TextureRect
	)
	var delta_label: Label = (
		live_panel.get_node("SafeMargin/MainLayout/ContentColumns/StatsColumn/DeltaPreviewLabel")
		as Label
	)

	assert_true(icon_rect.texture is AtlasTexture, "GearIconRect uses AtlasTexture")
	var atlas: AtlasTexture = icon_rect.texture as AtlasTexture
	assert_eq(
		atlas.atlas.resource_path,
		"res://assets/sprites/gear_icons_sheet.png",
		"GearIconRect binds Blender gear_icons_sheet.png",
	)

	robe_btn.pressed.emit()
	assert_eq(
		live_panel.selected_slot,
		int(GearItemResource.GearSlot.ROBE),
		"RobeSlotButton switches selected_slot to ROBE",
	)
	assert_approx(atlas.region.position.x, 128.0, 0.01, "Robe slot updates AtlasTexture frame (2)")

	hat_btn.pressed.emit()
	assert_eq(
		live_panel.selected_slot,
		int(GearItemResource.GearSlot.HAT),
		"HatSlotButton switches selected_slot to HAT",
	)
	assert_approx(atlas.region.position.x, 256.0, 0.01, "Hat slot updates AtlasTexture frame (4)")

	live_panel.unlock_item(&"wand_storm")
	live_panel.select_slot(int(GearItemResource.GearSlot.WEAPON))
	live_panel.select_candidate(&"wand_storm")
	assert_approx(
		atlas.region.position.x, 64.0, 0.01, "Selecting wand_storm previews AtlasTexture frame (1)"
	)
	assert_true(
		delta_label.text.contains("+10") and delta_label.text.contains("+13"),
		"DeltaPreviewLabel displays positive HP (+10) and SP (+13) deltas for wand_storm",
	)

	var zero_text: String = GearInventoryPanel.format_stat_deltas(
		{&"max_health": 0.0, &"spell_power": 0.0, &"defence": 0.0, &"cast_speed_multiplier": 0.0}
	)
	var neg_text: String = GearInventoryPanel.format_stat_deltas(
		{
			&"max_health": -10.0,
			&"spell_power": -5.0,
			&"defence": 0.0,
			&"cast_speed_multiplier": -0.1
		}
	)
	assert_false(zero_text.is_empty(), "format_stat_deltas produces non-empty zero delta summary")
	assert_true(
		neg_text.contains("-10") and neg_text.contains("-5"),
		"format_stat_deltas formats negative deltas accurately",
	)

	live_panel.queue_free()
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
	tree.root.add_child(save_mgr)
	save_mgr.save_profile(SaveProfile.create_starter())

	var player: PlayerMage = player_scene.instantiate() as PlayerMage
	tree.root.add_child(player)

	var base_save_loaded_conns: int = Signal(bus, &"save_loaded").get_connections().size()
	var base_stage_completed_conns: int = Signal(bus, &"stage_completed").get_connections().size()

	var panel: GearInventoryPanel = panel_scene.instantiate() as GearInventoryPanel
	tree.root.add_child(panel)
	await tree.process_frame

	# Unlock wand_storm via GameEvents.stage_completed reward.
	Signal(bus, &"stage_completed").emit(1, {"currency": 50, "gear_ids": ["wand_storm"]})
	assert_true(
		panel.inventory.is_owned(&"wand_storm"),
		"stage_completed reward unlocks wand_storm in GearInventoryPanel",
	)

	# Listen for gear_equipped and stats_recalculated during UI equip press.
	var equipped_events: Array[int] = [0]
	var stats_events: Array[int] = [0]
	var on_equipped := func(_slot: int, _item: GearItemResource) -> void: equipped_events[0] += 1
	var on_stats := func(_stats: MageStats) -> void: stats_events[0] += 1
	Signal(bus, &"gear_equipped").connect(on_equipped)
	Signal(bus, &"stats_recalculated").connect(on_stats)

	panel.select_slot(int(GearItemResource.GearSlot.WEAPON))
	panel.select_candidate(&"wand_storm")
	var equip_btn: Button = (
		panel.get_node("SafeMargin/MainLayout/ContentColumns/ItemsColumn/EquipSelectedButton")
		as Button
	)
	equip_btn.pressed.emit()

	assert_eq(equipped_events[0], 1, "EquipSelectedButton emits GameEvents.gear_equipped")
	assert_eq(stats_events[0], 1, "EquipSelectedButton emits GameEvents.stats_recalculated")
	assert_eq(
		player.current_stats.max_health,
		145,
		"PlayerMage updates max_health to 145 via stats_recalculated",
	)
	assert_approx(
		player.current_stats.spell_power,
		31.0,
		0.001,
		"PlayerMage updates spell_power to 31.0 via stats_recalculated",
	)
	assert_eq(
		save_mgr.get_profile().equipped_gear_by_slot.get(int(GearItemResource.GearSlot.WEAPON), ""),
		"wand_storm",
		"SaveManager records equipped wand_storm in WEAPON slot",
	)

	# Test UnequipSlotButton emits gear_equipped(slot, null) and updated stats.
	var unequip_btn: Button = (
		panel.get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/UnequipSlotButton")
		as Button
	)
	unequip_btn.pressed.emit()
	assert_eq(equipped_events[0], 2, "UnequipSlotButton emits GameEvents.gear_equipped")
	assert_eq(stats_events[0], 2, "UnequipSlotButton emits GameEvents.stats_recalculated")
	assert_false(
		save_mgr.get_profile().equipped_gear_by_slot.has(int(GearItemResource.GearSlot.WEAPON)),
		"SaveManager erases WEAPON slot on unequip",
	)

	# Hydrate from GameEvents.save_loaded and verify updated stats broadcast.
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

	if Signal(bus, &"gear_equipped").is_connected(on_equipped):
		Signal(bus, &"gear_equipped").disconnect(on_equipped)
	if Signal(bus, &"stats_recalculated").is_connected(on_stats):
		Signal(bus, &"stats_recalculated").disconnect(on_stats)

	# Verify _exit_tree disconnects button signals and GameEvents listeners cleanly.
	var weapon_btn: Button = (
		panel.get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/WeaponSlotButton")
		as Button
	)
	var robe_btn: Button = (
		panel.get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/RobeSlotButton") as Button
	)
	var hat_btn: Button = (
		panel.get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/HatSlotButton") as Button
	)

	tree.root.remove_child(panel)
	await tree.process_frame
	assert_eq(
		weapon_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects WeaponSlotButton"
	)
	assert_eq(robe_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects RobeSlotButton")
	assert_eq(hat_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects HatSlotButton")
	assert_eq(
		unequip_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects UnequipSlotButton"
	)
	assert_eq(
		equip_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects EquipSelectedButton"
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

	# Verify reparenting via _enter_tree restores single connections cleanly.
	tree.root.add_child(panel)
	await tree.process_frame
	assert_eq(
		weapon_btn.pressed.get_connections().size(), 1, "_enter_tree restores WeaponSlotButton once"
	)
	assert_eq(
		equip_btn.pressed.get_connections().size(),
		1,
		"_enter_tree restores EquipSelectedButton once",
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
