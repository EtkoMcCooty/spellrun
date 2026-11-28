class_name UpdateChecker
extends Node

## Non-blocking release checker against public GitHub Releases API (startup & manual).

signal update_available(update_info: Dictionary)
signal check_finished(found_update: bool)
signal check_completed(outcome: Dictionary)

const RELEASE_API_URL: String = "https://api.github.com/repos/EtkoMcCooty/spellrun/releases/latest"
const ALLOWED_URL_PREFIX: String = "https://github.com/EtkoMcCooty/spellrun/"
const ALLOWED_DOWNLOAD_PREFIX: String = "https://github.com/EtkoMcCooty/spellrun/releases/download/"
const DEFAULT_APP_VERSION: String = "1.0.0"
const REQUEST_TIMEOUT_SEC: float = 5.0

var _has_checked: bool = false
var _is_checking: bool = false
var _active_is_manual: bool = false
var _http_request: HTTPRequest = null


static func get_current_app_version() -> String:
	var raw_ver: String = String(
		ProjectSettings.get_setting("application/config/version", DEFAULT_APP_VERSION)
	)
	var trimmed: String = raw_ver.strip_edges()
	return trimmed if not trimmed.is_empty() else DEFAULT_APP_VERSION


static func parse_semver(raw_version: String) -> PackedInt32Array:
	var cleaned: String = raw_version.strip_edges()
	if cleaned.is_empty():
		return PackedInt32Array()
	if cleaned.begins_with("v") or cleaned.begins_with("V"):
		cleaned = cleaned.substr(1)
	if cleaned.is_empty():
		return PackedInt32Array()
	var parts: PackedStringArray = cleaned.split(".", false)
	if parts.size() != 3:
		return PackedInt32Array()
	var numbers := PackedInt32Array()
	for part: String in parts:
		if part.is_empty() or not part.is_valid_int():
			return PackedInt32Array()
		for ch_idx: int in range(part.length()):
			var code: int = part.unicode_at(ch_idx)
			if code < 48 or code > 57:
				return PackedInt32Array()
		var value: int = int(part)
		if value < 0:
			return PackedInt32Array()
		numbers.append(value)
	return numbers


static func is_newer_version(current_ver: String, candidate_ver: String) -> bool:
	var current_parts: PackedInt32Array = parse_semver(current_ver)
	var candidate_parts: PackedInt32Array = parse_semver(candidate_ver)
	if current_parts.size() != 3 or candidate_parts.size() != 3:
		return false
	for idx: int in range(3):
		if candidate_parts[idx] > current_parts[idx]:
			return true
		if candidate_parts[idx] < current_parts[idx]:
			return false
	return false


static func is_allowed_release_url(url: String) -> bool:
	if url.is_empty() or url != url.strip_edges():
		return false
	if url.contains("\n") or url.contains("\r") or url.contains("\t") or url.contains(" "):
		return false
	return url.begins_with(ALLOWED_URL_PREFIX)


static func is_allowed_download_url(url: String) -> bool:
	if url.is_empty() or url != url.strip_edges():
		return false
	if (
		url.contains("\n")
		or url.contains("\r")
		or url.contains("\t")
		or url.contains(" ")
		or url.contains("..")
	):
		return false
	return (
		url.begins_with(ALLOWED_DOWNLOAD_PREFIX) and url.length() > ALLOWED_DOWNLOAD_PREFIX.length()
	)


static func evaluate_release_payload(raw_text: String, current_ver: String) -> Dictionary:
	var current_clean: String = _normalise_version_label(current_ver)
	if raw_text.strip_edges().is_empty():
		return {"has_update": false, "status": "error", "current_version": current_clean}
	var json := JSON.new()
	if json.parse(raw_text) != OK or not (json.data is Dictionary):
		return {"has_update": false, "status": "error", "current_version": current_clean}
	var data: Dictionary = json.data as Dictionary
	if bool(data.get("draft", false)) or bool(data.get("prerelease", false)):
		return {"has_update": false, "status": "up_to_date", "current_version": current_clean}

	var tag_name: String = String(data.get("tag_name", "")).strip_edges()
	var parsed_latest: PackedInt32Array = parse_semver(tag_name)
	if parsed_latest.size() != 3:
		return {"has_update": false, "status": "error", "current_version": current_clean}

	if not is_newer_version(current_ver, tag_name):
		return {"has_update": false, "status": "up_to_date", "current_version": current_clean}

	var release_url: String = String(data.get("html_url", "")).strip_edges()
	if not is_allowed_release_url(release_url):
		return {"has_update": false, "status": "error", "current_version": current_clean}

	var latest_ver: String = "%d.%d.%d" % [parsed_latest[0], parsed_latest[1], parsed_latest[2]]
	var release_name: String = String(data.get("name", "")).strip_edges()
	if release_name.is_empty():
		release_name = "SpellRun v%s" % latest_ver

	var asset_info: Dictionary = _extract_release_assets(data.get("assets", []))
	var apk_url: String = String(asset_info.get("apk_download_url", ""))
	var apk_name: String = String(asset_info.get("apk_asset_name", ""))
	var apk_size: int = int(asset_info.get("apk_size_bytes", 0))
	var sha_url: String = String(asset_info.get("sha256_download_url", ""))
	var can_install_in_app: bool = (
		not apk_url.is_empty()
		and not apk_name.is_empty()
		and not sha_url.is_empty()
		and apk_size >= 0
	)

	return {
		"has_update": true,
		"status": "update_available",
		"current_version": current_clean,
		"latest_version": latest_ver,
		"tag_name": tag_name,
		"release_name": release_name,
		"release_url": release_url,
		"apk_download_url": apk_url,
		"apk_asset_name": apk_name,
		"apk_size_bytes": apk_size,
		"sha256_download_url": sha_url,
		"can_install_in_app": can_install_in_app,
	}


static func handle_http_result(
	result: int,
	response_code: int,
	body: PackedByteArray,
	current_version: String,
) -> Dictionary:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or body.is_empty():
		return {
			"has_update": false,
			"status": "error",
			"current_version": _normalise_version_label(current_version),
		}
	return evaluate_release_payload(body.get_string_from_utf8(), current_version)


static func _normalise_version_label(raw_ver: String) -> String:
	var parsed: PackedInt32Array = parse_semver(raw_ver)
	if parsed.size() == 3:
		return "%d.%d.%d" % [parsed[0], parsed[1], parsed[2]]
	return raw_ver.strip_edges()


static func _is_flat_asset_name(asset_name: String) -> bool:
	if asset_name.is_empty() or asset_name != asset_name.strip_edges():
		return false
	return (
		not asset_name.contains("/")
		and not asset_name.contains("\\")
		and not asset_name.contains("..")
		and not asset_name.contains(" ")
	)


static func _extract_release_assets(raw_assets: Variant) -> Dictionary:
	var result: Dictionary = {
		"apk_download_url": "",
		"apk_asset_name": "",
		"apk_size_bytes": 0,
		"sha256_download_url": "",
	}
	if not (raw_assets is Array):
		return result

	var sha_by_name: Dictionary[String, String] = {}
	var first_sha_url: String = ""
	for entry: Variant in raw_assets as Array:
		if not (entry is Dictionary):
			continue
		var asset: Dictionary = entry as Dictionary
		var asset_name: String = String(asset.get("name", "")).strip_edges()
		var dl_url: String = String(asset.get("browser_download_url", "")).strip_edges()
		if not _is_flat_asset_name(asset_name) or not is_allowed_download_url(dl_url):
			continue
		var lower_name: String = asset_name.to_lower()
		if lower_name.ends_with(".apk") and String(result["apk_download_url"]).is_empty():
			result["apk_download_url"] = dl_url
			result["apk_asset_name"] = asset_name
			result["apk_size_bytes"] = maxi(int(asset.get("size", 0)), 0)
		elif lower_name.ends_with(".apk.sha256"):
			sha_by_name[asset_name] = dl_url
			if first_sha_url.is_empty():
				first_sha_url = dl_url

	var chosen_apk_name: String = String(result["apk_asset_name"])
	if not chosen_apk_name.is_empty():
		var expected_sha_name: String = "%s.sha256" % chosen_apk_name
		if sha_by_name.has(expected_sha_name):
			result["sha256_download_url"] = sha_by_name[expected_sha_name]
		else:
			result["sha256_download_url"] = first_sha_url
	return result


func _exit_tree() -> void:
	_cleanup_http_request()


func check_for_updates(force_in_headless: bool = false, is_manual: bool = false) -> void:
	if _is_checking:
		return
	if not is_manual and _has_checked:
		return
	if not is_manual:
		_has_checked = true

	if DisplayServer.get_name() == "headless" and not force_in_headless:
		var headless_outcome: Dictionary = {
			"has_update": false,
			"status": "up_to_date",
			"current_version": get_current_app_version(),
			"is_manual": is_manual,
		}
		check_finished.emit(false)
		check_completed.emit(headless_outcome)
		return

	_is_checking = true
	_active_is_manual = is_manual
	_cleanup_http_request()
	var req := HTTPRequest.new()
	req.name = "ReleaseCheckHTTPRequest"
	req.timeout = REQUEST_TIMEOUT_SEC
	req.use_threads = false
	add_child(req)
	_http_request = req
	req.request_completed.connect(_on_request_completed)

	var current_ver: String = get_current_app_version()
	var headers := PackedStringArray(
		[
			"User-Agent: SpellRun/%s" % current_ver,
			"Accept: application/vnd.github+json",
		]
	)
	var err: Error = req.request(RELEASE_API_URL, headers, HTTPClient.METHOD_GET)
	if err != OK:
		_is_checking = false
		_cleanup_http_request()
		var err_outcome: Dictionary = {
			"has_update": false,
			"status": "error",
			"current_version": current_ver,
			"is_manual": _active_is_manual,
		}
		check_finished.emit(false)
		check_completed.emit(err_outcome)


func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
) -> void:
	_is_checking = false
	var was_manual: bool = _active_is_manual
	_cleanup_http_request()
	var outcome: Dictionary = handle_http_result(
		result, response_code, body, get_current_app_version()
	)
	outcome["is_manual"] = was_manual
	var found_update: bool = bool(outcome.get("has_update", false))
	if found_update:
		update_available.emit(outcome)
	check_finished.emit(found_update)
	check_completed.emit(outcome)


func _cleanup_http_request() -> void:
	if is_instance_valid(_http_request):
		if _http_request.request_completed.is_connected(_on_request_completed):
			_http_request.request_completed.disconnect(_on_request_completed)
		_http_request.queue_free()
	_http_request = null
