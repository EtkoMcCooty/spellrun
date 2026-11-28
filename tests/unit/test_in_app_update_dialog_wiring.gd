extends TestSuite

const NATIVE_BRIDGE_PATH: String = "res://features/update_checker/native_updater_bridge.gd"
const UPDATE_DIALOG_SCENE_PATH: String = "res://features/update_checker/update_prompt_dialog.tscn"
const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const MAIN_SCENE_PATH: String = "res://main.tscn"
const TEST_SAVE_PATH: String = "user://test_in_app_updater_save.json"
const TEST_BRIDGE_DIR: String = "user://test_updates_dialog_bridge"


class MockDialogUpdaterPlugin:
	extends RefCounted
	var install_permission_granted: bool = true
	var opened_settings_count: int = 0
	var install_calls: Array[String] = []
	var install_result: bool = true

	# gdlint: ignore=function-name
	func canRequestPackageInstalls() -> bool:
		return install_permission_granted

	# gdlint: ignore=function-name
	func openInstallPermissionSettings() -> bool:
		opened_settings_count += 1
		return true

	# gdlint: ignore=function-name
	func installApk(apk_path: String) -> bool:
		install_calls.append(apk_path)
		return install_result


func _cleanup_user_dir(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir != null:
		for file_name: String in dir.get_files():
			DirAccess.remove_absolute("%s/%s" % [dir_path, file_name])
	DirAccess.remove_absolute(dir_path)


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


func _is_inside_scroll_container(ctrl: Control) -> bool:
	var parent_node: Node = ctrl.get_parent()
	while parent_node != null:
		if parent_node is ScrollContainer:
			return true
		parent_node = parent_node.get_parent()
	return false


func test_update_prompt_dialog_in_app_states_and_layout() -> bool:
	assert_true(
		ResourceLoader.exists(NATIVE_BRIDGE_PATH),
		"NativeUpdaterBridge required for dialog integration",
	)
	if not ResourceLoader.exists(NATIVE_BRIDGE_PATH):
		return true

	var bridge_script: GDScript = load(NATIVE_BRIDGE_PATH) as GDScript
	var dialog_script: GDScript = (
		load("res://features/update_checker/update_prompt_dialog.gd") as GDScript
	)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var packed: PackedScene = load(UPDATE_DIALOG_SCENE_PATH) as PackedScene
	var dialog: Control = packed.instantiate() as Control
	assert_not_null(dialog, "UpdatePromptDialog instantiates")
	if dialog == null:
		return true

	var mock_plugin := MockDialogUpdaterPlugin.new()
	mock_plugin.install_permission_granted = false
	var android_bridge: Variant = bridge_script.new(mock_plugin, "Android")
	android_bridge.set(&"allowed_updates_dir", TEST_BRIDGE_DIR)
	dialog.set(&"native_bridge", android_bridge)
	tree.root.add_child(dialog)
	await tree.process_frame

	var sha_dl_url: String = (
		"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/"
		+ "spellrun-v1.2.1.apk.sha256"
	)
	var valid_info: Dictionary = {
		"current_version": "1.2.0",
		"latest_version": "1.2.1",
		"release_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
		"apk_download_url":
		"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/spellrun-v1.2.1.apk",
		"apk_asset_name": "spellrun-v1.2.1.apk",
		"apk_size_bytes": 12000000,
		"sha256_download_url": sha_dl_url,
		"can_install_in_app": true,
	}

	assert_true(bool(dialog.call(&"show_update", valid_info)), "show_update opens PROMPT state")
	assert_eq(
		int(dialog.call(&"get_state")),
		int(dialog_script.get(&"DialogState")["PROMPT"]),
		"Dialog enters PROMPT state",
	)
	var progress_bar: ProgressBar = dialog.get(&"progress_bar") as ProgressBar
	var update_btn: Button = dialog.get(&"update_button") as Button
	var later_btn: Button = dialog.get(&"later_button") as Button
	assert_not_null(progress_bar, "Dialog exposes DownloadProgressBar")
	if progress_bar != null:
		assert_false(progress_bar.visible, "ProgressBar starts hidden in PROMPT state")
	if update_btn != null:
		assert_eq(update_btn.text, "Update Now", "Android in-app update button says Update Now")

	# Verify forged can_install_in_app=true without allowlisted asset URLs refuses in-app install
	var forged_opened: Array[String] = []
	dialog.set(
		&"url_opener",
		func(url: String) -> int:
			forged_opened.append(url)
			return OK
	)
	(
		dialog
		. call(
			&"show_update",
			{
				"current_version": "1.2.0",
				"latest_version": "1.2.1",
				"release_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
				"can_install_in_app": true,
			},
		)
	)
	if update_btn != null:
		assert_eq(
			update_btn.text,
			"Update",
			"Missing asset URLs refuse in-app mode even if can_install_in_app=true",
		)
		update_btn.pressed.emit()
	assert_eq(forged_opened.size(), 1, "Safely falls back to browser url_opener")

	# Verify cancel during DOWNLOADING state emits dismissed cleanly
	var dismiss_calls: Array[int] = [0]
	dialog.connect(&"dismissed", func() -> void: dismiss_calls[0] += 1)
	assert_true(bool(dialog.call(&"show_update", valid_info)), "Re-opens PROMPT state")
	if update_btn != null:
		update_btn.pressed.emit()
	await tree.process_frame
	assert_eq(
		int(dialog.call(&"get_state")),
		int(dialog_script.get(&"DialogState")["DOWNLOADING"]),
		"Tapping Update Now transitions to DOWNLOADING",
	)
	if progress_bar != null:
		assert_true(progress_bar.visible, "ProgressBar becomes visible during download")
	if later_btn != null:
		assert_eq(later_btn.text, "Cancel", "Secondary button becomes Cancel during download")
		later_btn.pressed.emit()
	assert_eq(dismiss_calls[0], 1, "Cancelling during download emits dismissed")
	assert_false(dialog.visible, "Dialog hides after cancel")

	# Genuine DOWNLOADING -> VERIFYING -> PERMISSION_REQUIRED -> READY_TO_INSTALL -> install flow
	DirAccess.make_dir_recursive_absolute(TEST_BRIDGE_DIR)
	var verified_apk_path: String = "%s/spellrun-v1.2.1.apk" % TEST_BRIDGE_DIR
	var wf: FileAccess = FileAccess.open(verified_apk_path, FileAccess.WRITE)
	if wf != null:
		wf.store_string("verified-apk")
		wf.close()

	assert_true(bool(dialog.call(&"show_update", valid_info)), "Re-opens PROMPT state")
	if update_btn != null:
		update_btn.pressed.emit()
	await tree.process_frame
	var dl_node: Node = dialog.get(&"downloader") as Node
	assert_not_null(dl_node, "Dialog exposes UpdateDownloader instance")
	if dl_node != null:
		dl_node.emit_signal(&"download_progress", 500, 1000, 0.5)
		dl_node.emit_signal(&"verification_started")
		assert_eq(
			int(dialog.call(&"get_state")),
			int(dialog_script.get(&"DialogState")["VERIFYING"]),
			"Dialog transitions DOWNLOADING -> VERIFYING",
		)
		dl_node.emit_signal(&"download_verified", verified_apk_path, "abc")
	await tree.process_frame

	assert_eq(
		int(dialog.call(&"get_state")),
		int(dialog_script.get(&"DialogState")["PERMISSION_REQUIRED"]),
		"Dialog enters PERMISSION_REQUIRED when Android permission is off",
	)
	if update_btn != null:
		assert_eq(update_btn.text, "Open Settings", "Prompts user to Open Settings")
		update_btn.pressed.emit()
		assert_eq(mock_plugin.opened_settings_count, 1, "Open Settings invokes native plugin")
		assert_eq(
			int(dialog.call(&"get_state")),
			int(dialog_script.get(&"DialogState")["READY_TO_INSTALL"]),
			"Moves to READY_TO_INSTALL without re-downloading",
		)
		assert_eq(update_btn.text, "Install", "Offers Install button")
		mock_plugin.install_permission_granted = true
		DirAccess.remove_absolute(verified_apk_path)
		update_btn.pressed.emit()
		assert_eq(
			String(dialog.get(&"_last_failed_mode")),
			"download",
			"missing_file resets Retry target to download instead of looping install",
		)

		var wf2: FileAccess = FileAccess.open(verified_apk_path, FileAccess.WRITE)
		if wf2 != null:
			wf2.store_string("verified-apk")
			wf2.close()
		update_btn.pressed.emit()
		assert_eq(
			int(dialog.call(&"get_state")),
			int(dialog_script.get(&"DialogState")["DOWNLOADING"]),
			"Tapping Retry after missing_file restarts download",
		)

	# Simulate download error during DOWNLOADING -> retryable ERROR state
	if dl_node != null:
		dl_node.emit_signal(&"download_failed", "sha256_mismatch", "Checksum mismatch")
	await tree.process_frame
	assert_true(dialog.visible, "Dialog remains visible on download error")
	assert_eq(
		int(dialog.call(&"get_state")),
		int(dialog_script.get(&"DialogState")["ERROR"]),
		"Dialog transitions DOWNLOADING -> ERROR",
	)
	if update_btn != null:
		assert_eq(update_btn.text, "Retry", "Error state offers Retry button")

	# Manual check informational states & Check Again signal
	var manual_checks: Array[int] = [0]
	dialog.connect(&"manual_check_requested", func() -> void: manual_checks[0] += 1)
	dialog.call(&"show_checking")
	assert_true(dialog.visible, "show_checking displays dialog")
	dialog.call(&"show_up_to_date", "1.2.0")
	assert_true(dialog.visible, "show_up_to_date displays dialog")
	if update_btn != null:
		assert_eq(update_btn.text, "Check Again", "Up to Date exposes Check Again button")
		update_btn.pressed.emit()
		assert_eq(manual_checks[0], 1, "Check Again emits manual_check_requested")
	dialog.call(&"show_check_error", "Offline")
	assert_true(dialog.visible, "show_check_error displays dialog")

	# Non-Android fallback still uses url_opener
	var opened_urls: Array[String] = []
	dialog.set(&"native_bridge", bridge_script.new(null, "Windows"))
	dialog.set(
		&"url_opener",
		func(url: String) -> int:
			opened_urls.append(url)
			return OK
	)
	dialog.call(&"show_update", valid_info)
	if update_btn != null:
		update_btn.pressed.emit()
	assert_eq(opened_urls.size(), 1, "Non-Android platform falls back to browser url_opener")

	dialog.queue_free()
	await tree.process_frame
	_cleanup_user_dir(TEST_BRIDGE_DIR)
	return true


func test_hub_manual_updates_button_layout_and_main_wiring() -> bool:
	_cleanup_test_save()
	var hub_packed: PackedScene = load(HUB_SCENE_PATH) as PackedScene
	assert_not_null(hub_packed, "HubScreen must load")
	if hub_packed == null:
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for vp_size: Vector2i in [Vector2i(1280, 720), Vector2i(1536, 720)]:
		var vp := SubViewport.new()
		vp.size = vp_size
		tree.root.add_child(vp)

		var hub: Control = hub_packed.instantiate() as Control
		vp.add_child(hub)
		await tree.process_frame
		await tree.process_frame

		var updates_btn: Button = hub.get(&"updates_button") as Button
		assert_not_null(updates_btn, "HubScreen exposes updates_button at %s" % str(vp_size))
		if updates_btn != null:
			assert_true(updates_btn.visible, "Updates button is visible")
			assert_true(
				updates_btn.size.x >= 48.0 and updates_btn.size.y >= 48.0,
				"Updates button meets >= 48x48px touch target at %s" % str(vp_size),
			)

		if hub.has_method(&"show_update_prompt"):
			var sha_layout_url: String = (
				"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/"
				+ "spellrun-v1.2.1.apk.sha256"
			)
			var apk_layout_url: String = (
				"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/"
				+ "spellrun-v1.2.1.apk"
			)
			(
				hub
				. call(
					&"show_update_prompt",
					{
						"current_version": "1.2.0",
						"latest_version": "1.2.1",
						"release_url":
						"https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
						"apk_download_url": apk_layout_url,
						"apk_asset_name": "spellrun-v1.2.1.apk",
						"sha256_download_url": sha_layout_url,
						"can_install_in_app": true,
					},
				)
			)
		var dialog: Control = hub.get(&"update_dialog") as Control
		if dialog != null:
			dialog.call(&"_start_in_app_download")
			var dl_node: Node = dialog.get(&"downloader") as Node
			if dl_node != null:
				dl_node.emit_signal(&"download_progress", 400, 1000, 0.4)
		await tree.process_frame
		await tree.process_frame

		var screen_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		for node: Node in hub.find_children("*", "Control", true, false):
			var ctrl: Control = node as Control
			if ctrl == null or not ctrl.is_visible_in_tree():
				continue
			if _is_inside_scroll_container(ctrl):
				continue
			assert_true(
				screen_rect.encloses(ctrl.get_global_rect()),
				"%s must fit within %s" % [hub.get_path_to(ctrl), str(vp_size)],
			)

		vp.queue_free()
		await tree.process_frame

	# Verify Main manual check vs silent background check wiring
	var packed_main: PackedScene = load(MAIN_SCENE_PATH) as PackedScene
	var main_node: Node = packed_main.instantiate()
	var mgr: Node = main_node.get_node_or_null("SaveManager")
	if mgr != null:
		mgr.set(&"save_path", TEST_SAVE_PATH)
	tree.root.add_child(main_node)
	await tree.process_frame

	var checker: Node = main_node.get(&"update_checker") as Node
	var active_hub: Node = main_node.call(&"get_active_scene") as Node
	var main_dialog: Control = (
		active_hub.get(&"update_dialog") as Control if active_hub != null else null
	)
	var hub_updates_btn: Button = (
		active_hub.get(&"updates_button") as Button if active_hub != null else null
	)
	if checker != null and active_hub != null and main_dialog != null and hub_updates_btn != null:
		# Startup update dismissed, then manual check re-presents available update cleanly
		(
			checker
			. emit_signal(
				&"update_available",
				{
					"has_update": true,
					"status": "update_available",
					"current_version": "1.2.0",
					"latest_version": "1.2.1",
					"release_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
				},
			)
		)
		await tree.process_frame
		assert_true(main_dialog.visible, "Startup update prompt appears")
		var later_btn: Button = main_dialog.get(&"later_button") as Button
		if later_btn != null:
			later_btn.pressed.emit()
		await tree.process_frame
		assert_false(main_dialog.visible, "Startup prompt dismisses cleanly")

		# Simulate manual check in-flight followed by manual update_available outcome
		main_node.set(&"_manual_check_pending", true)
		(
			checker
			. emit_signal(
				&"check_completed",
				{
					"has_update": true,
					"status": "update_available",
					"is_manual": true,
					"current_version": "1.2.0",
					"latest_version": "1.2.1",
					"release_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
				},
			)
		)
		await tree.process_frame
		assert_true(
			main_dialog.visible,
			"Manual check re-presents update prompt even after startup dismissal",
		)
		main_dialog.emit_signal(&"install_launched", "user://updates/spellrun-v1.2.1.apk")
		await tree.process_frame
		assert_true(
			bool(main_node.get(&"_update_prompt_dismissed")),
			"install_launched marks session update prompt handled symmetrically",
		)

		# Dismissing CHECKING suppresses a late manual completion
		hub_updates_btn.pressed.emit()
		await tree.process_frame
		main_node.set(&"_manual_check_pending", true)
		main_dialog.call(&"dismiss")
		await tree.process_frame
		(
			checker
			. emit_signal(
				&"check_completed",
				{
					"has_update": false,
					"status": "error",
					"is_manual": true,
					"current_version": "1.2.0",
				},
			)
		)
		await tree.process_frame
		assert_false(
			main_dialog.visible,
			"Dismissed manual check suppresses late completion popup",
		)

		# Manual error surfaces ERROR dialog
		main_node.set(&"_manual_check_pending", true)
		(
			checker
			. emit_signal(
				&"check_completed",
				{
					"has_update": false,
					"status": "error",
					"is_manual": true,
					"current_version": "1.2.0",
				},
			)
		)
		await tree.process_frame
		assert_true(main_dialog.visible, "Manual check failure opens Update Check Failed dialog")
		if later_btn != null:
			later_btn.pressed.emit()
		await tree.process_frame

		(
			checker
			. emit_signal(
				&"check_completed",
				{
					"has_update": false,
					"status": "error",
					"is_manual": false,
					"current_version": "1.2.0",
				},
			)
		)
		await tree.process_frame
		assert_false(
			main_dialog.visible,
			"Background startup error must remain silent with no dialog",
		)

	main_node.queue_free()
	await tree.process_frame
	_cleanup_test_save()
	return true
