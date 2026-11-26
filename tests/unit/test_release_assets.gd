extends TestSuite


func test_android_release_icons_and_splash_exist_with_expected_dimensions() -> bool:
	var expected_assets: Array[Dictionary] = [
		{"path": "res://assets/icons/launcher_192.png", "width": 192, "height": 192},
		{"path": "res://assets/icons/adaptive_foreground_432.png", "width": 432, "height": 432},
		{"path": "res://assets/icons/adaptive_background_432.png", "width": 432, "height": 432},
		{"path": "res://assets/icons/adaptive_monochrome_432.png", "width": 432, "height": 432},
		{"path": "res://assets/icons/boot_splash.png", "width": 512, "height": 512},
	]

	for entry: Dictionary in expected_assets:
		var res_path: String = String(entry["path"])
		var expected_w: int = int(entry["width"])
		var expected_h: int = int(entry["height"])

		assert_true(FileAccess.file_exists(res_path), "Release asset exists: %s" % res_path)
		assert_true(ResourceLoader.exists(res_path), "Godot imported asset: %s" % res_path)

		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(res_path))
		assert_not_null(img, "Image loads cleanly: %s" % res_path)
		if img != null:
			assert_eq(img.get_width(), expected_w, "%s width matches %d" % [res_path, expected_w])
			assert_eq(img.get_height(), expected_h, "%s height matches %d" % [res_path, expected_h])

	return true


func test_export_presets_wires_icons_and_contains_no_secrets() -> bool:
	var preset_path: String = "res://export_presets.cfg"
	assert_true(FileAccess.file_exists(preset_path), "export_presets.cfg exists")

	var cfg := ConfigFile.new()
	assert_eq(cfg.load(preset_path), OK, "export_presets.cfg parses cleanly")
	assert_eq(
		String(cfg.get_value("preset.0", "name", "")),
		"Android",
		"preset.0 is named Android",
	)
	assert_eq(
		String(cfg.get_value("preset.0", "export_path", "")),
		"build/android/spellrun.apk",
		"Android export_path targets build/android/spellrun.apk",
	)
	assert_eq(
		String(cfg.get_value("preset.0.options", "package/unique_name", "")),
		"com.emccooty.spellrun",
		"Android package unique name matches",
	)
	assert_eq(
		String(cfg.get_value("preset.0.options", "launcher_icons/main_192x192", "")),
		"res://assets/icons/launcher_192.png",
		"Android launcher icon wired",
	)
	assert_eq(
		String(cfg.get_value("preset.0.options", "launcher_icons/adaptive_foreground_432x432", "")),
		"res://assets/icons/adaptive_foreground_432.png",
		"Android adaptive foreground icon wired",
	)
	assert_eq(
		String(cfg.get_value("preset.0.options", "launcher_icons/adaptive_background_432x432", "")),
		"res://assets/icons/adaptive_background_432.png",
		"Android adaptive background icon wired",
	)
	assert_eq(
		String(cfg.get_value("preset.0.options", "launcher_icons/adaptive_monochrome_432x432", "")),
		"res://assets/icons/adaptive_monochrome_432.png",
		"Android adaptive monochrome icon wired",
	)
	assert_eq(
		String(cfg.get_value("preset.0.options", "splash_screen/icon", "")),
		"res://assets/icons/boot_splash.png",
		"Android splash screen icon wired",
	)

	var raw_text: String = FileAccess.get_file_as_string(preset_path)
	var forbidden_tokens: Array[String] = [
		"keystore/release=",
		"keystore/release_user",
		"keystore/release_password",
		"export_credentials",
		".keystore",
		".jks",
	]
	for token: String in forbidden_tokens:
		assert_false(
			raw_text.contains(token),
			"export_presets.cfg contains no secret token: %s" % token,
		)

	return true


func test_project_godot_wires_icon_and_boot_splash() -> bool:
	assert_eq(
		String(ProjectSettings.get_setting("application/config/icon", "")),
		"res://assets/icons/launcher_192.png",
		"ProjectSettings wires application/config/icon",
	)
	assert_eq(
		String(ProjectSettings.get_setting("application/boot_splash/image", "")),
		"res://assets/icons/boot_splash.png",
		"ProjectSettings wires application/boot_splash/image",
	)

	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://project.godot"), OK, "project.godot parses as ConfigFile")
	assert_eq(
		String(cfg.get_value("application", "config/icon", "")),
		"res://assets/icons/launcher_192.png",
		"project.godot sets config/icon on disk",
	)
	assert_eq(
		String(cfg.get_value("application", "boot_splash/image", "")),
		"res://assets/icons/boot_splash.png",
		"project.godot sets boot_splash/image on disk",
	)
	return true
