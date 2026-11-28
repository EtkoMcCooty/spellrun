class_name NativeUpdaterBridge
extends RefCounted

## Safe wrapper around the Android v2 SpellRunUpdater singleton with non-Android fallback.

const PLUGIN_SINGLETON_NAME: String = "SpellRunUpdater"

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
	if not is_native_installer_available():
		return {
			"ok": false,
			"code": "unavailable",
			"message": "In-app installation is only available on Android.",
			"global_path": "",
		}
	var cleaned_path: String = apk_path.strip_edges()
	if cleaned_path.is_empty() or not FileAccess.file_exists(cleaned_path):
		return {
			"ok": false,
			"code": "missing_file",
			"message": "The verified update package could not be found.",
			"global_path": "",
		}
	if not can_request_package_installs():
		return {
			"ok": false,
			"code": "permission_required",
			"message": "Permission to install app updates is required.",
			"global_path": "",
		}

	var plugin: Object = get_native_plugin()
	if plugin == null or not plugin.has_method(&"installApk"):
		return {
			"ok": false,
			"code": "unavailable",
			"message": "Android installer plugin is unavailable.",
			"global_path": "",
		}

	var global_path: String = (
		ProjectSettings.globalize_path(cleaned_path)
		if cleaned_path.begins_with("user://")
		else cleaned_path
	)
	var launched: bool = bool(plugin.call(&"installApk", global_path))
	if launched:
		return {
			"ok": true,
			"code": "launched",
			"message": "Opening the Android update installer.",
			"global_path": global_path,
		}
	return {
		"ok": false,
		"code": "install_failed",
		"message": "Could not open the Android update installer.",
		"global_path": global_path,
	}
