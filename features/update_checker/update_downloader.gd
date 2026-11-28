class_name UpdateDownloader
extends Node

## Two-phase in-app release downloader (.apk.sha256 then .apk) with SHA-256 verification.

signal download_progress(downloaded_bytes: int, total_bytes: int, ratio: float)
signal verification_started
signal download_verified(apk_user_path: String, sha256_hex: String)
signal download_failed(error_code: String, error_message: String)
signal download_cancelled

enum Phase {
	IDLE,
	FETCHING_SHA256,
	DOWNLOADING_APK,
}

const UPDATES_DIR: String = "user://updates"
const ALLOWED_DOWNLOAD_PREFIX: String = "https://github.com/EtkoMcCooty/spellrun/releases/download/"
const MAX_APK_BYTES: int = 200 * 1024 * 1024
const MAX_SHA256_FILE_BYTES: int = 4096
const SHA256_TIMEOUT_SEC: float = 15.0
const APK_TIMEOUT_SEC: float = 120.0
const HASH_CHUNK_BYTES: int = 65536

var updates_dir: String = UPDATES_DIR

var _phase: Phase = Phase.IDLE
var _http_request: HTTPRequest = null
var _pending_apk_url: String = ""
var _pending_apk_name: String = ""
var _pending_expected_size: int = 0
var _pending_sha256: String = ""
var _temp_apk_path: String = ""
var _final_apk_path: String = ""
var _last_reported_bytes: int = -1


static func is_valid_updates_dir(dir_path: String) -> bool:
	var cleaned: String = dir_path.strip_edges().trim_suffix("/")
	if cleaned.is_empty() or dir_path != dir_path.strip_edges():
		return false
	if (
		cleaned.contains("..")
		or cleaned.contains("\\")
		or cleaned.contains("\n")
		or cleaned.contains("\r")
		or cleaned.contains("\t")
		or cleaned.contains(" ")
	):
		return false
	if not cleaned.begins_with("user://"):
		return false
	var subdir: String = cleaned.substr("user://".length())
	return not subdir.is_empty()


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


static func is_safe_apk_filename(file_name: String) -> bool:
	if file_name.is_empty() or file_name != file_name.strip_edges():
		return false
	if (
		file_name.contains("/")
		or file_name.contains("\\")
		or file_name.contains("..")
		or file_name.contains(":")
		or file_name.contains(" ")
		or file_name.contains("\n")
		or file_name.contains("\r")
		or file_name.contains("\t")
	):
		return false
	return file_name.to_lower().ends_with(".apk") and file_name.length() > 4


static func parse_sha256_text(raw_text: String, expected_filename: String = "") -> String:
	var target_name: String = expected_filename.strip_edges()
	var lines: PackedStringArray = raw_text.split("\n", false)
	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue
		var space_idx: int = line.find(" ")
		var tab_idx: int = line.find("\t")
		var split_idx: int = -1
		if space_idx >= 0 and tab_idx >= 0:
			split_idx = mini(space_idx, tab_idx)
		elif space_idx >= 0:
			split_idx = space_idx
		elif tab_idx >= 0:
			split_idx = tab_idx

		var hash_part: String = line if split_idx < 0 else line.substr(0, split_idx)
		if not _is_valid_sha256_hex(hash_part):
			continue

		if split_idx >= 0 and not target_name.is_empty():
			var name_part: String = line.substr(split_idx).strip_edges()
			if name_part.begins_with("*"):
				name_part = name_part.substr(1).strip_edges()
			if name_part.begins_with("./"):
				name_part = name_part.substr(2)
			var base_name: String = name_part.get_file()
			if base_name != target_name:
				continue

		return hash_part.to_lower()
	return ""


static func compute_file_sha256(file_path: String) -> String:
	if file_path.is_empty() or not FileAccess.file_exists(file_path):
		return ""
	var file: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return ""
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		file.close()
		return ""
	while not file.eof_reached():
		var chunk: PackedByteArray = file.get_buffer(HASH_CHUNK_BYTES)
		if chunk.is_empty():
			if file.get_error() != OK and file.get_error() != ERR_FILE_EOF:
				file.close()
				return ""
			break
		ctx.update(chunk)
	var read_err: Error = file.get_error()
	file.close()
	if read_err != OK and read_err != ERR_FILE_EOF:
		return ""
	return ctx.finish().hex_encode().to_lower()


static func verify_apk_checksum(
	apk_path: String,
	expected_sha256: String,
	updates_root: String = UPDATES_DIR,
	max_bytes: int = MAX_APK_BYTES,
) -> Dictionary:
	if not is_valid_updates_dir(updates_root):
		return {
			"ok": false,
			"code": "invalid_path",
			"message": "Configured updates directory is invalid.",
		}
	var normalised_root: String = updates_root.strip_edges().trim_suffix("/") + "/"
	if (
		apk_path.is_empty()
		or apk_path.contains("..")
		or apk_path.contains("\\")
		or not apk_path.begins_with(normalised_root)
	):
		return {
			"ok": false,
			"code": "invalid_path",
			"message": "Update path lies outside the permitted updates directory.",
		}
	if not FileAccess.file_exists(apk_path):
		return {
			"ok": false,
			"code": "missing_file",
			"message": "Downloaded update package could not be found.",
		}
	var expected_lower: String = expected_sha256.strip_edges().to_lower()
	if not _is_valid_sha256_hex(expected_lower):
		return {
			"ok": false,
			"code": "invalid_checksum",
			"message": "Release checksum format was invalid.",
		}
	var file: FileAccess = FileAccess.open(apk_path, FileAccess.READ)
	if file == null:
		return {
			"ok": false,
			"code": "read_failed",
			"message": "Could not read downloaded update package.",
		}
	var file_size: int = int(file.get_length())
	file.close()
	if file_size <= 0 or file_size > max_bytes:
		return {
			"ok": false,
			"code": "invalid_size",
			"message": "Downloaded update package size is invalid or exceeds safety limits.",
		}

	var computed: String = compute_file_sha256(apk_path)
	if computed.is_empty() or computed != expected_lower:
		return {
			"ok": false,
			"code": "sha256_mismatch",
			"message": "Downloaded package failed integrity verification.",
		}
	return {"ok": true, "code": "verified", "message": "Checksum verified.", "sha256": computed}


static func cleanup_stale_updates(
	target_dir: String = UPDATES_DIR, keep_filename: String = ""
) -> int:
	if not is_valid_updates_dir(target_dir) or not DirAccess.dir_exists_absolute(target_dir):
		return 0
	var dir: DirAccess = DirAccess.open(target_dir)
	if dir == null:
		return 0
	var base_dir: String = target_dir.trim_suffix("/")
	var kept: String = keep_filename.strip_edges()
	var removed: int = 0
	for file_name: String in dir.get_files():
		if file_name == "." or file_name == ".." or file_name == kept:
			continue
		var lower: String = file_name.to_lower()
		if lower.ends_with(".apk") or lower.ends_with(".tmp") or lower.ends_with(".sha256"):
			if DirAccess.remove_absolute("%s/%s" % [base_dir, file_name]) == OK:
				removed += 1
	return removed


static func _is_valid_sha256_hex(candidate: String) -> bool:
	if candidate.length() != 64:
		return false
	for idx: int in range(64):
		var code: int = candidate.unicode_at(idx)
		var is_digit: bool = code >= 48 and code <= 57
		var is_upper: bool = code >= 65 and code <= 70
		var is_lower: bool = code >= 97 and code <= 102
		if not (is_digit or is_upper or is_lower):
			return false
	return true


func _ready() -> void:
	set_process(false)


func _exit_tree() -> void:
	set_process(false)
	_cleanup_request()
	if _phase != Phase.IDLE:
		_remove_temp_file()
		_reset_transfer_state()


func _process(_delta: float) -> void:
	if _phase != Phase.DOWNLOADING_APK or not is_instance_valid(_http_request):
		return
	var downloaded: int = _http_request.get_downloaded_bytes()
	var total: int = _http_request.get_body_size()
	if total <= 0:
		total = _pending_expected_size
	if downloaded != _last_reported_bytes:
		_last_reported_bytes = downloaded
		var ratio: float = clampf(float(downloaded) / float(total), 0.0, 1.0) if total > 0 else 0.0
		download_progress.emit(downloaded, total, ratio)


func is_busy() -> bool:
	return _phase != Phase.IDLE


func start_download(update_info: Dictionary) -> bool:
	if is_busy():
		return false

	var apk_url: String = String(update_info.get("apk_download_url", "")).strip_edges()
	var sha_url: String = String(update_info.get("sha256_download_url", "")).strip_edges()
	var apk_name: String = String(update_info.get("apk_asset_name", "")).strip_edges()
	var expected_size: int = int(update_info.get("apk_size_bytes", 0))

	if (
		not is_allowed_download_url(apk_url)
		or not is_allowed_download_url(sha_url)
		or not is_safe_apk_filename(apk_name)
		or expected_size < 0
		or expected_size > MAX_APK_BYTES
	):
		download_failed.emit(
			"invalid_update_info", "Update download links failed security validation."
		)
		return false

	if not is_valid_updates_dir(updates_dir):
		download_failed.emit("storage_error", "Local update directory configuration is invalid.")
		return false

	var base_dir: String = updates_dir.strip_edges().trim_suffix("/")
	if DirAccess.make_dir_recursive_absolute(base_dir) != OK:
		download_failed.emit("storage_error", "Could not prepare local update storage.")
		return false

	_pending_apk_url = apk_url
	_pending_apk_name = apk_name
	_pending_expected_size = expected_size
	_pending_sha256 = ""
	_final_apk_path = "%s/%s" % [base_dir, apk_name]
	_temp_apk_path = "%s.tmp" % _final_apk_path
	_last_reported_bytes = -1
	_remove_temp_file()

	_phase = Phase.FETCHING_SHA256
	_cleanup_request()
	var req := HTTPRequest.new()
	req.name = "UpdateSha256HTTPRequest"
	req.timeout = SHA256_TIMEOUT_SEC
	req.max_redirects = 8
	req.body_size_limit = MAX_SHA256_FILE_BYTES
	req.use_threads = false
	add_child(req)
	_http_request = req
	req.request_completed.connect(_on_sha256_request_completed)

	var err: Error = req.request(sha_url, _build_headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_abort_with_failure("sha256_request_error", "Could not request the update checksum file.")
		return false
	return true


func cancel_download() -> void:
	if _phase == Phase.IDLE:
		return
	set_process(false)
	_cleanup_request()
	_remove_temp_file()
	_reset_transfer_state()
	download_cancelled.emit()


func _build_headers() -> PackedStringArray:
	return PackedStringArray(["User-Agent: SpellRun-Updater/1.0"])


func _on_sha256_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray,
) -> void:
	if _phase != Phase.FETCHING_SHA256:
		return
	_cleanup_request()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or body.is_empty():
		_abort_with_failure("sha256_unavailable", "Could not download the update checksum file.")
		return

	var parsed_hash: String = parse_sha256_text(body.get_string_from_utf8(), _pending_apk_name)
	if parsed_hash.is_empty():
		_abort_with_failure("sha256_invalid", "The release checksum file was invalid.")
		return

	_pending_sha256 = parsed_hash
	_start_apk_download()


func _start_apk_download() -> void:
	_remove_temp_file()
	_phase = Phase.DOWNLOADING_APK
	var req := HTTPRequest.new()
	req.name = "UpdateApkHTTPRequest"
	req.timeout = APK_TIMEOUT_SEC
	req.max_redirects = 8
	req.accept_gzip = false
	req.download_chunk_size = HASH_CHUNK_BYTES
	req.body_size_limit = MAX_APK_BYTES
	req.download_file = _temp_apk_path
	req.use_threads = false
	add_child(req)
	_http_request = req
	req.request_completed.connect(_on_apk_request_completed)

	set_process(true)
	download_progress.emit(0, _pending_expected_size, 0.0)
	var err: Error = req.request(_pending_apk_url, _build_headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_abort_with_failure("apk_request_error", "Could not start downloading the update package.")


func _on_apk_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	_body: PackedByteArray,
) -> void:
	if _phase != Phase.DOWNLOADING_APK:
		return
	set_process(false)
	_cleanup_request()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_abort_with_failure(
			"download_failed", "Update download failed. Please check your connection and try again."
		)
		return

	verification_started.emit()
	var verify_res: Dictionary = verify_apk_checksum(
		_temp_apk_path, _pending_sha256, updates_dir, MAX_APK_BYTES
	)
	if not bool(verify_res.get("ok", false)):
		_abort_with_failure(
			String(verify_res.get("code", "sha256_mismatch")),
			String(verify_res.get("message", "Downloaded package failed integrity check.")),
		)
		return

	if FileAccess.file_exists(_final_apk_path):
		DirAccess.remove_absolute(_final_apk_path)
	if DirAccess.rename_absolute(_temp_apk_path, _final_apk_path) != OK:
		_abort_with_failure("storage_error", "Could not save the verified update package.")
		return

	var verified_path: String = _final_apk_path
	var verified_sha: String = _pending_sha256
	var kept_name: String = _pending_apk_name
	_reset_transfer_state()
	cleanup_stale_updates(updates_dir, kept_name)
	download_verified.emit(verified_path, verified_sha)


func _abort_with_failure(error_code: String, error_message: String) -> void:
	set_process(false)
	_cleanup_request()
	_remove_temp_file()
	_reset_transfer_state()
	download_failed.emit(error_code, error_message)


func _cleanup_request() -> void:
	if is_instance_valid(_http_request):
		if _http_request.request_completed.is_connected(_on_sha256_request_completed):
			_http_request.request_completed.disconnect(_on_sha256_request_completed)
		if _http_request.request_completed.is_connected(_on_apk_request_completed):
			_http_request.request_completed.disconnect(_on_apk_request_completed)
		if _phase != Phase.IDLE:
			_http_request.cancel_request()
		_http_request.queue_free()
	_http_request = null


func _remove_temp_file() -> void:
	if not _temp_apk_path.is_empty() and FileAccess.file_exists(_temp_apk_path):
		DirAccess.remove_absolute(_temp_apk_path)


func _reset_transfer_state() -> void:
	_phase = Phase.IDLE
	_pending_apk_url = ""
	_pending_apk_name = ""
	_pending_expected_size = 0
	_pending_sha256 = ""
	_temp_apk_path = ""
	_final_apk_path = ""
	_last_reported_bytes = -1
