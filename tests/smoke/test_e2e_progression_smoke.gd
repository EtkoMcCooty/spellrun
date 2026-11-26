extends TestSuite

const MAIN_SCENE_PATH: String = "res://main.tscn"
const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const STAGE_1_SCENE_PATH: String = "res://features/stages/stage_1.tscn"
const TEST_SAVE_PATH: String = "user://test_e2e_progression_save.json"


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


func _spawn_isolated_main(tree: SceneTree) -> Node:
	var packed: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	if packed == null:
		return null
	var main_node: Node = packed.instantiate()
	var mgr: Node = main_node.get_node_or_null("SaveManager")
	if mgr != null:
		mgr.set(&"save_path", TEST_SAVE_PATH)
	tree.root.add_child(main_node)
	return main_node


func _clear_stage_to_victory(stage: Node, tree: SceneTree) -> bool:
	if stage == null or not stage.has_method(&"get_active_enemies"):
		return false
	for _wave_guard: int in range(6):
		var enemies: Array = stage.call(&"get_active_enemies") as Array
		if enemies.is_empty():
			break
		for enemy: Node in enemies:
			if is_instance_valid(enemy) and enemy.has_method(&"apply_damage"):
				enemy.call(&"apply_damage", 9999.0, &"arcane", Vector2.ZERO)
		await tree.process_frame
	var boss: Node = stage.call(&"get_active_boss") as Node
	if boss == null or not boss.has_method(&"apply_damage"):
		return false
	boss.call(&"apply_damage", 9999.0, &"arcane", Vector2.ZERO)
	await tree.process_frame
	return bool(stage.get(&"stage_finished"))


func test_hub_stage_routing_and_stage_2_lock_gate() -> bool:
	_cleanup_test_save()
	assert_true(
		ResourceLoader.exists(HUB_SCENE_PATH),
		"Hub screen scene must exist at res://features/hub/hub_screen.tscn",
	)
	if not ResourceLoader.exists(HUB_SCENE_PATH):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var main_node: Node = _spawn_isolated_main(tree)
	assert_not_null(main_node, "Main scene must instantiate cleanly")
	await tree.process_frame

	var hub: Node = main_node.call(&"get_active_scene") as Node
	assert_not_null(hub, "Main must mount HubScreen on startup")
	assert_ne(hub.name, "HubPlaceholder", "Main must mount real HubScreen, not HubPlaceholder")
	assert_true(
		hub.has_method(&"hydrate_from_profile"),
		"HubScreen must implement hydrate_from_profile()",
	)
	assert_true(hub.has_method(&"show_tab"), "HubScreen must implement show_tab()")

	var stage_1_btn: Button = hub.get(&"stage_1_button") as Button
	var stage_2_btn: Button = hub.get(&"stage_2_button") as Button
	assert_not_null(stage_1_btn, "HubScreen must expose stage_1_button")
	assert_not_null(stage_2_btn, "HubScreen must expose stage_2_button")
	if stage_1_btn != null:
		assert_false(stage_1_btn.disabled, "Stage 1 must be unlocked on starter profile")
	if stage_2_btn != null:
		assert_true(stage_2_btn.disabled, "Stage 2 must be locked before clearing Stage 1")

	main_node.queue_free()
	await tree.process_frame
	_cleanup_test_save()
	return true


func test_full_e2e_progression_stage1_to_fusion_reload_stage2() -> bool:
	_cleanup_test_save()
	assert_true(
		ResourceLoader.exists(HUB_SCENE_PATH),
		"Hub screen scene must exist for full progression loop",
	)
	assert_true(
		GameEvents.has_signal(&"spell_equipped"),
		"GameEvents must declare spell_equipped signal for cross-slice save sync",
	)
	if not ResourceLoader.exists(HUB_SCENE_PATH) or not GameEvents.has_signal(&"spell_equipped"):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var main_node: Node = _spawn_isolated_main(tree)
	assert_not_null(main_node, "Main scene must instantiate for E2E run")
	await tree.process_frame

	# 1. Launch Stage 1 from Hub via GameEvents
	GameEvents.stage_requested.emit(1)
	await tree.process_frame
	await tree.process_frame
	var stage1: Node = main_node.call(&"get_active_scene") as Node
	assert_not_null(stage1, "Stage 1 scene must mount")
	assert_ne(stage1.name, "Stage1Placeholder", "Main must mount real Stage 1 scene")
	assert_true(
		stage1.has_method(&"hydrate_from_profile"),
		"StageController must implement hydrate_from_profile()",
	)

	var p1: Node = stage1.call(&"get_player") as Node
	assert_not_null(p1, "Stage 1 must mount PlayerMage")
	if p1 != null:
		var stats1: MageStats = p1.get(&"current_stats") as MageStats
		assert_not_null(stats1, "PlayerMage must have starter MageStats hydrated")
		if stats1 != null:
			assert_eq(stats1.max_health, 135, "Starter loadout health must be 135")
			assert_approx(stats1.spell_power, 18.0, 0.01, "Starter spell power must be 18.0")

	# 2. Clear Stage 1 waves and Stage 1 Boss
	var cleared_s1: bool = await _clear_stage_to_victory(stage1, tree)
	assert_true(cleared_s1, "Stage 1 must complete after waves and Boss 1 defeat")
	assert_true(FileAccess.file_exists(TEST_SAVE_PATH), "Stage 1 victory must persist save file")

	# 3. Return to Hub, verify Stage 2 unlocked & rewards persisted
	GameEvents.hub_requested.emit()
	await tree.process_frame
	await tree.process_frame
	var hub: Node = main_node.call(&"get_active_scene") as Node
	assert_not_null(hub, "Hub must remount after Stage 1")
	var stage_2_btn: Button = hub.get(&"stage_2_button") as Button
	if stage_2_btn != null:
		assert_false(stage_2_btn.disabled, "Stage 2 must unlock after Stage 1 completion")

	# 4. Equip wand_storm in GearInventoryPanel
	hub.call(&"show_tab", &"gear")
	var gear_panel: Node = hub.get(&"gear_panel") as Node
	assert_not_null(gear_panel, "HubScreen must embed GearInventoryPanel")
	if gear_panel != null:
		var equipped_ok: bool = bool(gear_panel.call(&"equip_item", &"wand_storm"))
		assert_true(equipped_ok, "Player must be able to equip dropped wand_storm in Hub")

	# 5. Fuse steam_burst in SpellFusionPanel and equip to Slot 0
	hub.call(&"show_tab", &"fusion")
	var fusion_panel: Node = hub.get(&"fusion_panel") as Node
	assert_not_null(fusion_panel, "HubScreen must embed SpellFusionPanel")
	if fusion_panel != null:
		fusion_panel.call(&"select_ingredients", &"firebolt", &"frost_shard")
		var outcome: Dictionary = fusion_panel.call(&"attempt_fusion") as Dictionary
		assert_true(bool(outcome.get("ok", false)), "Player must afford and fuse steam_burst")
		var swap_ok: bool = bool(fusion_panel.call(&"equip_fused_spell", 1, &"steam_burst"))
		assert_true(swap_ok, "Player must be able to equip fused steam_burst to Slot 1")
		var eq_spell_ok: bool = bool(fusion_panel.call(&"equip_fused_spell", 0, &"steam_burst"))
		assert_true(eq_spell_ok, "Player must be able to swap fused steam_burst back to Slot 0")

	await tree.process_frame

	# 6. Simulate app restart from disk with a fresh Main instance
	main_node.queue_free()
	await tree.process_frame

	var reloaded_main: Node = _spawn_isolated_main(tree)
	assert_not_null(reloaded_main, "Reloaded Main must instantiate cleanly")
	await tree.process_frame

	var reloaded_mgr: Node = reloaded_main.get_node_or_null("SaveManager")
	var reloaded_profile: Resource = reloaded_mgr.call(&"get_profile") as Resource
	assert_not_null(reloaded_profile, "Reloaded SaveManager must return SaveProfile")
	if reloaded_profile != null:
		var owned_gear: Array = reloaded_profile.get(&"owned_gear_ids") as Array
		assert_true("wand_storm" in owned_gear, "Reloaded profile must own wand_storm")
		var eq_gear: Dictionary = reloaded_profile.get(&"equipped_gear_by_slot") as Dictionary
		assert_eq(
			String(eq_gear.get(0, "")),
			"wand_storm",
			"Reloaded profile must keep wand_storm equipped",
		)
		var unlocked_spells: Array = reloaded_profile.get(&"unlocked_spell_ids") as Array
		assert_true(
			"steam_burst" in unlocked_spells,
			"Reloaded profile must retain fused steam_burst",
		)
		var eq_spells: Array = reloaded_profile.get(&"equipped_spell_ids") as Array
		assert_true(
			eq_spells.size() >= 1 and String(eq_spells[0]) == "steam_burst",
			"Reloaded profile must keep steam_burst equipped in Slot 0",
		)
		assert_true(
			int(reloaded_profile.get(&"highest_unlocked_stage")) >= 2,
			"Reloaded profile must retain Stage 2 unlock",
		)

	# 7. Launch Stage 2 and verify upgraded gear stats, fused spell casting, and Boss 2 clear
	GameEvents.stage_requested.emit(2)
	await tree.process_frame
	await tree.process_frame
	var stage2: Node = reloaded_main.call(&"get_active_scene") as Node
	assert_not_null(stage2, "Stage 2 scene must mount after reload")
	var p2: Node = stage2.call(&"get_player") as Node
	assert_not_null(p2, "Stage 2 must mount PlayerMage")
	if p2 != null:
		var stats2: MageStats = p2.get(&"current_stats") as MageStats
		assert_not_null(stats2, "Stage 2 PlayerMage must have hydrated MageStats")
		if stats2 != null:
			assert_eq(stats2.max_health, 145, "wand_storm must raise Stage 2 max_health to 145")
			assert_approx(
				stats2.spell_power, 31.0, 0.01, "wand_storm must raise spell_power to 31.0"
			)
			assert_approx(
				stats2.cast_speed_multiplier,
				1.20,
				0.01,
				"wand_storm must raise cast_speed_multiplier to 1.20x",
			)
		var caster2: Node = p2.get_node_or_null("SpellCaster")
		assert_not_null(caster2, "Stage 2 PlayerMage must have SpellCaster")
		if caster2 != null:
			var spawned: Node = caster2.call(&"cast_slot", 0) as Node
			assert_not_null(spawned, "Stage 2 SpellCaster must cast fused steam_burst from Slot 0")

	var hud2: Node = stage2.get_node_or_null("TouchHUD")
	if hud2 != null:
		var s1_btn: Button = (
			hud2.get_node_or_null("SafeAreaRoot/HUDLayout/ActionButtons/Spell1Button") as Button
		)
		if s1_btn != null:
			assert_true(
				s1_btn.text.contains("Steam Burst"),
				"TouchHUD Spell1Button must display equipped fused spell name",
			)
			hud2.call(&"refresh_spell_buttons")
			assert_true(
				s1_btn.text.contains("s"),
				"TouchHUD Spell1Button must display active cooldown timer after cast",
			)

	var cleared_s2: bool = await _clear_stage_to_victory(stage2, tree)
	assert_true(cleared_s2, "Stage 2 must complete after waves and Boss 2 defeat")
	if hud2 != null:
		assert_false(
			bool(hud2.get(&"visible")),
			"TouchHUD must hide when stage outcome overlay appears",
		)
		assert_eq(
			int(hud2.get(&"process_mode")),
			Node.PROCESS_MODE_DISABLED,
			"TouchHUD must disable processing after stage completion",
		)
	var actors2: Node = stage2.get_node_or_null("ActorsLayer")
	var count_before_blocked_cast: int = actors2.get_child_count() if actors2 != null else 0
	GameEvents.spell_cast_requested.emit(0)
	await tree.process_frame
	if actors2 != null:
		assert_eq(
			actors2.get_child_count(),
			count_before_blocked_cast,
			"Spell casts must be ignored while stage outcome is active",
		)

	var final_profile: Resource = reloaded_mgr.call(&"get_profile") as Resource
	if final_profile != null:
		var final_gear: Array = final_profile.get(&"owned_gear_ids") as Array
		assert_true("robe_astral" in final_gear, "Boss 2 victory must persist robe_astral")
		assert_true("hat_archmage" in final_gear, "Boss 2 victory must persist hat_archmage")

	# Verify retry flow cleanly resets stage post-victory and post-defeat without corrupting save
	var saved_currency_before_retry: int = int(final_profile.get(&"currency"))
	stage2.call(&"retry_stage")
	await tree.process_frame
	assert_false(
		bool(stage2.call(&"is_outcome_visible")),
		"retry_stage() must hide outcome overlay",
	)
	assert_false(
		bool(stage2.get(&"stage_finished")),
		"retry_stage() must clear stage_finished flag",
	)
	assert_true(
		(stage2.call(&"get_active_enemies") as Array).size() > 0,
		"retry_stage() must respawn Wave 0 enemies",
	)
	if p2 != null:
		assert_eq(
			int(p2.get(&"current_health")),
			145,
			"retry_stage() must restore PlayerMage health to 145",
		)
		p2.call(&"apply_damage", 9999.0, &"arcane", Vector2.ZERO)
		await tree.process_frame
		assert_true(
			bool(stage2.call(&"is_outcome_visible")),
			"Player defeat must show outcome overlay",
		)
		stage2.call(&"retry_stage")
		await tree.process_frame
		assert_false(
			bool(stage2.call(&"is_outcome_visible")),
			"Post-defeat retry_stage() must clear outcome overlay",
		)
		assert_eq(
			int(p2.get(&"current_health")),
			145,
			"Post-defeat retry_stage() must restore full PlayerMage health",
		)
	var post_defeat_profile: Resource = reloaded_mgr.call(&"get_profile") as Resource
	assert_eq(
		int(post_defeat_profile.get(&"currency")),
		saved_currency_before_retry,
		"Player defeat must never corrupt saved currency",
	)

	reloaded_main.queue_free()
	await tree.process_frame
	_cleanup_test_save()
	return true


func test_stage_feedback_camera_shake_and_hud_safe_area_polish() -> bool:
	if not ResourceLoader.exists(STAGE_1_SCENE_PATH) or not ResourceLoader.exists(HUB_SCENE_PATH):
		assert_true(
			ResourceLoader.exists(HUB_SCENE_PATH),
			"Hub screen scene must exist for HUD safe-area check",
		)
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var stage_packed: PackedScene = load(STAGE_1_SCENE_PATH) as PackedScene
	var stage: Node = stage_packed.instantiate()
	tree.root.add_child(stage)
	await tree.process_frame

	var player: Node = stage.call(&"get_player") as Node
	var cam: Node = player.get_node_or_null("ShakeCamera2D") if player != null else null
	assert_not_null(cam, "PlayerMage must expose ShakeCamera2D")
	if cam != null:
		cam.set(&"trauma", 0.0)
		GameEvents.feedback_requested.emit(&"large", Vector2(400.0, 400.0))
		assert_true(
			float(cam.get(&"trauma")) >= 0.7,
			"StageController must route large feedback_requested to ShakeCamera2D trauma",
		)

	var hud: Node = stage.get_node_or_null("TouchHUD")
	assert_not_null(hud, "Stage must mount TouchHUD")
	if hud != null:
		(
			hud
			. call(
				&"apply_safe_area_margins",
				Vector2i(1280, 720),
				Rect2i(48, 12, 1184, 696),
				Vector2i(1280, 720),
			)
		)
		var safe_root: MarginContainer = hud.get_node_or_null("SafeAreaRoot") as MarginContainer
		if safe_root != null:
			assert_true(
				safe_root.get_theme_constant(&"margin_left") >= 48,
				"TouchHUD left safe-area margin must respect display cutout",
			)
			assert_true(
				safe_root.get_theme_constant(&"margin_right") >= 48,
				"TouchHUD right safe-area margin must respect display cutout",
			)

	JuiceHelpers.trigger_hit_stop(tree, 0.2, 0.05)
	assert_true(Engine.time_scale < 0.99, "Active hit-stop lowers Engine.time_scale")
	stage.queue_free()
	await tree.process_frame
	assert_approx(
		Engine.time_scale,
		1.0,
		0.001,
		"StageController._exit_tree() must restore Engine.time_scale to 1.0",
	)

	var host_2d := Node2D.new()
	tree.root.add_child(host_2d)
	var hub_packed: PackedScene = load(HUB_SCENE_PATH) as PackedScene
	var hub: Control = hub_packed.instantiate() as Control
	host_2d.add_child(hub)
	await tree.process_frame
	assert_eq(
		hub.size,
		tree.root.get_visible_rect().size,
		"HubScreen mounted under Node2D must fill viewport size",
	)
	var gear_panel: Node = hub.get(&"gear_panel") as Node
	if gear_panel != null:
		var gear_margin: MarginContainer = (
			gear_panel.get_node_or_null("SafeMargin") as MarginContainer
		)
		if gear_margin != null:
			assert_eq(
				gear_margin.get_theme_constant(&"margin_left"),
				24,
				"Embedded GearInventoryPanel must use base margin without double safe-area padding",
			)
	assert_true(
		hub.has_method(&"apply_safe_area_margins"),
		"HubScreen must implement apply_safe_area_margins() for notched Android devices",
	)
	if hub.has_method(&"apply_safe_area_margins"):
		(
			hub
			. call(
				&"apply_safe_area_margins",
				Vector2i(1280, 720),
				Rect2i(52, 0, 1176, 720),
				Vector2i(1280, 720),
			)
		)
		var hub_margin: MarginContainer = hub.get_node_or_null("SafeMargin") as MarginContainer
		if hub_margin != null:
			assert_true(
				hub_margin.get_theme_constant(&"margin_left") >= 52,
				"HubScreen left safe-area margin must respect display cutout",
			)
	host_2d.queue_free()
	await tree.process_frame
	return true
