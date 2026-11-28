extends TestSuite

const UPDATE_CHECKER_PATH: String = "res://features/update_checker/update_checker.gd"
const UPDATE_DOWNLOADER_PATH: String = "res://features/update_checker/update_downloader.gd"
const NATIVE_BRIDGE_PATH: String = "res://features/update_checker/native_updater_bridge.gd"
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

	# Verify in-flight background check promotes to manual when Updates is clicked mid-flight
	checker.set(&"_is_checking", true)
	checker.set(&"_active_is_manual", false)
	checker.call(&"check_for_updates", true, true)
	assert_true(
		bool(checker.get(&"_active_is_manual")),
		"Manual trigger promotes in-flight startup check to manual",
	)
	(
		checker
		. call(
			&"_on_request_completed",
			HTTPRequest.RESULT_SUCCESS,
			200,
			PackedStringArray(),
			full_payload.to_utf8_buffer(),
		)
	)
	assert_eq(completed_events.size(), 3, "Promoted check emits check_completed")
	if completed_events.size() == 3:
		assert_true(
			bool(completed_events[2].get("is_manual", false)),
			"Promoted completion preserves is_manual=true",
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

	assert_false(
		bool(dl_script.call(&"is_valid_updates_dir", "user://")),
		"Bare user:// root must be rejected as updates dir",
	)
	assert_true(
		bool(dl_script.call(&"is_valid_updates_dir", TEST_UPDATES_DIR)),
		"Valid user:// updates subdir accepted",
	)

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

	# Exercise UpdateDownloader runtime transfer state machine, failure cleanup & rename promotion
	var dl_tree: SceneTree = Engine.get_main_loop() as SceneTree
	var dl_node: Node = dl_script.new() as Node
	dl_node.set(&"updates_dir", TEST_UPDATES_DIR)
	dl_tree.root.add_child(dl_node)

	var fail_codes: Array[String] = []
	var verified_paths: Array[String] = []
	var cancel_count: Array[int] = [0]
	dl_node.connect(
		&"download_failed",
		func(err_code: String, _err_msg: String) -> void: fail_codes.append(err_code)
	)
	dl_node.connect(
		&"download_verified",
		func(out_path: String, _sha: String) -> void: verified_paths.append(out_path)
	)
	dl_node.connect(&"download_cancelled", func() -> void: cancel_count[0] += 1)

	assert_false(
		bool(dl_node.call(&"start_download", {"apk_download_url": "https://evil.example/a.apk"})),
		"start_download rejects off-domain asset links",
	)
	assert_eq(
		fail_codes[fail_codes.size() - 1],
		"invalid_update_info",
		"Invalid download link emits invalid_update_info",
	)

	var valid_sha_url: String = (
		"https://github.com/EtkoMcCooty/spellrun/releases/download/v1.2.1/"
		+ "spellrun-v1.2.1.apk.sha256"
	)
	var valid_dl_info: Dictionary = {
		"apk_download_url": valid_dl,
		"sha256_download_url": valid_sha_url,
		"apk_asset_name": "spellrun-v1.2.1.apk",
		"apk_size_bytes": test_bytes.size(),
	}
	assert_true(bool(dl_node.call(&"start_download", valid_dl_info)), "Starts Phase 1 SHA fetch")
	assert_true(bool(dl_node.call(&"is_busy")), "Downloader reports busy while in-flight")
	assert_false(
		bool(dl_node.call(&"start_download", valid_dl_info)), "Rejects concurrent download"
	)

	(
		dl_node
		. call(
			&"_on_sha256_request_completed",
			HTTPRequest.RESULT_SUCCESS,
			404,
			PackedStringArray(),
			PackedByteArray(),
		)
	)
	assert_eq(
		fail_codes[fail_codes.size() - 1], "sha256_unavailable", "HTTP 404 sha256 fails cleanly"
	)
	assert_false(bool(dl_node.call(&"is_busy")), "Downloader returns idle after failure")

	dl_node.call(&"start_download", valid_dl_info)
	var sha_body: PackedByteArray = ("%s  spellrun-v1.2.1.apk\n" % expected_digest).to_utf8_buffer()
	(
		dl_node
		. call(
			&"_on_sha256_request_completed",
			HTTPRequest.RESULT_SUCCESS,
			200,
			PackedStringArray(),
			sha_body,
		)
	)
	assert_true(bool(dl_node.call(&"is_busy")), "Transitions to Phase 2 APK download")
	var staged_tmp: String = "%s/spellrun-v1.2.1.apk.tmp" % TEST_UPDATES_DIR
	var stf: FileAccess = FileAccess.open(staged_tmp, FileAccess.WRITE)
	if stf != null:
		stf.store_buffer(test_bytes)
		stf.close()
	dl_node.call(&"cancel_download")
	assert_eq(cancel_count[0], 1, "cancel_download emits download_cancelled")
	assert_false(FileAccess.file_exists(staged_tmp), "cancel_download deletes partial .tmp file")
	assert_false(bool(dl_node.call(&"is_busy")), "Downloader idle after cancel")

	# Corrupt SHA mismatch deletes .tmp
	dl_node.call(&"start_download", valid_dl_info)
	(
		dl_node
		. call(
			&"_on_sha256_request_completed",
			HTTPRequest.RESULT_SUCCESS,
			200,
			PackedStringArray(),
			("%s  spellrun-v1.2.1.apk\n" % lower_hex).to_utf8_buffer(),
		)
	)
	var bad_tmp: FileAccess = FileAccess.open(staged_tmp, FileAccess.WRITE)
	if bad_tmp != null:
		bad_tmp.store_buffer(test_bytes)
		bad_tmp.close()
	(
		dl_node
		. call(
			&"_on_apk_request_completed",
			HTTPRequest.RESULT_SUCCESS,
			200,
			PackedStringArray(),
			PackedByteArray(),
		)
	)
	assert_eq(fail_codes[fail_codes.size() - 1], "sha256_mismatch", "Mismatch fails verification")
	assert_false(FileAccess.file_exists(staged_tmp), "Mismatch deletes .tmp file")

	# Valid download promotes .tmp -> final .apk atomically and emits download_verified
	dl_node.call(&"start_download", valid_dl_info)
	(
		dl_node
		. call(
			&"_on_sha256_request_completed",
			HTTPRequest.RESULT_SUCCESS,
			200,
			PackedStringArray(),
			sha_body,
		)
	)
	var good_tmp: FileAccess = FileAccess.open(staged_tmp, FileAccess.WRITE)
	if good_tmp != null:
		good_tmp.store_buffer(test_bytes)
		good_tmp.close()
	(
		dl_node
		. call(
			&"_on_apk_request_completed",
			HTTPRequest.RESULT_SUCCESS,
			200,
			PackedStringArray(),
			PackedByteArray(),
		)
	)
	assert_eq(verified_paths.size(), 1, "Valid APK emits download_verified once")
	assert_true(
		FileAccess.file_exists("%s/spellrun-v1.2.1.apk" % TEST_UPDATES_DIR),
		"Promoted final APK exists after rename",
	)
	assert_false(FileAccess.file_exists(staged_tmp), "Temporary .tmp gone after rename promotion")

	dl_node.queue_free()
	await dl_tree.process_frame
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
	android_bridge.set(&"allowed_updates_dir", TEST_BRIDGE_DIR)
	assert_true(
		bool(android_bridge.call(&"is_native_installer_available")),
		"Android bridge with plugin reports native installer available",
	)
	assert_true(
		bool(android_bridge.call(&"can_request_package_installs")),
		"Reports permission granted when mock plugin returns true",
	)

	var outside_res: Dictionary = (
		android_bridge.call(&"install_apk", "user://outside.apk") as Dictionary
	)
	assert_false(bool(outside_res.get("ok", true)), "Rejects path outside allowed_updates_dir")
	assert_eq(String(outside_res.get("code", "")), "invalid_path", "Returns invalid_path code")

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
