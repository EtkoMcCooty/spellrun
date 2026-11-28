extends TestSuite

const UPDATE_CHECKER_PATH: String = "res://features/update_checker/update_checker.gd"
const UPDATE_DOWNLOADER_PATH: String = "res://features/update_checker/update_downloader.gd"
const NATIVE_BRIDGE_PATH: String = "res://features/update_checker/native_updater_bridge.gd"
const UPDATE_DIALOG_SCENE_PATH: String = "res://features/update_checker/update_prompt_dialog.tscn"
const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const MAIN_SCENE_PATH: String = "res://main.tscn"
const TEST_SAVE_PATH: String = "user://test_in_app_updater_save.json"
const TEST_UPDATES_DIR: String = "user://test_updates_unit"
const TEST_BRIDGE_DIR: String = "user://test_updates_bridge"


class MockAndroidUpdaterPlugin:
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


func test_update_checker_parses_apk_and_sha256_assets_and_enforces_allowlist() -> bool:
	var checker_script: GDScript = load(UPDATE_CHECKER_PATH) as GDScript
	assert_not_null(checker_script, "UpdateChecker script must exist")
	if checker_script == null:
		return true

	var apk_url: String = (
		"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/" + "spellrun-v1.2.1.apk"
	)
	var sha_url: String = (
		"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/"
		+ "spellrun-v1.2.1.apk.sha256"
	)
	var full_payload: String = (
		JSON
		. stringify(
			{
				"tag_name": "v1.2.1",
				"name": "SpellRun v1.2.1",
				"draft": false,
				"prerelease": false,
				"html_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
				"assets":
				[
					{
						"name": "spellrun-v1.2.1.apk",
						"size": 24576000,
						"browser_download_url": apk_url,
					},
					{
						"name": "spellrun-v1.2.1.apk.sha256",
						"size": 88,
						"browser_download_url": sha_url,
					},
				],
			}
		)
	)
	var ok_res: Dictionary = (
		checker_script.call(&"evaluate_release_payload", full_payload, "1.2.0") as Dictionary
	)
	assert_true(bool(ok_res.get("has_update", false)), "Valid newer release has_update=true")
	assert_eq(String(ok_res.get("status", "")), "update_available", "Status is update_available")
	assert_eq(String(ok_res.get("apk_download_url", "")), apk_url, "Parses allowlisted APK URL")
	assert_eq(String(ok_res.get("apk_asset_name", "")), "spellrun-v1.2.1.apk", "Parses APK name")
	assert_eq(int(ok_res.get("apk_size_bytes", 0)), 24576000, "Parses APK byte size")
	assert_eq(String(ok_res.get("sha256_download_url", "")), sha_url, "Parses SHA-256 asset URL")
	assert_true(
		bool(ok_res.get("can_install_in_app", false)),
		"Release with valid .apk and .sha256 enables in-app install",
	)

	var bad_asset_payload: String = (
		JSON
		. stringify(
			{
				"tag_name": "v1.2.1",
				"draft": false,
				"prerelease": false,
				"html_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
				"assets":
				[
					{
						"name": "spellrun-v1.2.1.apk",
						"size": 1000,
						"browser_download_url": "https://evil.example/spellrun-v1.2.1.apk",
					},
					{
						"name": "spellrun-v1.2.1.apk.sha256",
						"size": 88,
						"browser_download_url": sha_url,
					},
				],
			}
		)
	)
	var bad_asset_res: Dictionary = (
		checker_script.call(&"evaluate_release_payload", bad_asset_payload, "1.2.0") as Dictionary
	)
	assert_true(
		bool(bad_asset_res.get("has_update", false)),
		"Release notification can still point to safe html_url when asset URL is off-domain",
	)
	assert_eq(
		String(bad_asset_res.get("apk_download_url", "")),
		"",
		"Off-domain APK download URL must be stripped",
	)
	assert_false(
		bool(bad_asset_res.get("can_install_in_app", true)),
		"Off-domain APK disables in-app install",
	)

	var no_sha_payload: String = (
		JSON
		. stringify(
			{
				"tag_name": "v1.2.1",
				"draft": false,
				"prerelease": false,
				"html_url": "https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
				"assets":
				[
					{
						"name": "spellrun-v1.2.1.apk",
						"size": 1000,
						"browser_download_url": apk_url,
					},
				],
			}
		)
	)
	var no_sha_res: Dictionary = (
		checker_script.call(&"evaluate_release_payload", no_sha_payload, "1.2.0") as Dictionary
	)
	assert_false(
		bool(no_sha_res.get("can_install_in_app", true)),
		"Missing .sha256 disables in-app install",
	)

	var up_to_date_res: Dictionary = (
		checker_script.call(&"evaluate_release_payload", full_payload, "1.2.1") as Dictionary
	)
	assert_false(bool(up_to_date_res.get("has_update", true)), "Equal version has no update")
	assert_eq(
		String(up_to_date_res.get("status", "")),
		"up_to_date",
		"Equal version sets status=up_to_date",
	)

	var error_res: Dictionary = (
		checker_script.call(&"evaluate_release_payload", "{broken", "1.2.1") as Dictionary
	)
	assert_eq(String(error_res.get("status", "")), "error", "Malformed JSON sets status=error")

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var checker: Node = checker_script.new() as Node
	tree.root.add_child(checker)
	var completed_events: Array[Dictionary] = []
	checker.connect(
		&"check_completed", func(outcome: Dictionary) -> void: completed_events.append(outcome)
	)
	checker.call(&"check_for_updates", false, false)
	checker.call(&"check_for_updates", false, true)
	assert_eq(completed_events.size(), 2, "Manual check runs even after startup check in headless")
	if completed_events.size() == 2:
		assert_false(
			bool(completed_events[0].get("is_manual", true)), "Startup check marks is_manual=false"
		)
		assert_true(
			bool(completed_events[1].get("is_manual", false)), "Manual check marks is_manual=true"
		)
	checker.queue_free()
	await tree.process_frame
	return true


func test_update_downloader_security_sha256_and_cleanup() -> bool:
	_cleanup_user_dir(TEST_UPDATES_DIR)
	assert_true(
		ResourceLoader.exists(UPDATE_DOWNLOADER_PATH),
		"UpdateDownloader script must exist at res://features/update_checker/update_downloader.gd",
	)
	if not ResourceLoader.exists(UPDATE_DOWNLOADER_PATH):
		return true

	var dl_script: GDScript = load(UPDATE_DOWNLOADER_PATH) as GDScript
	assert_not_null(dl_script, "UpdateDownloader script must load cleanly")
	if dl_script == null:
		return true

	var valid_dl: String = (
		"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/" + "spellrun-v1.2.1.apk"
	)
	assert_true(
		bool(dl_script.call(&"is_allowed_download_url", valid_dl)),
		"Accepts HTTPS release download URL on EtkoMcCooty/spellrun",
	)
	for bad_url: String in [
		"http://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/spellrun.apk",
		"https://evil.example/EtkoMcCooty/spellrun/releases/download/v1.2.1/spellrun.apk",
		"https://github.com/EtkoMcCooty/spellrun/releases/download/../evil.apk",
		"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/spellrun.apk\n",
		"",
	]:
		assert_false(
			bool(dl_script.call(&"is_allowed_download_url", bad_url)),
			"Rejects unsafe download URL: %s" % bad_url,
		)

	assert_true(
		bool(dl_script.call(&"is_safe_apk_filename", "spellrun-v1.2.1.apk")),
		"Accepts flat safe .apk filename",
	)
	for bad_name: String in ["../evil.apk", "sub/app.apk", "app\\evil.apk", "payload.exe", ""]:
		assert_false(
			bool(dl_script.call(&"is_safe_apk_filename", bad_name)),
			"Rejects unsafe filename: %s" % bad_name,
		)

	var sample_hex: String = "0123456789ABCDEF0123456789abcdef0123456789abcdef0123456789abcdef"
	var lower_hex: String = sample_hex.to_lower()
	assert_eq(
		String(
			(
				dl_script
				. call(
					&"parse_sha256_text",
					"%s  spellrun-v1.2.1.apk\n" % sample_hex,
					"spellrun-v1.2.1.apk",
				)
			)
		),
		lower_hex,
		"Parses GNU sha256sum line and normalises lowercase hex",
	)
	assert_eq(
		String(
			(
				dl_script
				. call(
					&"parse_sha256_text",
					"%s *spellrun-v1.2.1.apk" % lower_hex,
					"spellrun-v1.2.1.apk",
				)
			)
		),
		lower_hex,
		"Parses binary-mode sha256sum line",
	)
	assert_eq(
		String(dl_script.call(&"parse_sha256_text", lower_hex, "spellrun-v1.2.1.apk")),
		lower_hex,
		"Parses bare 64-char hex checksum",
	)
	assert_eq(
		String(
			dl_script.call(&"parse_sha256_text", "%s  other.apk" % lower_hex, "spellrun-v1.2.1.apk")
		),
		"",
		"Rejects sha256sum belonging to a different asset filename",
	)
	assert_eq(
		String(dl_script.call(&"parse_sha256_text", "nothex", "spellrun-v1.2.1.apk")),
		"",
		"Rejects malformed checksum text",
	)

	DirAccess.make_dir_recursive_absolute(TEST_UPDATES_DIR)
	var apk_path: String = "%s/spellrun-v1.2.1.apk" % TEST_UPDATES_DIR
	var test_bytes: PackedByteArray = "SpellRun test APK payload bytes".to_utf8_buffer()
	var wf: FileAccess = FileAccess.open(apk_path, FileAccess.WRITE)
	assert_not_null(wf, "Temp APK file opens for writing")
	if wf != null:
		wf.store_buffer(test_bytes)
		wf.flush()
		wf.close()

	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(test_bytes)
	var expected_digest: String = ctx.finish().hex_encode()

	var computed_digest: String = String(dl_script.call(&"compute_file_sha256", apk_path))
	assert_eq(computed_digest, expected_digest, "compute_file_sha256 matches HashingContext")

	var ok_verify: Dictionary = (
		dl_script.call(&"verify_apk_checksum", apk_path, expected_digest, TEST_UPDATES_DIR, 4096)
		as Dictionary
	)
	assert_true(bool(ok_verify.get("ok", false)), "Matching SHA-256 verifies cleanly")

	var bad_hash_verify: Dictionary = (
		dl_script.call(&"verify_apk_checksum", apk_path, lower_hex, TEST_UPDATES_DIR, 4096)
		as Dictionary
	)
	assert_false(bool(bad_hash_verify.get("ok", true)), "Mismatched SHA-256 must fail")

	var oversize_verify: Dictionary = (
		dl_script.call(&"verify_apk_checksum", apk_path, expected_digest, TEST_UPDATES_DIR, 4)
		as Dictionary
	)
	assert_false(bool(oversize_verify.get("ok", true)), "Oversized APK must fail")

	var outside_verify: Dictionary = (
		(
			dl_script
			. call(
				&"verify_apk_checksum",
				"user://outside_spellrun.apk",
				expected_digest,
				TEST_UPDATES_DIR,
				4096,
			)
		)
		as Dictionary
	)
	assert_false(bool(outside_verify.get("ok", true)), "Path outside updates dir must fail")

	var keep_path: String = "%s/keep.apk" % TEST_UPDATES_DIR
	var tmp_path: String = "%s/partial.apk.tmp" % TEST_UPDATES_DIR
	var kf: FileAccess = FileAccess.open(keep_path, FileAccess.WRITE)
	if kf != null:
		kf.store_string("keep")
		kf.close()
	var tf: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if tf != null:
		tf.store_string("tmp")
		tf.close()

	var removed_count: int = int(
		dl_script.call(&"cleanup_stale_updates", TEST_UPDATES_DIR, "keep.apk")
	)
	assert_eq(removed_count, 2, "Cleanup removes stale .apk and .tmp files")
	assert_false(FileAccess.file_exists(apk_path), "Old APK removed")
	assert_false(FileAccess.file_exists(tmp_path), "Old partial .tmp removed")
	assert_true(FileAccess.file_exists(keep_path), "Preserved keep.apk remains intact")

	_cleanup_user_dir(TEST_UPDATES_DIR)
	return true


func test_native_updater_bridge_android_permission_and_fallback() -> bool:
	_cleanup_user_dir(TEST_BRIDGE_DIR)
	assert_true(
		ResourceLoader.exists(NATIVE_BRIDGE_PATH),
		"NativeUpdaterBridge script must exist at res://features/update_checker/native_updater_bridge.gd",
	)
	if not ResourceLoader.exists(NATIVE_BRIDGE_PATH):
		return true

	var bridge_script: GDScript = load(NATIVE_BRIDGE_PATH) as GDScript
	assert_not_null(bridge_script, "NativeUpdaterBridge must load cleanly")
	if bridge_script == null:
		return true

	DirAccess.make_dir_recursive_absolute(TEST_BRIDGE_DIR)
	var apk_path: String = "%s/test.apk" % TEST_BRIDGE_DIR
	var wf: FileAccess = FileAccess.open(apk_path, FileAccess.WRITE)
	if wf != null:
		wf.store_string("apk")
		wf.close()

	var mock_plugin := MockAndroidUpdaterPlugin.new()
	var android_bridge: Variant = bridge_script.new(mock_plugin, "Android")
	assert_true(
		bool(android_bridge.call(&"is_native_installer_available")),
		"Android bridge with plugin reports native installer available",
	)
	assert_true(
		bool(android_bridge.call(&"can_request_package_installs")),
		"Reports permission granted when mock plugin returns true",
	)

	var launch_res: Dictionary = android_bridge.call(&"install_apk", apk_path) as Dictionary
	assert_true(bool(launch_res.get("ok", false)), "Granted permission launches native installApk")
	assert_eq(String(launch_res.get("code", "")), "launched", "Result code is launched")
	assert_eq(mock_plugin.install_calls.size(), 1, "installApk invoked once")
	if mock_plugin.install_calls.size() == 1:
		assert_eq(
			mock_plugin.install_calls[0],
			ProjectSettings.globalize_path(apk_path),
			"installApk receives globalised OS path",
		)

	mock_plugin.install_permission_granted = false
	var denied_res: Dictionary = android_bridge.call(&"install_apk", apk_path) as Dictionary
	assert_false(bool(denied_res.get("ok", true)), "Denied permission blocks installApk")
	assert_eq(
		String(denied_res.get("code", "")),
		"permission_required",
		"Denied permission returns permission_required",
	)
	assert_eq(mock_plugin.install_calls.size(), 1, "installApk not called when permission missing")
	assert_true(
		bool(android_bridge.call(&"open_install_permission_settings")),
		"Opens Android permission settings",
	)
	assert_eq(mock_plugin.opened_settings_count, 1, "Settings opener called once")

	var desktop_bridge: Variant = bridge_script.new(mock_plugin, "Windows")
	assert_false(
		bool(desktop_bridge.call(&"is_native_installer_available")),
		"Non-Android OS reports native installer unavailable",
	)
	var unavailable_res: Dictionary = desktop_bridge.call(&"install_apk", apk_path) as Dictionary
	assert_false(bool(unavailable_res.get("ok", true)), "Desktop bridge refuses APK install")
	assert_eq(
		String(unavailable_res.get("code", "")),
		"unavailable",
		"Unavailable bridge returns code=unavailable",
	)

	_cleanup_user_dir(TEST_BRIDGE_DIR)
	return true


func test_update_prompt_dialog_in_app_states_and_layout() -> bool:
	assert_true(
		ResourceLoader.exists(NATIVE_BRIDGE_PATH),
		"NativeUpdaterBridge required for dialog integration",
	)
	if not ResourceLoader.exists(NATIVE_BRIDGE_PATH):
		return true

	var bridge_script: GDScript = load(NATIVE_BRIDGE_PATH) as GDScript
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var packed: PackedScene = load(UPDATE_DIALOG_SCENE_PATH) as PackedScene
	var dialog: Control = packed.instantiate() as Control
	assert_not_null(dialog, "UpdatePromptDialog instantiates")
	if dialog == null:
		return true

	var mock_plugin := MockAndroidUpdaterPlugin.new()
	mock_plugin.install_permission_granted = false
	var android_bridge: Variant = bridge_script.new(mock_plugin, "Android")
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
	var progress_bar: ProgressBar = dialog.get(&"progress_bar") as ProgressBar
	var update_btn: Button = dialog.get(&"update_button") as Button
	var later_btn: Button = dialog.get(&"later_button") as Button
	assert_not_null(progress_bar, "Dialog exposes DownloadProgressBar")
	if progress_bar != null:
		assert_false(progress_bar.visible, "ProgressBar starts hidden in PROMPT state")
	if update_btn != null:
		assert_eq(update_btn.text, "Update Now", "Android in-app update button says Update Now")

	# Verify cancel during DOWNLOADING state emits dismissed cleanly
	var dismiss_calls: Array[int] = [0]
	dialog.connect(&"dismissed", func() -> void: dismiss_calls[0] += 1)
	if update_btn != null:
		update_btn.pressed.emit()
	await tree.process_frame
	if progress_bar != null:
		assert_true(progress_bar.visible, "ProgressBar becomes visible during download")
	if later_btn != null:
		assert_eq(later_btn.text, "Cancel", "Secondary button becomes Cancel during download")
		later_btn.pressed.emit()
	assert_eq(dismiss_calls[0], 1, "Cancelling during download emits dismissed")
	assert_false(dialog.visible, "Dialog hides after cancel")

	# Test signal flow: VERIFYING -> PERMISSION_REQUIRED -> READY_TO_INSTALL -> install
	DirAccess.make_dir_recursive_absolute(TEST_BRIDGE_DIR)
	var verified_apk_path: String = "%s/spellrun-v1.2.1.apk" % TEST_BRIDGE_DIR
	var wf: FileAccess = FileAccess.open(verified_apk_path, FileAccess.WRITE)
	if wf != null:
		wf.store_string("verified-apk")
		wf.close()

	assert_true(bool(dialog.call(&"show_update", valid_info)), "Re-opens PROMPT state")
	var dl_node: Node = dialog.get(&"downloader") as Node
	assert_not_null(dl_node, "Dialog exposes UpdateDownloader instance")
	if dl_node != null:
		dl_node.emit_signal(&"download_progress", 500, 1000, 0.5)
		dl_node.emit_signal(&"verification_started")
		dl_node.emit_signal(&"download_verified", verified_apk_path, "abc")
	await tree.process_frame

	if update_btn != null:
		assert_eq(
			update_btn.text,
			"Open Settings",
			"Permission-required state prompts user to Open Settings",
		)
		update_btn.pressed.emit()
		assert_eq(mock_plugin.opened_settings_count, 1, "Open Settings invokes native plugin")
		assert_eq(
			update_btn.text,
			"Install",
			"After opening settings, verified APK waits at Install button without re-download",
		)
		mock_plugin.install_permission_granted = true
		update_btn.pressed.emit()
		assert_eq(
			mock_plugin.install_calls.size(),
			1,
			"Tapping Install launches native installer using verified APK",
		)

	# Simulate download error -> retryable ERROR state
	assert_true(bool(dialog.call(&"show_update", valid_info)), "Opens PROMPT before error test")
	if dl_node != null:
		dl_node.emit_signal(&"download_failed", "sha256_mismatch", "Checksum mismatch")
	await tree.process_frame
	assert_true(dialog.visible, "Dialog remains visible on download error")
	if update_btn != null:
		assert_eq(update_btn.text, "Retry", "Error state offers Retry button")

	# Manual check informational states
	dialog.call(&"show_checking")
	assert_true(dialog.visible, "show_checking displays dialog")
	dialog.call(&"show_up_to_date", "1.2.0")
	assert_true(dialog.visible, "show_up_to_date displays dialog")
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
			(
				hub
				. call(
					&"show_update_prompt",
					{
						"current_version": "1.2.0",
						"latest_version": "1.2.1",
						"release_url":
						"https://github.com/EtkoMcCooty/spellrun/releases/tag/v1.2.1",
						"can_install_in_app": true,
					},
				)
			)
		var dialog: Control = hub.get(&"update_dialog") as Control
		if dialog != null:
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
		hub_updates_btn.pressed.emit()
		await tree.process_frame
		assert_true(main_dialog.visible, "Manual Updates tap opens Checking dialog")

		(
			checker
			. emit_signal(
				&"check_completed",
				{
					"has_update": false,
					"status": "up_to_date",
					"is_manual": true,
					"current_version": "1.2.0",
				},
			)
		)
		await tree.process_frame
		assert_true(main_dialog.visible, "Manual up-to-date result stays visible with status")

		var later_btn: Button = main_dialog.get(&"later_button") as Button
		if later_btn != null:
			later_btn.pressed.emit()
		await tree.process_frame
		assert_false(main_dialog.visible, "Dialog dismisses cleanly")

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
