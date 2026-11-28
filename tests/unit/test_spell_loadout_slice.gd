extends TestSuite

const SPELL_LOADOUT_SCENE_PATH: String = "res://features/combat_spells/spell_loadout_panel.tscn"
const SPELL_LOADOUT_SCRIPT_PATH: String = "res://features/combat_spells/spell_loadout_panel.gd"
const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const MAIN_SCENE_PATH: String = "res://main.tscn"
const TEST_SAVE_PATH: String = "user://test_spell_loadout_save.json"


func _cleanup_test_save() -> void:
	var bak_path: String = "%s.bak" % TEST_SAVE_PATH
	for candidate: String in [
		TEST_SAVE_PATH,
		"%s.tmp" % TEST_SAVE_PATH,
		bak_path,
		"%s.tmp" % bak_path,
	]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)


func _instantiate_panel(tree: SceneTree) -> Control:
	if not ResourceLoader.exists(SPELL_LOADOUT_SCENE_PATH):
		return null
	var packed: PackedScene = load(SPELL_LOADOUT_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var panel: Control = packed.instantiate() as Control
	if panel != null:
		tree.root.add_child(panel)
	return panel


func _make_profile_dict(
	unlocked: Array[String],
	equipped: Array[String],
) -> Dictionary:
	var profile := SaveProfile.create_starter()
	profile.unlocked_spell_ids = unlocked
	profile.equipped_spell_ids = equipped
	return profile.to_dictionary()


func test_spell_loadout_panel_scene_and_hydration() -> bool:
	assert_true(
		ResourceLoader.exists(SPELL_LOADOUT_SCENE_PATH),
		"SpellLoadoutPanel scene must exist at res://features/combat_spells/spell_loadout_panel.tscn",
	)
	assert_true(
		ResourceLoader.exists(SPELL_LOADOUT_SCRIPT_PATH),
		"SpellLoadoutPanel script must exist at res://features/combat_spells/spell_loadout_panel.gd",
	)
	if (
		not ResourceLoader.exists(SPELL_LOADOUT_SCENE_PATH)
		or not ResourceLoader.exists(SPELL_LOADOUT_SCRIPT_PATH)
	):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var panel: Control = _instantiate_panel(tree)
	assert_not_null(panel, "SpellLoadoutPanel scene must instantiate cleanly")
	if panel == null:
		return true
	await tree.process_frame

	var profile_dict: Dictionary = _make_profile_dict(
		["firebolt", "frost_shard", "arcane_nova", "steam_burst"],
		["firebolt", "frost_shard"],
	)
	panel.call(&"apply_save_dictionary", profile_dict)
	await tree.process_frame

	var book: SpellBook = panel.get(&"spell_book") as SpellBook
	assert_not_null(book, "SpellLoadoutPanel must expose spell_book")
	if book != null:
		var all_spells: Array[SpellResource] = book.get_all_catalogue_spells()
		assert_true(
			all_spells.size() >= 8,
			"SpellLoadoutPanel catalogue must include base and fused spells (>= 8)",
		)
		var slot0: SpellResource = book.get_equipped_spell(0)
		var slot1: SpellResource = book.get_equipped_spell(1)
		assert_not_null(slot0, "Slot 0 must be equipped after hydration")
		assert_not_null(slot1, "Slot 1 must be equipped after hydration")
		if slot0 != null:
			assert_eq(slot0.id, &"firebolt", "Slot 0 must hydrate to firebolt")
		if slot1 != null:
			assert_eq(slot1.id, &"frost_shard", "Slot 1 must hydrate to frost_shard")

	var slot0_btn: Button = panel.get(&"slot0_button") as Button
	var slot1_btn: Button = panel.get(&"slot1_button") as Button
	var unlocked_label: Label = panel.get(&"unlocked_count_label") as Label
	assert_not_null(slot0_btn, "SpellLoadoutPanel must expose slot0_button")
	assert_not_null(slot1_btn, "SpellLoadoutPanel must expose slot1_button")
	assert_not_null(unlocked_label, "SpellLoadoutPanel must expose unlocked_count_label")
	if slot0_btn != null:
		assert_true(slot0_btn.text.contains("Firebolt"), "Slot 0 button must show Firebolt")
	if slot1_btn != null:
		assert_true(slot1_btn.text.contains("Frost Shard"), "Slot 1 button must show Frost Shard")
	if unlocked_label != null:
		assert_true(
			unlocked_label.text.contains("4 / 8"),
			"UnlockedCountLabel must show 4 / 8 unlocked spells",
		)

	var list_box: VBoxContainer = panel.get(&"spell_list_container") as VBoxContainer
	assert_not_null(list_box, "SpellLoadoutPanel must expose spell_list_container")
	if list_box != null:
		assert_eq(
			list_box.get_child_count(),
			4,
			"Spell list must show only the 4 unlocked spells and hide locked spells",
		)
		assert_null(
			list_box.get_node_or_null("SpellBtn_plasma_lance"),
			"Locked spell plasma_lance must not appear in SpellListContainer",
		)

	panel.queue_free()
	await tree.process_frame
	return true


func test_equip_unlocked_spells_and_emit_events() -> bool:
	if not ResourceLoader.exists(SPELL_LOADOUT_SCENE_PATH):
		assert_true(false, "SpellLoadoutPanel scene must exist before equip tests")
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var panel: Control = _instantiate_panel(tree)
	assert_not_null(panel, "SpellLoadoutPanel must instantiate")
	if panel == null:
		return true
	await tree.process_frame

	(
		panel
		. call(
			&"apply_save_dictionary",
			_make_profile_dict(
				["firebolt", "frost_shard", "arcane_nova", "steam_burst"],
				["firebolt", "frost_shard"],
			),
		)
	)

	var local_events: Array[Dictionary] = []
	var bus_events: Array[Dictionary] = []
	var save_requests: Array[int] = [0]

	var local_cb: Callable = func(slot_idx: int, spell: SpellResource) -> void:
		(
			local_events
			. append(
				{
					"slot": slot_idx,
					"id": spell.id if spell != null else &"",
				}
			)
		)
	var bus_cb: Callable = func(slot_idx: int, spell: SpellResource) -> void:
		(
			bus_events
			. append(
				{
					"slot": slot_idx,
					"id": spell.id if spell != null else &"",
				}
			)
		)
	var save_cb: Callable = func() -> void: save_requests[0] += 1

	panel.connect(&"loadout_changed", local_cb)
	GameEvents.spell_equipped.connect(bus_cb)
	GameEvents.save_requested.connect(save_cb)

	panel.call(&"select_spell", &"arcane_nova")
	var ok_slot0: bool = bool(panel.call(&"equip_spell_to_slot", 0, &"arcane_nova"))
	assert_true(ok_slot0, "Equipping unlocked arcane_nova to Slot 0 must succeed")

	panel.call(&"select_spell", &"steam_burst")
	var ok_slot1: bool = bool(panel.call(&"equip_spell_to_slot", 1, &"steam_burst"))
	assert_true(ok_slot1, "Equipping unlocked fused steam_burst to Slot 1 must succeed")

	var book: SpellBook = panel.get(&"spell_book") as SpellBook
	if book != null:
		var eq0: SpellResource = book.get_equipped_spell(0)
		var eq1: SpellResource = book.get_equipped_spell(1)
		assert_eq(
			eq0.id if eq0 != null else &"",
			&"arcane_nova",
			"Slot 0 must hold arcane_nova",
		)
		assert_eq(
			eq1.id if eq1 != null else &"",
			&"steam_burst",
			"Slot 1 must hold steam_burst",
		)

	var slot1_btn: Button = panel.get(&"slot1_button") as Button
	if slot1_btn != null:
		assert_true(slot1_btn.text.contains("Steam Burst"), "Slot 1 button must show Steam Burst")

	assert_eq(local_events.size(), 2, "loadout_changed must emit twice")
	assert_eq(bus_events.size(), 2, "GameEvents.spell_equipped must emit twice")
	assert_eq(save_requests[0], 2, "GameEvents.save_requested must emit twice")

	panel.disconnect(&"loadout_changed", local_cb)
	GameEvents.spell_equipped.disconnect(bus_cb)
	GameEvents.save_requested.disconnect(save_cb)
	panel.queue_free()
	await tree.process_frame
	return true


func test_slot_swap_and_locked_spell_rejection() -> bool:
	if not ResourceLoader.exists(SPELL_LOADOUT_SCENE_PATH):
		assert_true(false, "SpellLoadoutPanel scene must exist before validation tests")
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var panel: Control = _instantiate_panel(tree)
	assert_not_null(panel, "SpellLoadoutPanel must instantiate")
	if panel == null:
		return true
	await tree.process_frame

	(
		panel
		. call(
			&"apply_save_dictionary",
			_make_profile_dict(["firebolt", "frost_shard"], ["firebolt", "frost_shard"]),
		)
	)

	var swapped: bool = bool(panel.call(&"equip_spell_to_slot", 1, &"firebolt"))
	assert_true(swapped, "Assigning Slot 0 spell to Slot 1 must swap cleanly")

	var book: SpellBook = panel.get(&"spell_book") as SpellBook
	if book != null:
		var eq0: SpellResource = book.get_equipped_spell(0)
		var eq1: SpellResource = book.get_equipped_spell(1)
		assert_eq(
			eq0.id if eq0 != null else &"",
			&"frost_shard",
			"Swap must move frost_shard into Slot 0",
		)
		assert_eq(
			eq1.id if eq1 != null else &"",
			&"firebolt",
			"Swap must place firebolt into Slot 1",
		)

	var prev_selected: StringName = StringName(panel.get(&"selected_spell_id"))
	panel.call(&"select_spell", &"plasma_lance")
	assert_eq(
		StringName(panel.get(&"selected_spell_id")),
		prev_selected,
		"Locked spell cannot be selected in loadout UI",
	)
	var list_box: VBoxContainer = panel.get(&"spell_list_container") as VBoxContainer
	if list_box != null:
		assert_eq(list_box.get_child_count(), 2, "Only the 2 starter unlocked spells are listed")
		assert_null(
			list_box.get_node_or_null("SpellBtn_plasma_lance"),
			"Locked plasma_lance button must not be listed",
		)

	var locked_attempt: bool = bool(panel.call(&"equip_spell_to_slot", 0, &"plasma_lance"))
	assert_false(locked_attempt, "Locked spell cannot be equipped")
	if book != null:
		var eq0_after: SpellResource = book.get_equipped_spell(0)
		assert_eq(
			eq0_after.id if eq0_after != null else &"",
			&"frost_shard",
			"Locked attempt must preserve Slot 0",
		)

	assert_false(
		bool(panel.call(&"equip_spell_to_slot", -1, &"firebolt")),
		"Negative slot index must be rejected",
	)
	assert_false(
		bool(panel.call(&"equip_spell_to_slot", 2, &"firebolt")),
		"Out-of-bounds slot index must be rejected",
	)

	panel.queue_free()
	await tree.process_frame
	return true


func test_hub_spells_tab_and_cross_slice_sync() -> bool:
	var hub_packed: PackedScene = load(HUB_SCENE_PATH) as PackedScene
	assert_not_null(hub_packed, "HubScreen scene must load")
	if hub_packed == null:
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var hub: Control = hub_packed.instantiate() as Control
	assert_not_null(hub, "HubScreen must instantiate")
	if hub == null:
		return true
	tree.root.add_child(hub)
	await tree.process_frame

	var spells_tab_btn: Button = hub.get(&"spells_tab_button") as Button
	var spells_panel: Control = hub.get(&"spells_panel") as Control
	assert_not_null(spells_tab_btn, "HubScreen must expose spells_tab_button")
	assert_not_null(spells_panel, "HubScreen must embed spells_panel")
	if spells_tab_btn == null or spells_panel == null:
		hub.queue_free()
		await tree.process_frame
		return true

	(
		hub
		. call(
			&"hydrate_from_profile",
			_make_profile_dict(
				["firebolt", "frost_shard", "storm_lance"],
				["firebolt", "frost_shard"],
			),
		)
	)
	hub.call(&"show_tab", &"spells")
	await tree.process_frame

	var stages_panel: Control = hub.get(&"stages_panel") as Control
	var gear_panel: Control = hub.get(&"gear_panel") as Control
	var fusion_panel: Control = hub.get(&"fusion_panel") as Control
	assert_true(spells_panel.visible, "show_tab(&'spells') must reveal spells_panel")
	if stages_panel != null:
		assert_false(stages_panel.visible, "show_tab(&'spells') must hide stages_panel")
	if gear_panel != null:
		assert_false(gear_panel.visible, "show_tab(&'spells') must hide gear_panel")
	if fusion_panel != null:
		assert_false(fusion_panel.visible, "show_tab(&'spells') must hide fusion_panel")

	var equipped_ok: bool = bool(spells_panel.call(&"equip_spell_to_slot", 0, &"storm_lance"))
	assert_true(equipped_ok, "Hub spells_panel must equip unlocked storm_lance to Slot 0")

	hub.call(&"show_tab", &"stages")
	var summary_label: Label = hub.get(&"summary_label") as Label
	if summary_label != null:
		assert_true(
			summary_label.text.contains("Storm Lance"),
			"Stages summary_label must reflect newly equipped Storm Lance",
		)

	var fused_book := SpellBook.create_with_defaults(false)
	fused_book.register_fused_defaults()
	var steam_burst: SpellResource = fused_book.get_spell(&"steam_burst")
	assert_not_null(steam_burst, "steam_burst resource must exist")
	if steam_burst != null:
		GameEvents.spell_fused.emit(steam_burst, 50)
		await tree.process_frame
		var panel_book: SpellBook = spells_panel.get(&"spell_book") as SpellBook
		assert_true(
			panel_book != null and panel_book.is_unlocked(&"steam_burst"),
			"Hub spells_panel must unlock newly fused spell immediately",
		)

	hub.queue_free()
	await tree.process_frame
	return true


func test_spell_loadout_persists_across_reload_into_stage() -> bool:
	_cleanup_test_save()
	var packed_main: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	assert_not_null(packed_main, "Main scene must load")
	if packed_main == null:
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var main_node: Node = packed_main.instantiate()
	var mgr: Node = main_node.get_node_or_null("SaveManager")
	if mgr != null:
		mgr.set(&"save_path", TEST_SAVE_PATH)
	tree.root.add_child(main_node)
	await tree.process_frame

	var profile := SaveProfile.create_starter()
	profile.unlocked_spell_ids = ["firebolt", "frost_shard", "arcane_nova"]
	profile.equipped_spell_ids = ["firebolt", "frost_shard"]
	if mgr != null:
		mgr.call(&"save_profile", profile)
		mgr.call(&"load_profile", TEST_SAVE_PATH, true)
	await tree.process_frame

	var hub: Node = main_node.call(&"get_active_scene") as Node
	var spells_panel: Node = hub.get(&"spells_panel") as Node if hub != null else null
	assert_not_null(spells_panel, "Main Hub must embed spells_panel for persistence flow")
	if spells_panel != null:
		var ok: bool = bool(spells_panel.call(&"equip_spell_to_slot", 1, &"arcane_nova"))
		assert_true(ok, "Equipping arcane_nova to Slot 1 must succeed")
	await tree.process_frame

	main_node.queue_free()
	await tree.process_frame

	var reloaded_main: Node = packed_main.instantiate()
	var reloaded_mgr: Node = reloaded_main.get_node_or_null("SaveManager")
	if reloaded_mgr != null:
		reloaded_mgr.set(&"save_path", TEST_SAVE_PATH)
	tree.root.add_child(reloaded_main)
	await tree.process_frame

	GameEvents.stage_requested.emit(1)
	await tree.process_frame
	await tree.process_frame

	var stage1: Node = reloaded_main.call(&"get_active_scene") as Node
	assert_not_null(stage1, "Stage 1 must mount after reload")
	var player: Node = stage1.call(&"get_player") as Node if stage1 != null else null
	var caster: Node = player.get_node_or_null("SpellCaster") if player != null else null
	var stage_book: SpellBook = caster.get(&"spell_book") as SpellBook if caster != null else null
	assert_not_null(stage_book, "Stage 1 PlayerMage SpellCaster must expose spell_book")
	if stage_book != null:
		var eq1: SpellResource = stage_book.get_equipped_spell(1)
		assert_eq(
			eq1.id if eq1 != null else &"",
			&"arcane_nova",
			"Reloaded Stage 1 player SpellBook must have arcane_nova in Slot 1",
		)

	reloaded_main.queue_free()
	await tree.process_frame
	_cleanup_test_save()
	return true


func test_spell_loadout_layout_and_touch_targets() -> bool:
	var hub_packed: PackedScene = load(HUB_SCENE_PATH) as PackedScene
	assert_not_null(hub_packed, "HubScreen scene must load for layout check")
	if hub_packed == null:
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1536, 720)]
	for vp_size: Vector2i in sizes:
		var vp := SubViewport.new()
		vp.size = vp_size
		tree.root.add_child(vp)

		var hub: Control = hub_packed.instantiate() as Control
		vp.add_child(hub)
		await tree.process_frame
		hub.call(&"show_tab", &"spells")
		await tree.process_frame
		await tree.process_frame

		var screen_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		var controls: Array[Node] = hub.find_children("*", "Control", true, false)
		for node: Node in controls:
			var ctrl: Control = node as Control
			if ctrl == null or not ctrl.is_visible_in_tree():
				continue
			if _is_inside_scroll_container(ctrl):
				continue
			assert_true(
				screen_rect.encloses(ctrl.get_global_rect()),
				"%s must fit within %s" % [hub.get_path_to(ctrl), str(vp_size)],
			)

		var spells_tab_btn: Button = hub.get(&"spells_tab_button") as Button
		var spells_panel: Control = hub.get(&"spells_panel") as Control
		if spells_tab_btn != null:
			assert_true(
				spells_tab_btn.size.x >= 48.0 and spells_tab_btn.size.y >= 48.0,
				"SpellsTabButton must be >= 48x48px at %s" % str(vp_size),
			)
		if spells_panel != null:
			var eq0_btn: Button = spells_panel.get(&"equip_slot0_button") as Button
			var eq1_btn: Button = spells_panel.get(&"equip_slot1_button") as Button
			if eq0_btn != null:
				assert_true(
					eq0_btn.size.x >= 48.0 and eq0_btn.size.y >= 48.0,
					"EquipSlot0Button must be >= 48x48px at %s" % str(vp_size),
				)
			if eq1_btn != null:
				assert_true(
					eq1_btn.size.x >= 48.0 and eq1_btn.size.y >= 48.0,
					"EquipSlot1Button must be >= 48x48px at %s" % str(vp_size),
				)

		vp.queue_free()
		await tree.process_frame

	return true


func _is_inside_scroll_container(ctrl: Control) -> bool:
	var parent_node: Node = ctrl.get_parent()
	while parent_node != null:
		if parent_node is ScrollContainer:
			return true
		parent_node = parent_node.get_parent()
	return false
