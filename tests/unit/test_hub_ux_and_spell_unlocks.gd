extends TestSuite

const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const SPELL_LOADOUT_SCENE_PATH: String = "res://features/combat_spells/spell_loadout_panel.tscn"
const FUSION_PANEL_SCENE_PATH: String = "res://features/spell_fusion/spell_fusion_panel.tscn"
const STAGE1_BOSS_SCENE_PATH: String = "res://features/bosses/stage_1_boss.tscn"
const STAGE2_BOSS_SCENE_PATH: String = "res://features/bosses/stage_2_boss.tscn"
const TEST_SAVE_PATH: String = "user://test_spell_unlock_save.json"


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


func test_stage_bosses_drop_unlockable_base_spells_and_persist() -> bool:
	_cleanup_test_save()
	var s1_packed: PackedScene = load(STAGE1_BOSS_SCENE_PATH) as PackedScene
	var s2_packed: PackedScene = load(STAGE2_BOSS_SCENE_PATH) as PackedScene
	assert_not_null(s1_packed, "Stage1Boss scene must load")
	assert_not_null(s2_packed, "Stage2Boss scene must load")
	if s1_packed == null or s2_packed == null:
		return true

	var s1_boss: Node = s1_packed.instantiate()
	var s2_boss: Node = s2_packed.instantiate()
	var r1: Dictionary = s1_boss.call(&"get_reward_bundle") as Dictionary
	var r2: Dictionary = s2_boss.call(&"get_reward_bundle") as Dictionary
	s1_boss.free()
	s2_boss.free()

	var r1_spells: Array = r1.get("spell_ids", []) as Array
	var r2_spells: Array = r2.get("spell_ids", []) as Array
	assert_true(
		"arcane_nova" in r1_spells,
		"Stage 1 Boss must drop arcane_nova so Glacial Nova & Tempest Orb become unlockable",
	)
	assert_true(
		"storm_lance" in r2_spells,
		"Stage 2 Boss must drop storm_lance so Plasma Lance & Tempest Orb become unlockable",
	)

	var obtainable: Dictionary[StringName, bool] = {}
	for starter_id: String in SpellResource.STARTER_SPELL_IDS:
		obtainable[StringName(starter_id)] = true
	for s_id: Variant in r1_spells:
		obtainable[StringName(String(s_id))] = true
	for s_id: Variant in r2_spells:
		obtainable[StringName(String(s_id))] = true

	var registry := FusionRegistry.create_with_defaults()
	for recipe: FusionRecipe in registry.get_all_recipes():
		assert_true(
			obtainable.has(recipe.ingredient_a) and obtainable.has(recipe.ingredient_b),
			(
				"Fusion recipe %s ingredients (%s + %s) must be obtainable in-game"
				% [
					String(recipe.result_spell.id),
					String(recipe.ingredient_a),
					String(recipe.ingredient_b),
				]
			),
		)

	var mgr := SaveManager.new(TEST_SAVE_PATH)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(mgr)
	await tree.process_frame

	mgr.load_or_init_profile(false)
	GameEvents.stage_completed.emit(1, {"currency": 85, "gear_ids": [], "spell_ids": r1_spells})
	GameEvents.stage_completed.emit(2, {"currency": 150, "gear_ids": [], "spell_ids": r2_spells})
	assert_eq(mgr.save_profile(), OK, "SaveManager must save stage spell unlocks")

	var reloaded := SaveManager.new(TEST_SAVE_PATH)
	tree.root.add_child(reloaded)
	var loaded_profile: SaveProfile = reloaded.load_profile(TEST_SAVE_PATH, false)
	assert_true(
		"arcane_nova" in loaded_profile.unlocked_spell_ids,
		"Reloaded save must retain Stage 1 unlocked arcane_nova",
	)
	assert_true(
		"storm_lance" in loaded_profile.unlocked_spell_ids,
		"Reloaded save must retain Stage 2 unlocked storm_lance",
	)

	reloaded.queue_free()
	mgr.queue_free()
	await tree.process_frame
	_cleanup_test_save()
	return true


func test_fusion_panel_filters_to_discovered_recipes_and_auto_selects() -> bool:
	var packed: PackedScene = load(FUSION_PANEL_SCENE_PATH) as PackedScene
	assert_not_null(packed, "SpellFusionPanel scene must load")
	if packed == null:
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var panel: Control = packed.instantiate() as Control
	tree.root.add_child(panel)
	await tree.process_frame

	var starter := SaveProfile.create_starter()
	starter.currency = 200
	panel.call(&"apply_save_dictionary", starter.to_dictionary())
	await tree.process_frame

	var list_box: VBoxContainer = panel.get(&"recipe_list_container") as VBoxContainer
	var hint_label: Label = panel.get(&"discovery_hint_label") as Label
	assert_not_null(list_box, "SpellFusionPanel exposes recipe_list_container")
	if list_box != null:
		assert_eq(
			list_box.get_child_count(),
			1,
			"Starter profile must only show 1 discovered recipe (Steam Burst)",
		)
	assert_eq(
		StringName(panel.get(&"last_fused_spell_id")),
		&"steam_burst",
		"Fusion panel auto-selects first discovered recipe (steam_burst)",
	)
	if hint_label != null:
		assert_true(
			hint_label.visible and hint_label.text.contains("Stage"),
			"Discovery hint explains how to unlock remaining recipes",
		)

	# Unlock arcane_nova -> Glacial Nova becomes visible alongside Steam Burst
	var post_s1 := SaveProfile.create_starter()
	post_s1.currency = 200
	post_s1.unlocked_spell_ids = ["firebolt", "frost_shard", "arcane_nova"]
	panel.call(&"apply_save_dictionary", post_s1.to_dictionary())
	await tree.process_frame
	if list_box != null:
		assert_eq(
			list_box.get_child_count(),
			2,
			"After unlocking arcane_nova, 2 recipes (Steam Burst, Glacial Nova) appear",
		)

	# Unlock storm_lance -> All 4 recipes appear and hint hides
	var post_s2 := SaveProfile.create_starter()
	post_s2.currency = 200
	post_s2.unlocked_spell_ids = ["firebolt", "frost_shard", "arcane_nova", "storm_lance"]
	panel.call(&"apply_save_dictionary", post_s2.to_dictionary())
	await tree.process_frame
	if list_box != null:
		assert_eq(list_box.get_child_count(), 4, "With all 4 base spells, all 4 recipes appear")
	if hint_label != null:
		assert_false(hint_label.visible, "Discovery hint hides once all recipes are discovered")

	panel.queue_free()
	await tree.process_frame
	return true


func test_hub_decluttered_embedded_mode_hides_duplicate_headers() -> bool:
	var hub_packed: PackedScene = load(HUB_SCENE_PATH) as PackedScene
	assert_not_null(hub_packed, "HubScreen scene must load")
	if hub_packed == null:
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	tree.root.add_child(vp)

	var hub: Control = hub_packed.instantiate() as Control
	vp.add_child(hub)
	await tree.process_frame
	await tree.process_frame

	var stages_btn: Button = hub.get(&"stages_tab_button") as Button
	var gear_btn: Button = hub.get(&"gear_tab_button") as Button
	var spells_btn: Button = hub.get(&"spells_tab_button") as Button
	var fusion_btn: Button = hub.get(&"fusion_tab_button") as Button
	if stages_btn != null:
		assert_eq(stages_btn.text, "Stages", "Stages tab uses concise label")
	if gear_btn != null:
		assert_eq(gear_btn.text, "Gear", "Gear tab uses concise 1-word label")
	if spells_btn != null:
		assert_eq(spells_btn.text, "Spells", "Spells tab uses concise 1-word label")
	if fusion_btn != null:
		assert_eq(fusion_btn.text, "Fusion", "Fusion tab uses concise 1-word label")

	for panel_prop: StringName in [&"gear_panel", &"spells_panel", &"fusion_panel"]:
		var child_panel: Control = hub.get(panel_prop) as Control
		assert_not_null(child_panel, "HubScreen embeds %s" % String(panel_prop))
		if child_panel != null:
			var inner_header: Control = (
				child_panel.get_node_or_null("SafeMargin/MainLayout/HeaderCard") as Control
			)
			assert_not_null(inner_header, "%s has HeaderCard" % String(panel_prop))
			if inner_header != null:
				assert_false(
					inner_header.visible,
					"%s hides redundant HeaderCard when embedded in Hub" % String(panel_prop),
				)

	vp.queue_free()
	await tree.process_frame
	return true
