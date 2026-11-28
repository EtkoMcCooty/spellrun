extends TestSuite

const ARCANE_THEME_PATH: String = "res://shared/theme/arcane_theme.tres"
const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const GEAR_SCENE_PATH: String = "res://features/gear_inventory/gear_inventory_panel.tscn"
const SPELLS_SCENE_PATH: String = "res://features/combat_spells/spell_loadout_panel.tscn"
const FUSION_SCENE_PATH: String = "res://features/spell_fusion/spell_fusion_panel.tscn"
const DIALOG_SCENE_PATH: String = "res://features/update_checker/update_prompt_dialog.tscn"


func _luminance(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func test_arcane_theme_resource_palette_and_variations() -> bool:
	assert_true(
		ResourceLoader.exists(ARCANE_THEME_PATH),
		"Shared Arcane Theme must exist at res://shared/theme/arcane_theme.tres",
	)
	if not ResourceLoader.exists(ARCANE_THEME_PATH):
		return true

	var theme_res: Theme = load(ARCANE_THEME_PATH) as Theme
	assert_not_null(theme_res, "arcane_theme.tres must load as Theme")
	if theme_res == null:
		return true

	var card_style: StyleBoxFlat = theme_res.get_stylebox(&"panel", &"ArcaneCard") as StyleBoxFlat
	assert_not_null(card_style, "ArcaneTheme must define ArcaneCard StyleBoxFlat")
	if card_style != null:
		assert_true(
			_luminance(card_style.bg_color) >= 0.85,
			"ArcaneCard surface must be bright frost-white",
		)
		assert_true(
			card_style.border_color.b > card_style.border_color.r,
			"ArcaneCard border must carry light-blue arcane tint",
		)
		assert_true(card_style.corner_radius_top_left >= 10, "ArcaneCard must have rounded corners")

	var active_tab_style: StyleBoxFlat = (
		theme_res.get_stylebox(&"normal", &"TabButtonActive") as StyleBoxFlat
	)
	assert_not_null(active_tab_style, "ArcaneTheme must define TabButtonActive style")
	if active_tab_style != null:
		assert_true(
			active_tab_style.bg_color.b > active_tab_style.bg_color.r,
			"TabButtonActive background must use light-blue/cerulean accent",
		)

	for variation: StringName in [
		&"HeaderCard",
		&"ArcaneCard",
		&"CurrencyBadge",
		&"TabButton",
		&"TabButtonActive",
		&"PrimaryButton",
		&"HeadingLabel",
		&"MutedLabel",
	]:
		assert_true(
			variation in theme_res.get_type_list(),
			"ArcaneTheme must include type variation: %s" % String(variation),
		)

	var label_color: Color = theme_res.get_color(&"font_color", &"Label")
	assert_true(
		_luminance(label_color) < 0.25,
		"Default Label font colour must be dark high-contrast navy on bright cards",
	)
	return true


func test_hub_backdrop_theme_and_active_tab_indication() -> bool:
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

	assert_not_null(hub.theme, "HubScreen must assign shared Arcane Theme")
	if hub.theme != null:
		assert_eq(
			hub.theme.resource_path,
			ARCANE_THEME_PATH,
			"HubScreen theme must reference res://shared/theme/arcane_theme.tres",
		)

	var bg: ColorRect = hub.get_node_or_null("Background") as ColorRect
	assert_not_null(bg, "HubScreen must have Background ColorRect")
	if bg != null:
		assert_true(
			_luminance(bg.color) >= 0.78 and bg.color.b >= bg.color.r,
			"HubScreen Background must be bright light-blue/frost rather than dark prototype grey",
		)

	var stages_btn: Button = hub.get(&"stages_tab_button") as Button
	var gear_btn: Button = hub.get(&"gear_tab_button") as Button
	var spells_btn: Button = hub.get(&"spells_tab_button") as Button
	var fusion_btn: Button = hub.get(&"fusion_tab_button") as Button
	assert_not_null(stages_btn, "HubScreen exposes stages_tab_button")
	assert_not_null(gear_btn, "HubScreen exposes gear_tab_button")
	assert_not_null(spells_btn, "HubScreen exposes spells_tab_button")
	assert_not_null(fusion_btn, "HubScreen exposes fusion_tab_button")

	if stages_btn != null and gear_btn != null and spells_btn != null and fusion_btn != null:
		hub.call(&"show_tab", &"stages")
		assert_eq(stages_btn.theme_type_variation, &"TabButtonActive", "Stages tab marked active")
		assert_eq(gear_btn.theme_type_variation, &"TabButton", "Gear tab marked inactive")
		assert_eq(spells_btn.theme_type_variation, &"TabButton", "Spells tab marked inactive")
		assert_eq(fusion_btn.theme_type_variation, &"TabButton", "Fusion tab marked inactive")

		hub.call(&"show_tab", &"spells")
		assert_eq(stages_btn.theme_type_variation, &"TabButton", "Stages tab returns inactive")
		assert_eq(spells_btn.theme_type_variation, &"TabButtonActive", "Spells tab marked active")

		hub.call(&"show_tab", &"fusion")
		assert_eq(fusion_btn.theme_type_variation, &"TabButtonActive", "Fusion tab marked active")
		assert_eq(spells_btn.theme_type_variation, &"TabButton", "Spells tab returns inactive")

	hub.queue_free()
	await tree.process_frame
	return true


func test_child_panels_and_dialog_share_arcane_theme() -> bool:
	for scene_path: String in [
		GEAR_SCENE_PATH,
		SPELLS_SCENE_PATH,
		FUSION_SCENE_PATH,
		DIALOG_SCENE_PATH,
	]:
		var packed: PackedScene = load(scene_path) as PackedScene
		assert_not_null(packed, "Scene must load: %s" % scene_path)
		if packed == null:
			continue
		var ctrl: Control = packed.instantiate() as Control
		assert_not_null(ctrl, "Scene must instantiate as Control: %s" % scene_path)
		if ctrl != null:
			assert_not_null(ctrl.theme, "Standalone panel must carry Arcane Theme: %s" % scene_path)
			if ctrl.theme != null:
				assert_eq(
					ctrl.theme.resource_path,
					ARCANE_THEME_PATH,
					"Panel theme matches shared arcane_theme.tres: %s" % scene_path,
				)
			ctrl.queue_free()
	return true


func test_all_hub_tabs_responsive_layout_and_touch_targets() -> bool:
	var hub_packed: PackedScene = load(HUB_SCENE_PATH) as PackedScene
	if hub_packed == null:
		assert_true(false, "HubScreen scene must load for responsive layout check")
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var sizes: Array[Vector2i] = [
		Vector2i(1080, 720),
		Vector2i(1280, 720),
		Vector2i(1536, 720),
	]
	var tabs: Array[StringName] = [&"stages", &"gear", &"spells", &"fusion"]

	for vp_size: Vector2i in sizes:
		var vp := SubViewport.new()
		vp.size = vp_size
		tree.root.add_child(vp)

		var hub: Control = hub_packed.instantiate() as Control
		vp.add_child(hub)
		await tree.process_frame

		var screen_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		for tab: StringName in tabs:
			hub.call(&"show_tab", tab)
			await tree.process_frame
			await tree.process_frame

			var controls: Array[Node] = hub.find_children("*", "Control", true, false)
			for node: Node in controls:
				var ctrl: Control = node as Control
				if ctrl == null or not ctrl.is_visible_in_tree():
					continue
				if _is_inside_scroll_container(ctrl):
					continue
				assert_true(
					screen_rect.encloses(ctrl.get_global_rect()),
					"Tab %s control %s fits inside %s" % [tab, hub.get_path_to(ctrl), str(vp_size)],
				)

			for btn_prop: StringName in [
				&"stages_tab_button",
				&"gear_tab_button",
				&"spells_tab_button",
				&"fusion_tab_button",
			]:
				var tab_btn: Button = hub.get(btn_prop) as Button
				if tab_btn != null:
					assert_true(
						tab_btn.size.x >= 48.0 and tab_btn.size.y >= 48.0,
						"%s >= 48x48px at %s" % [String(btn_prop), str(vp_size)],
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
