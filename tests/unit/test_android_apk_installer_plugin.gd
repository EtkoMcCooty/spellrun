extends TestSuite

const PLUGIN_ROOT: String = "res://android_plugins/spellrun_updater"
const GDIGNORE_PATH: String = PLUGIN_ROOT + "/.gdignore"
const FILE_PROVIDER_JAVA_PATH: String = (
	PLUGIN_ROOT + "/src/main/java/com/emccooty/spellrun/updater/SpellRunUpdateFileProvider.java"
)
const UPDATER_JAVA_PATH: String = (
	PLUGIN_ROOT + "/src/main/java/com/emccooty/spellrun/updater/SpellRunUpdater.java"
)
const FILE_PATHS_XML_PATH: String = PLUGIN_ROOT + "/src/main/res/xml/spellrun_updater_paths.xml"
const MANIFEST_OVERLAY_PATH: String = PLUGIN_ROOT + "/manifest_overlay.xml"
const PREPARE_SCRIPT_PATH: String = PLUGIN_ROOT + "/prepare_gradle_build.py"
const EXPORT_PRESETS_PATH: String = "res://export_presets.cfg"
const GITIGNORE_PATH: String = "res://.gitignore"
const CD_WORKFLOW_PATH: String = "res://.github/workflows/cd.yml"


func _read_raw_text(res_path: String) -> String:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(global_path):
		return ""
	return FileAccess.get_file_as_string(global_path)


func _file_exists(res_path: String) -> bool:
	return FileAccess.file_exists(ProjectSettings.globalize_path(res_path))


func test_plugin_sources_gdignore_and_java_contract() -> bool:
	assert_true(_file_exists(GDIGNORE_PATH), "android_plugins/spellrun_updater/.gdignore exists")

	assert_true(_file_exists(FILE_PROVIDER_JAVA_PATH), "SpellRunUpdateFileProvider.java exists")
	var provider_src: String = _read_raw_text(FILE_PROVIDER_JAVA_PATH)
	assert_true(
		provider_src.contains("package com.emccooty.spellrun.updater;"),
		"FileProvider declares updater Java package",
	)
	assert_true(
		provider_src.contains("extends FileProvider"),
		"SpellRunUpdateFileProvider extends androidx FileProvider",
	)

	assert_true(_file_exists(UPDATER_JAVA_PATH), "SpellRunUpdater.java exists")
	var updater_src: String = _read_raw_text(UPDATER_JAVA_PATH)
	for required_token: String in [
		"package com.emccooty.spellrun.updater;",
		"extends GodotPlugin",
		'return "SpellRunUpdater";',
		"@UsedByGodot",
		"canRequestPackageInstalls()",
		"openInstallPermissionSettings()",
		"installApk(String apkPath)",
		"Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES",
		"SpellRunUpdateFileProvider.getUriForFile",
		".updater.fileprovider",
		"Intent.ACTION_VIEW",
		"application/vnd.android.package-archive",
		"Intent.FLAG_GRANT_READ_URI_PERMISSION",
		"Intent.FLAG_ACTIVITY_NEW_TASK",
		'"updates"',
		".getCanonicalFile()",
	]:
		assert_true(
			updater_src.contains(required_token),
			"SpellRunUpdater.java contains contract token: %s" % required_token,
		)

	return true


func test_file_provider_paths_manifest_overlay_and_builder_script() -> bool:
	assert_true(_file_exists(FILE_PATHS_XML_PATH), "spellrun_updater_paths.xml exists")
	var paths_xml: String = _read_raw_text(FILE_PATHS_XML_PATH)
	assert_true(
		paths_xml.contains("<files-path") and paths_xml.contains('path="updates/"'),
		"FileProvider exposes internal updates/ subdirectory",
	)
	assert_true(
		paths_xml.contains("<external-files-path") and paths_xml.contains('path="updates/"'),
		"FileProvider exposes external updates/ subdirectory",
	)
	assert_false(
		paths_xml.contains('path="."'),
		"FileProvider must not expose root app files directory",
	)
	assert_false(
		paths_xml.contains("save_data"),
		"FileProvider must never reference save_data",
	)

	assert_true(_file_exists(MANIFEST_OVERLAY_PATH), "manifest_overlay.xml exists")
	var manifest_xml: String = _read_raw_text(MANIFEST_OVERLAY_PATH)
	for required_token: String in [
		"android.permission.REQUEST_INSTALL_PACKAGES",
		"com.emccooty.spellrun.updater.SpellRunUpdateFileProvider",
		"${applicationId}.updater.fileprovider",
		'android:exported="false"',
		'android:grantUriPermissions="true"',
		"@xml/spellrun_updater_paths",
		"org.godotengine.plugin.v2.SpellRunUpdater",
		"com.emccooty.spellrun.updater.SpellRunUpdater",
	]:
		assert_true(
			manifest_xml.contains(required_token),
			"manifest_overlay.xml declares: %s" % required_token,
		)

	assert_true(_file_exists(PREPARE_SCRIPT_PATH), "prepare_gradle_build.py exists")
	var py_src: String = _read_raw_text(PREPARE_SCRIPT_PATH)
	assert_true(
		py_src.contains("android_source.zip") and py_src.contains("manifest_overlay.xml"),
		"prepare_gradle_build.py unpacks android_source.zip and applies manifest_overlay.xml",
	)
	return true


func test_export_presets_gitignore_and_cd_workflow_gradle_config() -> bool:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(EXPORT_PRESETS_PATH), OK, "export_presets.cfg parses cleanly")
	assert_true(
		bool(cfg.get_value("preset.0.options", "gradle_build/use_gradle_build", false)),
		"Android export preset enables gradle_build/use_gradle_build=true",
	)
	assert_true(
		bool(cfg.get_value("preset.0.options", "permissions/internet", false)),
		"Android export preset keeps permissions/internet=true",
	)
	var custom_perms: Variant = cfg.get_value(
		"preset.0.options", "permissions/custom_permissions", PackedStringArray()
	)
	assert_true(
		(
			custom_perms is PackedStringArray
			and "android.permission.REQUEST_INSTALL_PACKAGES" in (custom_perms as PackedStringArray)
		),
		"Android export preset declares REQUEST_INSTALL_PACKAGES custom permission",
	)

	var gitignore_text: String = _read_raw_text(GITIGNORE_PATH)
	assert_true(
		gitignore_text.contains("\nandroid/") or gitignore_text.begins_with("android/"),
		".gitignore excludes generated android/ Gradle template tree",
	)

	var cd_text: String = _read_raw_text(CD_WORKFLOW_PATH)
	for required_cd: String in [
		"android-actions/setup-android@v4",
		"platforms;android-36",
		"build-tools;36.1.0",
		"editor_settings-4.7.tres",
		"prepare_gradle_build.py",
		"rm -f .godot/export_credentials.cfg",
	]:
		assert_true(
			cd_text.contains(required_cd),
			".github/workflows/cd.yml contains: %s" % required_cd,
		)
	return true
