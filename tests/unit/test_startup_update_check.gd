extends TestSuite

const UPDATE_CHECKER_PATH: String = "res://features/update_checker/update_checker.gd"
const UPDATE_DIALOG_SCENE_PATH: String = "res://features/update_checker/update_prompt_dialog.tscn"
const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const MAIN_SCENE_PATH: String = "res://main.tscn"
const TEST_SAVE_PATH: String = "user://test_update_check_save.json"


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


func _load_checker_script() -> GDScript:
	if not ResourceLoader.exists(UPDATE_CHECKER_PATH):
		return null
	return load(UPDATE_CHECKER_PATH) as GDScript


func test_config_version_and_android_internet_permission() -> bool:
	var proj_cfg := ConfigFile.new()
	assert_eq(proj_cfg.load("res://project.godot"), OK, "project.godot must parse cleanly")
	var app_ver: String = String(proj_cfg.get_value("application", "config/version", ""))
	assert_false(
		app_ver.strip_edges().is_empty(),
		"project.godot must define application/config/version",
	)

	var export_cfg := ConfigFile.new()
	assert_eq(
		export_cfg.load("res://export_presets.cfg"), OK, "export_presets.cfg must parse cleanly"
	)
	var internet_perm: bool = bool(
		export_cfg.get_value("preset.0.options", "permissions/internet", false)
	)
	assert_true(internet_perm, "Android preset must enable permissions/internet=true")

	var raw_presets: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	assert_false(
		raw_presets.contains("keystore/release="),
		"export_presets.cfg must remain secret-free",
	)
	return true


func test_semver_parsing_and_comparison() -> bool:
	var checker_script: GDScript = _load_checker_script()
	assert_not_null(checker_script, "UpdateChecker script must exist")
	if checker_script == null:
		return true

	var parsed_plain: PackedInt32Array = (
		checker_script.call(&"parse_semver", "1.0.0") as PackedInt32Array
	)
	assert_eq(parsed_plain, PackedInt32Array([1, 0, 0]), "parse_semver parses 1.0.0")

	var parsed_v: PackedInt32Array = (
		checker_script.call(&"parse_semver", "v1.2.3") as PackedInt32Array
	)
	assert_eq(parsed_v, PackedInt32Array([1, 2, 3]), "parse_semver parses v1.2.3")

	var parsed_upper_v: PackedInt32Array = (
		checker_script.call(&"parse_semver", "V2.10.4") as PackedInt32Array
	)
	assert_eq(parsed_upper_v, PackedInt32Array([2, 10, 4]), "parse_semver parses V2.10.4")

	for bad_ver: String in ["", "1.2", "1.2.3-rc1", "abc", "-1.0.0", "1.0.0.1"]:
		var bad_parsed: PackedInt32Array = (
			checker_script.call(&"parse_semver", bad_ver) as PackedInt32Array
		)
		assert_eq(bad_parsed.size(), 0, "parse_semver must reject invalid tag: %s" % bad_ver)

	assert_true(
		bool(checker_script.call(&"is_newer_version", "1.0.0", "v1.1.0")),
		"1.0.0 -> v1.1.0 is newer",
	)
	assert_true(
		bool(checker_script.call(&"is_newer_version", "1.0.0", "1.0.1")),
		"1.0.0 -> 1.0.1 is newer",
	)
	assert_true(
		bool(checker_script.call(&"is_newer_version", "1.9.9", "2.0.0")),
		"1.9.9 -> 2.0.0 is newer",
	)
	assert_false(
		bool(checker_script.call(&"is_newer_version", "1.0.0", "v1.0.0")),
		"1.0.0 -> v1.0.0 is equal, not newer",
	)
	assert_false(
		bool(checker_script.call(&"is_newer_version", "1.2.0", "v1.1.9")),
		"1.2.0 -> v1.1.9 is older, not newer",
	)
	assert_false(
		bool(checker_script.call(&"is_newer_version", "1.0.0", "v1.1.0-beta.1")),
		"Pre-release version must not count as newer stable release",
	)
	return true


func test_release_payload_evaluation_and_url_security() -> bool:
	var checker_script: GDScript = _load_checker_script()
	assert_not_null(checker_script, "UpdateChecker script must exist")
	if checker_script == null:
		return true

	var valid_payload: String = (
		JSON
		. stringify(
			{
				"tag_name": "v1.2.0",
				"name": "SpellRun v1.2.0",
				"draft": false,
				"prerelease": false,
				"html_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
			}
		)
	)
	var ok_res: Dictionary = (
		checker_script.call(&"evaluate_release_payload", valid_payload, "1.0.0") as Dictionary
	)
	assert_true(bool(ok_res.get("has_update", false)), "Valid newer release yields has_update=true")
	assert_eq(String(ok_res.get("latest_version", "")), "1.2.0", "latest_version normalised")
	assert_eq(
		String(ok_res.get("release_url", "")),
		"https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
		"release_url preserved",
	)

	var draft_payload: String = (
		JSON
		. stringify(
			{
				"tag_name": "v1.2.0",
				"draft": true,
				"prerelease": false,
				"html_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
			}
		)
	)
	assert_false(
		bool(
			(
				(
					checker_script.call(&"evaluate_release_payload", draft_payload, "1.0.0")
					as Dictionary
				)
				. get("has_update", false)
			)
		),
		"Draft release must be ignored",
	)

	var pre_payload: String = (
		JSON
		. stringify(
			{
				"tag_name": "v1.2.0",
				"draft": false,
				"prerelease": true,
				"html_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
			}
		)
	)
	assert_false(
		bool(
			(
				(
					checker_script.call(&"evaluate_release_payload", pre_payload, "1.0.0")
					as Dictionary
				)
				. get("has_update", false)
			)
		),
		"Prerelease must be ignored",
	)

	var unsafe_urls: Array[String] = [
		"http://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
		"https://evil.example/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
		"https://github.com/OtherUser/spellrun/releases/tag/v1.2.0",
		"https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0\nmalicious",
		"",
	]
	for bad_url: String in unsafe_urls:
		assert_false(
			bool(checker_script.call(&"is_allowed_release_url", bad_url)),
			"Unsafe URL rejected: %s" % bad_url,
		)
		var bad_url_payload: String = (
			JSON
			. stringify(
				{
					"tag_name": "v1.2.0",
					"draft": false,
					"prerelease": false,
					"html_url": bad_url,
				}
			)
		)
		assert_false(
			bool(
				(
					(
						checker_script.call(&"evaluate_release_payload", bad_url_payload, "1.0.0")
						as Dictionary
					)
					. get("has_update", false)
				)
			),
			"Payload with unsafe URL must fail cleanly: %s" % bad_url,
		)

	for bad_json: String in ["", "{not valid json", "[]", "null"]:
		assert_false(
			bool(
				(
					(
						checker_script.call(&"evaluate_release_payload", bad_json, "1.0.0")
						as Dictionary
					)
					. get("has_update", false)
				)
			),
			"Malformed JSON must fail silently: %s" % bad_json,
		)

	var raw_bytes: PackedByteArray = valid_payload.to_utf8_buffer()
	for err_code: int in [403, 404, 500]:
		var http_err: Dictionary = (
			(
				checker_script
				. call(
					&"handle_http_result",
					HTTPRequest.RESULT_SUCCESS,
					err_code,
					raw_bytes,
					"1.0.0",
				)
			)
			as Dictionary
		)
		assert_false(
			bool(http_err.get("has_update", false)),
			"HTTP %d must fail silently" % err_code,
		)

	var timeout_res: Dictionary = (
		(
			checker_script
			. call(
				&"handle_http_result",
				HTTPRequest.RESULT_TIMEOUT,
				0,
				raw_bytes,
				"1.0.0",
			)
		)
		as Dictionary
	)
	assert_false(
		bool(timeout_res.get("has_update", false)),
		"Network timeout must fail silently",
	)
	return true


func test_update_prompt_dialog_actions_and_url_guard() -> bool:
	assert_true(
		ResourceLoader.exists(UPDATE_DIALOG_SCENE_PATH),
		"UpdatePromptDialog scene must exist at res://features/update_checker/update_prompt_dialog.tscn",
	)
	if not ResourceLoader.exists(UPDATE_DIALOG_SCENE_PATH):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var packed: PackedScene = load(UPDATE_DIALOG_SCENE_PATH) as PackedScene
	var dialog: Control = packed.instantiate() as Control
	assert_not_null(dialog, "UpdatePromptDialog must instantiate cleanly")
	if dialog == null:
		return true
	tree.root.add_child(dialog)
	await tree.process_frame

	assert_false(dialog.visible, "UpdatePromptDialog starts hidden")

	var opened_urls: Array[String] = []
	var dismiss_count: Array[int] = [0]
	dialog.set(
		&"url_opener",
		func(url: String) -> int:
			opened_urls.append(url)
			return OK
	)
	var dismiss_cb: Callable = func() -> void: dismiss_count[0] += 1
	dialog.connect(&"dismissed", dismiss_cb)

	var rejected: bool = bool(
		(
			dialog
			. call(
				&"show_update",
				{
					"current_version": "1.0.0",
					"latest_version": "1.2.0",
					"release_url": "https://evil.example/bad.apk",
				},
			)
		)
	)
	assert_false(rejected, "Dialog must reject unsafe URL")
	assert_false(dialog.visible, "Dialog remains hidden on unsafe URL")

	var shown: bool = bool(
		(
			dialog
			. call(
				&"show_update",
				{
					"current_version": "1.0.0",
					"latest_version": "1.2.0",
					"release_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
				},
			)
		)
	)
	assert_true(shown, "Dialog must accept valid GitHub release info")
	assert_true(dialog.visible, "Dialog must become visible")

	var msg_label: Label = dialog.get(&"message_label") as Label
	if msg_label != null:
		assert_true(msg_label.text.contains("1.2.0"), "Dialog message must show latest version")
		assert_true(msg_label.text.contains("1.0.0"), "Dialog message must show current version")

	var update_btn: Button = dialog.get(&"update_button") as Button
	var later_btn: Button = dialog.get(&"later_button") as Button
	assert_not_null(update_btn, "Dialog must expose update_button")
	assert_not_null(later_btn, "Dialog must expose later_button")

	if update_btn != null:
		update_btn.pressed.emit()
		assert_eq(opened_urls.size(), 1, "Pressing Update must call url_opener once")
		if opened_urls.size() == 1:
			assert_eq(
				opened_urls[0],
				"https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
				"Opened URL must match verified release URL",
			)
		assert_false(dialog.visible, "Dialog hides after pressing Update")

	(
		dialog
		. call(
			&"show_update",
			{
				"current_version": "1.0.0",
				"latest_version": "1.2.0",
				"release_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
			},
		)
	)
	if later_btn != null:
		later_btn.pressed.emit()
		assert_eq(dismiss_count[0], 1, "Pressing Later must emit dismissed once")
		assert_eq(opened_urls.size(), 1, "Pressing Later must not open any URL")
		assert_false(dialog.visible, "Dialog hides after pressing Later")

	dialog.disconnect(&"dismissed", dismiss_cb)
	dialog.queue_free()
	await tree.process_frame
	return true


func test_hub_and_main_once_per_launch_dismissal_flow() -> bool:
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

	var checker: Node = main_node.get(&"update_checker") as Node
	assert_not_null(checker, "Main must create update_checker on startup")
	var hub: Node = main_node.call(&"get_active_scene") as Node
	var dialog: Control = hub.get(&"update_dialog") as Control if hub != null else null
	assert_not_null(dialog, "HubScreen must embed update_dialog")
	if checker == null or hub == null or dialog == null:
		main_node.queue_free()
		await tree.process_frame
		_cleanup_test_save()
		return true

	(
		checker
		. emit_signal(
			&"update_available",
			{
				"has_update": true,
				"current_version": "1.0.0",
				"latest_version": "1.2.0",
				"release_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
			},
		)
	)
	await tree.process_frame
	assert_true(dialog.visible, "Hub update_dialog must show when Main receives update_available")

	var later_btn: Button = dialog.get(&"later_button") as Button
	if later_btn != null:
		later_btn.pressed.emit()
	await tree.process_frame
	assert_false(dialog.visible, "Dialog hides when Later is clicked")

	GameEvents.stage_requested.emit(1)
	await tree.process_frame
	await tree.process_frame
	GameEvents.hub_requested.emit()
	await tree.process_frame
	await tree.process_frame

	var returned_hub: Node = main_node.call(&"get_active_scene") as Node
	var returned_dialog: Control = (
		returned_hub.get(&"update_dialog") as Control if returned_hub != null else null
	)
	assert_not_null(returned_dialog, "Returned HubScreen must have update_dialog")
	if returned_dialog != null:
		assert_false(
			returned_dialog.visible,
			"Dismissed update prompt must stay hidden for the rest of the same launch",
		)

	main_node.queue_free()
	await tree.process_frame
	_cleanup_test_save()
	return true


func test_update_prompt_dialog_layout_and_touch_targets() -> bool:
	var hub_packed: PackedScene = load(HUB_SCENE_PATH) as PackedScene
	assert_not_null(hub_packed, "HubScreen must load for modal layout check")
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
		if hub.has_method(&"show_update_prompt"):
			(
				hub
				. call(
					&"show_update_prompt",
					{
						"current_version": "1.0.0",
						"latest_version": "1.2.0",
						"release_url":
						"https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.0",
					},
				)
			)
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

		var dialog: Control = hub.get(&"update_dialog") as Control
		assert_not_null(dialog, "HubScreen must embed update_dialog for layout test")
		if dialog != null:
			var update_btn: Button = dialog.get(&"update_button") as Button
			var later_btn: Button = dialog.get(&"later_button") as Button
			if update_btn != null:
				assert_true(
					update_btn.size.x >= 48.0 and update_btn.size.y >= 48.0,
					"UpdateButton must be >= 48x48px at %s" % str(vp_size),
				)
			if later_btn != null:
				assert_true(
					later_btn.size.x >= 48.0 and later_btn.size.y >= 48.0,
					"LaterButton must be >= 48x48px at %s" % str(vp_size),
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
