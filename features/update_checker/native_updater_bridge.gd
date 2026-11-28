class_name NativeUpdaterBridge
extends RefCounted

## Safe wrapper around the Android v2 SpellRunUpdater singleton with non-Android fallback.

const PLUGIN_SINGLETON_NAME: String = "SpellRunUpdater"

var allowed_updates_dir: String = UpdateDownloader.UPDATES_DIR

var _plugin_override: Object = null
var _os_name_override: String = ""


func _init(plugin_override: Object = null, os_name_override: String = "") -> void:
	_plugin_override = plugin_override
	_os_name_override = os_name_override.strip_edges()


func is_android_platform() -> bool:
	var os_name: String = _os_name_override if not _os_name_override.is_empty() else OS.get_name()
	return os_name == "Android"


func get_native_plugin() -> Object:
	if _plugin_override != null and is_instance_valid(_plugin_override):
		return _plugin_override
	if Engine.has_singleton(PLUGIN_SINGLETON_NAME):
		return Engine.get_singleton(PLUGIN_SINGLETON_NAME)
	return null


func is_native_installer_available() -> bool:
	return is_android_platform() and get_native_plugin() != null


func can_request_package_installs() -> bool:
	if not is_native_installer_available():
		return false
	var plugin: Object = get_native_plugin()
	if plugin == null or not plugin.has_method(&"canRequestPackageInstalls"):
		return false
	return bool(plugin.call(&"canRequestPackageInstalls"))


func open_install_permission_settings() -> bool:
	if not is_native_installer_available():
		return false
	var plugin: Object = get_native_plugin()
	if plugin == null or not plugin.has_method(&"openInstallPermissionSettings"):
		return false
	return bool(plugin.call(&"openInstallPermissionSettings"))


func install_apk(apk_path: String) -> Dictionary:
	var cleaned_path: String = apk_path.strip_edges()
	var validation_err: Dictionary = _validate_install_target(cleaned_path)
	if not validation_err.is_empty():
		return validation_err

	var plugin: Object = get_native_plugin()
	if plugin == null or not plugin.has_method(&"installApk"):
		return _build_result(false, "unavailable", "Android installer plugin is unavailable.", "")

	var global_path: String = (
		ProjectSettings.globalize_path(cleaned_path)
		if cleaned_path.begins_with("user://")
		else cleaned_path
	)
	var launched: bool = bool(plugin.call(&"installApk", global_path))
	if launched:
		return _build_result(true, "launched", "Opening the Android update installer.", global_path)
	return _build_result(
		false, "install_failed", "Could not open the Android update installer.", global_path
	)


func _validate_install_target(cleaned_path: String) -> Dictionary:
	if not is_native_installer_available():
		return _build_result(
			false, "unavailable", "In-app installation is only available on Android.", ""
		)
	var normalised_root: String = allowed_updates_dir.strip_edges().trim_suffix("/") + "/"
	if (
		not UpdateDownloader.is_valid_updates_dir(allowed_updates_dir)
		or cleaned_path.contains("..")
		or cleaned_path.contains("\\")
		or not cleaned_path.begins_with(normalised_root)
		or not UpdateDownloader.is_safe_apk_filename(cleaned_path.get_file())
	):
		return _build_result(
			false,
			"invalid_path",
			"Update package path lies outside permitted updates storage.",
			"",
		)
	if not FileAccess.file_exists(cleaned_path):
		return _build_result(
			false, "missing_file", "The verified update package could not be found.", ""
		)
	if not can_request_package_installs():
		return _build_result(
			false, "permission_required", "Permission to install app updates is required.", ""
		)
	return {}


func _build_result(ok: bool, code: String, message: String, global_path: String) -> Dictionary:
	return {
		"ok": ok,
		"code": code,
		"message": message,
		"global_path": global_path,
	}
