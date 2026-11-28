class_name UpdatePromptDialog
extends Control

## Non-blocking update modal supporting in-app Android APK download/install and fallback links.

signal update_requested(release_url: String)
signal install_launched(apk_path: String)
signal manual_check_requested
signal dismissed

enum DialogState {
	HIDDEN,
	CHECKING,
	PROMPT,
	DOWNLOADING,
	VERIFYING,
	PERMISSION_REQUIRED,
	READY_TO_INSTALL,
	UP_TO_DATE,
	ERROR,
}

const MIN_EDGE_MARGIN: int = 24
const CARD_BODY_PATH: String = "SafeMargin/CenterHolder/DialogCard/CardMargin/CardBody/"

var url_opener: Callable = Callable()
var native_bridge: NativeUpdaterBridge = null
var downloader: UpdateDownloader = null

var _state: DialogState = DialogState.HIDDEN
var _release_url: String = ""
var _current_update_info: Dictionary = {}
var _verified_apk_path: String = ""
var _last_failed_mode: String = ""
var _bound_viewport: Viewport = null

@onready var safe_margin: MarginContainer = get_node("SafeMargin") as MarginContainer
@onready var title_label: Label = get_node(CARD_BODY_PATH + "TitleLabel") as Label
@onready var message_label: Label = get_node(CARD_BODY_PATH + "MessageLabel") as Label
@onready var status_label: Label = get_node_or_null(CARD_BODY_PATH + "StatusLabel") as Label
@onready var progress_bar: ProgressBar = (
	get_node_or_null(CARD_BODY_PATH + "DownloadProgressBar") as ProgressBar
)
@onready var update_button: Button = get_node(CARD_BODY_PATH + "ActionsRow/UpdateButton") as Button
@onready var later_button: Button = get_node(CARD_BODY_PATH + "ActionsRow/LaterButton") as Button


func _enter_tree() -> void:
	if is_node_ready():
		_ensure_dependencies()
		_connect_controls()
		_connect_downloader()
		_sync_display_safe_area()


func _ready() -> void:
	_ensure_dependencies()
	_connect_controls()
	_connect_downloader()
	_sync_display_safe_area()


func _exit_tree() -> void:
	_disconnect_controls()
	_disconnect_downloader()


func get_state() -> DialogState:
	return _state


func show_update(update_info: Dictionary) -> bool:
	_ensure_dependencies()
	_connect_downloader()
	_cancel_active_download_quietly()
	var candidate_url: String = String(update_info.get("release_url", "")).strip_edges()
	var latest_ver: String = String(update_info.get("latest_version", "")).strip_edges()
	var current_ver: String = String(update_info.get("current_version", "")).strip_edges()
	if not UpdateChecker.is_allowed_release_url(candidate_url) or latest_ver.is_empty():
		visible = false
		_state = DialogState.HIDDEN
		_release_url = ""
		_current_update_info.clear()
		return false

	_release_url = candidate_url
	_current_update_info = update_info.duplicate(true)
	_verified_apk_path = ""
	_last_failed_mode = ""

	var in_app_ready: bool = _can_update_in_app()
	var prompt_msg: String = ""
	if in_app_ready:
		if current_ver.is_empty():
			prompt_msg = "Download and install SpellRun v%s inside the app?" % latest_ver
		else:
			prompt_msg = (
				"SpellRun v%s is available (installed: v%s). Download and install in-place?"
				% [latest_ver, current_ver]
			)
	else:
		if current_ver.is_empty():
			prompt_msg = "SpellRun v%s is available to download from GitHub Releases." % latest_ver
		else:
			var fallback_template: String = (
				"SpellRun v%s is available (installed: v%s). "
				+ "Open GitHub Releases to download the latest APK?"
			)
			prompt_msg = fallback_template % [latest_ver, current_ver]

	_apply_ui_state(
		DialogState.PROMPT,
		"Update Available",
		prompt_msg,
		"",
		false,
		0.0,
		"Update Now" if in_app_ready else "Update",
		"Later",
		true,
	)
	visible = true
	_focus_primary_or_secondary_action()
	return true


func show_checking() -> void:
	_ensure_dependencies()
	_connect_downloader()
	_cancel_active_download_quietly()
	_apply_ui_state(
		DialogState.CHECKING,
		"Checking for Updates",
		"Checking GitHub Releases for a newer version of SpellRun...",
		"",
		false,
		0.0,
		"",
		"Close",
		false,
	)
	visible = true
	_focus_primary_or_secondary_action()


func show_up_to_date(current_ver: String) -> void:
	_ensure_dependencies()
	_cancel_active_download_quietly()
	var ver_text: String = current_ver.strip_edges()
	var msg: String = (
		"You already have the latest version of SpellRun (v%s)." % ver_text
		if not ver_text.is_empty()
		else "You already have the latest version of SpellRun."
	)
	_apply_ui_state(
		DialogState.UP_TO_DATE,
		"Up to Date",
		msg,
		"",
		false,
		0.0,
		"Check Again",
		"Close",
		true,
	)
	visible = true
	_focus_primary_or_secondary_action()


func show_check_error(message: String = "") -> void:
	_ensure_dependencies()
	_cancel_active_download_quietly()
	_last_failed_mode = "check"
	var msg: String = message.strip_edges()
	if msg.is_empty():
		msg = "Could not reach GitHub Releases right now. Check your connection and try again."
	_apply_ui_state(
		DialogState.ERROR,
		"Update Check Failed",
		msg,
		"",
		false,
		0.0,
		"Retry",
		"Close",
		true,
	)
	visible = true
	_focus_primary_or_secondary_action()


func dismiss() -> void:
	_cancel_active_download_quietly()
	_state = DialogState.HIDDEN
	visible = false
	dismissed.emit()


func _ensure_dependencies() -> void:
	if native_bridge == null:
		native_bridge = NativeUpdaterBridge.new()
	if not is_instance_valid(downloader):
		var existing: Node = get_node_or_null("UpdateDownloader")
		if existing is UpdateDownloader:
			downloader = existing as UpdateDownloader
		else:
			downloader = UpdateDownloader.new()
			downloader.name = "UpdateDownloader"
			add_child(downloader)


func _can_update_in_app() -> bool:
	if native_bridge == null or not native_bridge.is_native_installer_available():
		return false
	var apk_url: String = String(_current_update_info.get("apk_download_url", "")).strip_edges()
	var sha_url: String = String(_current_update_info.get("sha256_download_url", "")).strip_edges()
	var apk_name: String = String(_current_update_info.get("apk_asset_name", "")).strip_edges()
	var apk_size: int = int(_current_update_info.get("apk_size_bytes", 0))
	return (
		UpdateDownloader.is_allowed_download_url(apk_url)
		and UpdateDownloader.is_allowed_download_url(sha_url)
		and UpdateDownloader.is_safe_apk_filename(apk_name)
		and apk_size >= 0
		and apk_size <= UpdateDownloader.MAX_APK_BYTES
	)


func _start_in_app_download() -> void:
	_ensure_dependencies()
	_connect_downloader()
	_last_failed_mode = "download"
	var latest_ver: String = String(_current_update_info.get("latest_version", "")).strip_edges()
	var dl_msg: String = (
		"Downloading SpellRun v%s..." % latest_ver
		if not latest_ver.is_empty()
		else "Downloading SpellRun update..."
	)
	_apply_ui_state(
		DialogState.DOWNLOADING,
		"Downloading Update",
		dl_msg,
		"Preparing secure download...",
		true,
		0.0,
		"",
		"Cancel",
		false,
	)
	visible = true
	_focus_primary_or_secondary_action()
	if is_instance_valid(downloader):
		downloader.start_download(_current_update_info)


func _attempt_native_install() -> void:
	if native_bridge == null or _verified_apk_path.is_empty():
		_verified_apk_path = ""
		_show_download_error(
			"Verified package was missing. Please download the update again.", "download"
		)
		return

	var res: Dictionary = native_bridge.install_apk(_verified_apk_path)
	if bool(res.get("ok", false)):
		_state = DialogState.HIDDEN
		visible = false
		install_launched.emit(_verified_apk_path)
		return

	var code: String = String(res.get("code", ""))
	if code == "permission_required":
		var asset_name: String = String(
			_current_update_info.get("apk_asset_name", _verified_apk_path.get_file())
		)
		var perm_msg: String = (
			"Enable 'Allow from this source' in Android Settings so SpellRun can install "
			+ "the verified update. Your saves remain safe."
		)
		_apply_ui_state(
			DialogState.PERMISSION_REQUIRED,
			"Allow App Installs",
			perm_msg,
			"Verified package ready: %s" % asset_name,
			false,
			100.0,
			"Open Settings",
			"Later",
			true,
		)
		visible = true
		_focus_primary_or_secondary_action()
		return

	if code == "missing_file" or code == "invalid_path":
		_verified_apk_path = ""
		_show_download_error(
			String(res.get("message", "Verified update package could not be found.")), "download"
		)
		return

	if code == "unavailable":
		_verified_apk_path = ""
		_show_download_error(
			String(res.get("message", "In-app installation is unavailable on this device.")),
			"browser",
		)
		return

	_show_download_error(
		String(res.get("message", "Could not launch the Android installer.")), "install"
	)


func _show_download_error(message: String, failed_mode: String = "download") -> void:
	_last_failed_mode = failed_mode
	_apply_ui_state(
		DialogState.ERROR,
		"Update Failed",
		message,
		"",
		false,
		0.0,
		"Retry",
		"Close",
		true,
	)
	visible = true
	_focus_primary_or_secondary_action()


func _cancel_active_download_quietly() -> void:
	if (
		(_state == DialogState.DOWNLOADING or _state == DialogState.VERIFYING)
		and is_instance_valid(downloader)
		and downloader.is_busy()
	):
		downloader.cancel_download()


func _focus_primary_or_secondary_action() -> void:
	if (
		is_instance_valid(update_button)
		and update_button.visible
		and update_button.is_visible_in_tree()
	):
		update_button.grab_focus()
	elif (
		is_instance_valid(later_button)
		and later_button.visible
		and later_button.is_visible_in_tree()
	):
		later_button.grab_focus()


func _apply_ui_state(
	next_state: DialogState,
	title_text: String,
	msg_text: String,
	status_text: String,
	show_progress: bool,
	progress_pct: float,
	primary_text: String,
	secondary_text: String,
	show_primary: bool,
) -> void:
	_state = next_state
	if is_instance_valid(title_label):
		title_label.text = title_text
	if is_instance_valid(message_label):
		message_label.text = msg_text
	if is_instance_valid(status_label):
		status_label.visible = not status_text.is_empty()
		status_label.text = status_text
	if is_instance_valid(progress_bar):
		progress_bar.visible = show_progress
		progress_bar.value = clampf(progress_pct, 0.0, 100.0)
	if is_instance_valid(update_button):
		update_button.visible = show_primary and not primary_text.is_empty()
		if not primary_text.is_empty():
			update_button.text = primary_text
	if is_instance_valid(later_button):
		later_button.visible = not secondary_text.is_empty()
		if not secondary_text.is_empty():
			later_button.text = secondary_text


func _on_update_pressed() -> void:
	match _state:
		DialogState.PROMPT:
			if _can_update_in_app():
				_start_in_app_download()
			else:
				_open_release_in_browser()
		DialogState.PERMISSION_REQUIRED:
			if native_bridge != null:
				native_bridge.open_install_permission_settings()
			var latest_ver: String = (
				String(_current_update_info.get("latest_version", "")).strip_edges()
			)
			var ready_msg: String = (
				"Once permission is enabled, tap Install to update to SpellRun v%s." % latest_ver
				if not latest_ver.is_empty()
				else "Once permission is enabled, tap Install to apply the update."
			)
			_apply_ui_state(
				DialogState.READY_TO_INSTALL,
				"Ready to Install",
				ready_msg,
				"Package verified and waiting on device.",
				false,
				100.0,
				"Install",
				"Later",
				true,
			)
		DialogState.READY_TO_INSTALL:
			_attempt_native_install()
		DialogState.UP_TO_DATE:
			show_checking()
			manual_check_requested.emit()
		DialogState.ERROR:
			if _last_failed_mode == "check":
				show_checking()
				manual_check_requested.emit()
			elif _last_failed_mode == "install" and not _verified_apk_path.is_empty():
				_attempt_native_install()
			elif _last_failed_mode == "browser":
				_open_release_in_browser()
			elif not _current_update_info.is_empty() and _can_update_in_app():
				_start_in_app_download()
			else:
				_open_release_in_browser()
		_:
			pass


func _open_release_in_browser() -> void:
	if not UpdateChecker.is_allowed_release_url(_release_url):
		dismiss()
		return
	var target_url: String = _release_url
	_state = DialogState.HIDDEN
	visible = false
	if url_opener.is_valid():
		url_opener.call(target_url)
	else:
		OS.shell_open(target_url)
	update_requested.emit(target_url)


func _on_later_pressed() -> void:
	dismiss()


func _on_download_progress(downloaded_bytes: int, total_bytes: int, ratio: float) -> void:
	if _state != DialogState.DOWNLOADING:
		return
	if is_instance_valid(progress_bar):
		progress_bar.visible = true
		progress_bar.value = clampf(ratio * 100.0, 0.0, 100.0)
	if is_instance_valid(status_label):
		status_label.visible = true
		if total_bytes > 0:
			var dl_mb: float = float(downloaded_bytes) / 1048576.0
			var total_mb: float = float(total_bytes) / 1048576.0
			status_label.text = "%.1f MB / %.1f MB" % [dl_mb, total_mb]
		else:
			var dl_only_mb: float = float(downloaded_bytes) / 1048576.0
			status_label.text = "Downloaded %.1f MB..." % dl_only_mb


func _on_verification_started() -> void:
	if _state != DialogState.DOWNLOADING and _state != DialogState.VERIFYING:
		return
	_apply_ui_state(
		DialogState.VERIFYING,
		"Verifying Update",
		"Checking package integrity before installation...",
		"Verifying SHA-256 signature...",
		true,
		100.0,
		"",
		"Cancel",
		false,
	)
	_focus_primary_or_secondary_action()


func _on_download_verified(apk_user_path: String, _sha256_hex: String) -> void:
	if _state != DialogState.DOWNLOADING and _state != DialogState.VERIFYING:
		return
	_verified_apk_path = apk_user_path
	_attempt_native_install()


func _on_download_failed(_error_code: String, error_message: String) -> void:
	if _state != DialogState.DOWNLOADING and _state != DialogState.VERIFYING:
		return
	_verified_apk_path = ""
	_show_download_error(error_message, "download")


func _on_download_cancelled() -> void:
	_verified_apk_path = ""


func _sync_display_safe_area() -> void:
	var container: MarginContainer = (
		safe_margin if is_instance_valid(safe_margin) else get_node_or_null("SafeMargin")
		as MarginContainer
	)
	SafeAreaHelpers.sync_from_display(container, self, MIN_EDGE_MARGIN, true)


func _connect_controls() -> void:
	if (
		is_instance_valid(update_button)
		and not update_button.pressed.is_connected(_on_update_pressed)
	):
		update_button.pressed.connect(_on_update_pressed)
	if is_instance_valid(later_button) and not later_button.pressed.is_connected(_on_later_pressed):
		later_button.pressed.connect(_on_later_pressed)
	var vp: Viewport = get_viewport()
	if vp != null:
		_bound_viewport = vp
		if not vp.size_changed.is_connected(_sync_display_safe_area):
			vp.size_changed.connect(_sync_display_safe_area)


func _disconnect_controls() -> void:
	if is_instance_valid(update_button) and update_button.pressed.is_connected(_on_update_pressed):
		update_button.pressed.disconnect(_on_update_pressed)
	if is_instance_valid(later_button) and later_button.pressed.is_connected(_on_later_pressed):
		later_button.pressed.disconnect(_on_later_pressed)
	var vp: Viewport = _bound_viewport if is_instance_valid(_bound_viewport) else get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_display_safe_area):
		vp.size_changed.disconnect(_sync_display_safe_area)
	_bound_viewport = null


func _connect_downloader() -> void:
	if not is_instance_valid(downloader):
		return
	var pairs: Array[Array] = [
		[downloader.download_progress, _on_download_progress],
		[downloader.verification_started, _on_verification_started],
		[downloader.download_verified, _on_download_verified],
		[downloader.download_failed, _on_download_failed],
		[downloader.download_cancelled, _on_download_cancelled],
	]
	for pair: Array in pairs:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if not sig.is_connected(cb):
			sig.connect(cb)


func _disconnect_downloader() -> void:
	if not is_instance_valid(downloader):
		return
	var pairs: Array[Array] = [
		[downloader.download_progress, _on_download_progress],
		[downloader.verification_started, _on_verification_started],
		[downloader.download_verified, _on_download_verified],
		[downloader.download_failed, _on_download_failed],
		[downloader.download_cancelled, _on_download_cancelled],
	]
	for pair: Array in pairs:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if sig.is_connected(cb):
			sig.disconnect(cb)
