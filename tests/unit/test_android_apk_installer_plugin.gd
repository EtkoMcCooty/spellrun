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
const SYNTHETIC_TEMP_DIR: String = "user://test_gradle_prep_suite"


func _read_raw_text(res_path: String) -> String:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(global_path):
		return ""
	return FileAccess.get_file_as_string(global_path)


func _file_exists(res_path: String) -> bool:
	return FileAccess.file_exists(ProjectSettings.globalize_path(res_path))


func _parse_xml_elements(res_path: String) -> Array[Dictionary]:
	var global_path: String = ProjectSettings.globalize_path(res_path)
	var parser := XMLParser.new()
	if parser.open(global_path) != OK:
		return []
	var elements: Array[Dictionary] = []
	while true:
		var err: Error = parser.read()
		if err == ERR_FILE_EOF:
			break
		if err != OK:
			return []
		if parser.get_node_type() == XMLParser.NODE_ELEMENT:
			var attrs: Dictionary[String, String] = {}
			for idx: int in range(parser.get_attribute_count()):
				attrs[parser.get_attribute_name(idx)] = parser.get_attribute_value(idx)
			elements.append({"name": parser.get_node_name(), "attrs": attrs})
	return elements


func _find_python_executable() -> String:
	var root_dir: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	var win_py: String = "%s/.venv/Scripts/python.exe" % root_dir
	if FileAccess.file_exists(win_py):
		return win_py
	var posix_py: String = "%s/.venv/bin/python" % root_dir
	if FileAccess.file_exists(posix_py):
		return posix_py
	return "python"


func _remove_dir_recursive(global_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(global_dir):
		return
	var dir: DirAccess = DirAccess.open(global_dir)
	if dir != null:
		for sub: String in dir.get_directories():
			_remove_dir_recursive("%s/%s" % [global_dir, sub])
		for file_name: String in dir.get_files():
			DirAccess.remove_absolute("%s/%s" % [global_dir, file_name])
	DirAccess.remove_absolute(global_dir)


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
		"ActivityNotFoundException",
		'"updates"',
		".getCanonicalFile()",
	]:
		assert_true(
			updater_src.contains(required_token),
			"SpellRunUpdater.java contains contract token: %s" % required_token,
		)

	return true


func test_xml_configs_manifest_overlay_and_prepare_gradle_behaviour() -> bool:
	assert_true(_file_exists(FILE_PATHS_XML_PATH), "spellrun_updater_paths.xml exists")
	var path_elements: Array[Dictionary] = _parse_xml_elements(FILE_PATHS_XML_PATH)
	assert_false(path_elements.is_empty(), "spellrun_updater_paths.xml parses as valid XML")
	var found_files_updates: bool = false
	var found_ext_updates: bool = false
	for el: Dictionary in path_elements:
		var el_name: String = String(el.get("name", ""))
		var attrs: Dictionary = el.get("attrs", {}) as Dictionary
		var el_path: String = String(attrs.get("path", ""))
		assert_ne(el_path, ".", "FileProvider must never expose root directory '.'")
		assert_false(el_path.contains("save_data"), "FileProvider must never expose save_data")
		if el_name == "files-path" and el_path == "updates/":
			found_files_updates = true
		elif el_name == "external-files-path" and el_path == "updates/":
			found_ext_updates = true
	assert_true(found_files_updates, 'XML declares <files-path path="updates/"/>')
	assert_true(found_ext_updates, 'XML declares <external-files-path path="updates/"/>')

	assert_true(_file_exists(MANIFEST_OVERLAY_PATH), "manifest_overlay.xml exists")
	var manifest_elements: Array[Dictionary] = _parse_xml_elements(MANIFEST_OVERLAY_PATH)
	assert_false(manifest_elements.is_empty(), "manifest_overlay.xml parses as valid XML")
	var found_perm: bool = false
	var found_provider: bool = false
	var found_v2_meta: bool = false
	for el: Dictionary in manifest_elements:
		var el_name: String = String(el.get("name", ""))
		var attrs: Dictionary = el.get("attrs", {}) as Dictionary
		var android_name: String = String(attrs.get("android:name", ""))
		if (
			el_name == "uses-permission"
			and android_name == "android.permission.REQUEST_INSTALL_PACKAGES"
		):
			found_perm = true
		elif (
			el_name == "provider"
			and android_name == "com.emccooty.spellrun.updater.SpellRunUpdateFileProvider"
		):
			assert_eq(String(attrs.get("android:exported", "")), "false", "Provider not exported")
			assert_eq(String(attrs.get("android:grantUriPermissions", "")), "true", "Grants URIs")
			assert_eq(
				String(attrs.get("android:authorities", "")),
				"${applicationId}.updater.fileprovider",
				"Isolated updater FileProvider authority",
			)
			found_provider = true
		elif el_name == "meta-data" and android_name == "org.godotengine.plugin.v2.SpellRunUpdater":
			assert_eq(
				String(attrs.get("android:value", "")),
				"com.emccooty.spellrun.updater.SpellRunUpdater",
				"v2 meta-data points to SpellRunUpdater FQCN",
			)
			found_v2_meta = true
	assert_true(found_perm, "Manifest overlay declares REQUEST_INSTALL_PACKAGES")
	assert_true(found_provider, "Manifest overlay declares SpellRunUpdateFileProvider")
	assert_true(
		found_v2_meta, "Manifest overlay declares org.godotengine.plugin.v2.SpellRunUpdater"
	)

	assert_true(_file_exists(PREPARE_SCRIPT_PATH), "prepare_gradle_build.py exists")
	# Execute prepare_gradle_build.py end-to-end against a synthetic project & template zip
	var sandbox_root: String = ProjectSettings.globalize_path(SYNTHETIC_TEMP_DIR)
	_remove_dir_recursive(sandbox_root)
	DirAccess.make_dir_recursive_absolute(sandbox_root)
	var py_exe: String = _find_python_executable()
	var repo_plugin_dir: String = ProjectSettings.globalize_path(PLUGIN_ROOT)
	var probe_script_path: String = "%s/run_probe.py" % sandbox_root
	var probe_lines: PackedStringArray = [
		"import pathlib, shutil, subprocess, sys, tempfile, zipfile",
		"import xml.etree.ElementTree as ET",
		"src_plugin = pathlib.Path(sys.argv[1])",
		"with tempfile.TemporaryDirectory() as td:",
		"    root = pathlib.Path(td)",
		"    dest_plugin = root / 'android_plugins' / 'spellrun_updater'",
		"    shutil.copytree(src_plugin, dest_plugin)",
		"    zip_path = root / 'android_source.zip'",
		"    manifest_xml = (",
		'        \'<?xml version="1.0" encoding="utf-8"?>\\n\'',
		"        '<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\">'",
		"        '<application android:label=\"Test\"></application></manifest>'",
		"    )",
		"    with zipfile.ZipFile(zip_path, 'w') as zf:",
		"        zf.writestr('build.gradle', '// synthetic\\n')",
		"        zf.writestr('src/main/AndroidManifest.xml', manifest_xml)",
		"    script = dest_plugin / 'prepare_gradle_build.py'",
		"    cmd = [",
		"        sys.executable, str(script), '--project-root', str(root),",
		"        '--template-zip', str(zip_path), '--godot-version', '4.7.2.stable'",
		"    ]",
		"    subprocess.run(cmd, check=True)",
		"    subprocess.run(cmd, check=True)",
		"    merged = root / 'android' / 'build' / 'src' / 'main' / 'AndroidManifest.xml'",
		"    tree = ET.parse(merged).getroot()",
		"    ns = '{http://schemas.android.com/apk/res/android}name'",
		"    perms = [e.attrib.get(ns) for e in tree.findall('uses-permission')]",
		"    app_el = tree.find('application')",
		"    providers = [e.attrib.get(ns) for e in app_el.findall('provider')]",
		"    metas = [e.attrib.get(ns) for e in app_el.findall('meta-data')]",
		"    assert perms.count('android.permission.REQUEST_INSTALL_PACKAGES') == 1",
		"    p_cls = 'com.emccooty.spellrun.updater.SpellRunUpdateFileProvider'",
		"    assert providers.count(p_cls) == 1",
		"    assert metas.count('org.godotengine.plugin.v2.SpellRunUpdater') == 1",
		"    pkg = root / 'android' / 'build' / 'src' / 'main' / 'java' / 'com'",
		"    pkg = pkg / 'emccooty' / 'spellrun' / 'updater'",
		"    stale = pkg / 'OldStale.java'",
		"    stale.write_text('// stale', encoding='utf-8')",
		"    subprocess.run(cmd, check=True)",
		"    assert not stale.exists()",
		"    print('SYNTHETIC_OK')",
	]
	var pf: FileAccess = FileAccess.open(probe_script_path, FileAccess.WRITE)
	assert_not_null(pf, "Temp probe script opens for writing")
	if pf != null:
		pf.store_string("\n".join(probe_lines) + "\n")
		pf.close()
	var out: Array = []
	var rc: int = OS.execute(
		py_exe, PackedStringArray([probe_script_path, repo_plugin_dir]), out, true
	)
	_remove_dir_recursive(sandbox_root)
	var joined: String = "\n".join(PackedStringArray(out))
	assert_eq(rc, 0, "prepare_gradle_build.py behavioural test exits 0 (%s)" % joined)
	assert_true(
		joined.contains("SYNTHETIC_OK"),
		"prepare_gradle_build.py unpack, idempotent merge, and stale pruning succeeded",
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
		"apksigner",
		"aapt2",
		"xml/spellrun_updater_paths",
		"rm -f .godot/export_credentials.cfg",
	]:
		assert_true(
			cd_text.contains(required_cd),
			".github/workflows/cd.yml contains: %s" % required_cd,
		)
	return true
