class_name UpdatePromptDialog
extends Control

## Non-blocking startup modal informing the player when a newer SpellRun release is available.

signal update_requested(release_url: String)
signal dismissed

const MIN_EDGE_MARGIN: int = 24

var url_opener: Callable = Callable()
var _release_url: String = ""
var _bound_viewport: Viewport = null

@onready var safe_margin: MarginContainer = get_node("SafeMargin") as MarginContainer
@onready var title_label: Label = (
	get_node("SafeMargin/CenterHolder/DialogCard/CardMargin/CardBody/TitleLabel") as Label
)
@onready var message_label: Label = (
	get_node("SafeMargin/CenterHolder/DialogCard/CardMargin/CardBody/MessageLabel") as Label
)
@onready var update_button: Button = (
	get_node("SafeMargin/CenterHolder/DialogCard/CardMargin/CardBody/ActionsRow/UpdateButton")
	as Button
)
@onready var later_button: Button = (
	get_node("SafeMargin/CenterHolder/DialogCard/CardMargin/CardBody/ActionsRow/LaterButton")
	as Button
)


func _enter_tree() -> void:
	if is_node_ready():
		_connect_controls()
		_sync_display_safe_area()


func _ready() -> void:
	_connect_controls()
	_sync_display_safe_area()


func _exit_tree() -> void:
	_disconnect_controls()


func show_update(update_info: Dictionary) -> bool:
	var candidate_url: String = String(update_info.get("release_url", "")).strip_edges()
	var latest_ver: String = String(update_info.get("latest_version", "")).strip_edges()
	var current_ver: String = String(update_info.get("current_version", "")).strip_edges()
	if not UpdateChecker.is_allowed_release_url(candidate_url) or latest_ver.is_empty():
		visible = false
		_release_url = ""
		return false

	_release_url = candidate_url
	if is_instance_valid(title_label):
		title_label.text = "Update Available"
	if is_instance_valid(message_label):
		if current_ver.is_empty():
			message_label.text = (
				"SpellRun v%s is available to download from GitHub Releases." % latest_ver
			)
		else:
			message_label.text = (
				"SpellRun v%s is available (installed: v%s). Open GitHub Releases to download the latest APK?"
				% [latest_ver, current_ver]
			)
	visible = true
	if is_instance_valid(update_button) and update_button.is_visible_in_tree():
		update_button.grab_focus()
	return true


func dismiss() -> void:
	visible = false
	dismissed.emit()


func _on_update_pressed() -> void:
	if not UpdateChecker.is_allowed_release_url(_release_url):
		dismiss()
		return
	var target_url: String = _release_url
	visible = false
	if url_opener.is_valid():
		url_opener.call(target_url)
	else:
		OS.shell_open(target_url)
	update_requested.emit(target_url)


func _on_later_pressed() -> void:
	dismiss()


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
