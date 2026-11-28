extends Node2D

## Root application shell managing Hub, Stage transitions, and persistent SaveManager.

enum Route {
	HUB,
	STAGE,
}

const ROUTE_HUB: StringName = &"hub"
const ROUTE_STAGE_PREFIX: String = "stage_"
const HUB_SCENE_PATH: String = "res://features/hub/hub_screen.tscn"
const STAGE_1_SCENE_PATH: String = "res://features/stages/stage_1.tscn"
const STAGE_2_SCENE_PATH: String = "res://features/stages/stage_2.tscn"

var current_route: Route = Route.HUB
var active_stage_id: int = 0
var save_manager: SaveManager = null
var update_checker: UpdateChecker = null
var _route_factories: Dictionary[StringName, Callable] = {}
var _transition_seq: int = 0
var _pending_update_info: Dictionary = {}
var _update_prompt_dismissed: bool = false
var _manual_check_pending: bool = false

@onready var scene_container: Node2D = $SceneContainer


func _ready() -> void:
	_connect_events()
	save_manager = _ensure_save_manager()
	update_checker = _ensure_update_checker()
	UpdateDownloader.cleanup_stale_updates()
	_register_default_routes()
	if is_instance_valid(save_manager):
		save_manager.load_or_init_profile()
	navigate_to_hub()
	if is_instance_valid(update_checker):
		update_checker.check_for_updates()


func _exit_tree() -> void:
	_disconnect_events()
	if is_instance_valid(update_checker):
		if update_checker.update_available.is_connected(_on_update_available):
			update_checker.update_available.disconnect(_on_update_available)
		if update_checker.check_completed.is_connected(_on_update_check_completed):
			update_checker.check_completed.disconnect(_on_update_check_completed)


func register_route(route_key: StringName, factory: Callable) -> void:
	if route_key == &"" or not factory.is_valid():
		push_warning("Main.register_route ignored invalid route registration.")
		return
	_route_factories[route_key] = factory


func _register_default_routes() -> void:
	var defaults: Dictionary[StringName, String] = {
		ROUTE_HUB: HUB_SCENE_PATH,
		&"stage_1": STAGE_1_SCENE_PATH,
		&"stage_2": STAGE_2_SCENE_PATH,
	}
	for route_key: StringName in defaults:
		if _route_factories.has(route_key):
			continue
		var path: String = defaults[route_key]
		if ResourceLoader.exists(path):
			_route_factories[route_key] = _instantiate_packed_scene.bind(path)


func _instantiate_packed_scene(scene_path: String) -> Node:
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		return null
	return packed.instantiate()


func navigate_to_hub() -> Node:
	var hub_scene: Node = _instantiate_route(ROUTE_HUB, "HubPlaceholder")
	return _transition_to(Route.HUB, 0, hub_scene)


func navigate_to_stage(stage_id: int) -> Node:
	if stage_id <= 0:
		push_warning("Main.navigate_to_stage ignored invalid stage_id: %d" % stage_id)
		return null
	var stage_key: StringName = StringName("%s%d" % [ROUTE_STAGE_PREFIX, stage_id])
	var stage_scene: Node = _instantiate_route(stage_key, "Stage%dPlaceholder" % stage_id)
	return _transition_to(Route.STAGE, stage_id, stage_scene)


func get_active_scene() -> Node:
	var container: Node2D = _get_scene_container()
	if container == null or container.get_child_count() == 0:
		return null
	var active: Node = container.get_child(0)
	if not is_instance_valid(active) or active.is_queued_for_deletion():
		return null
	return active


func _ensure_save_manager() -> SaveManager:
	var existing: Node = get_node_or_null("SaveManager")
	if existing is SaveManager:
		return existing as SaveManager
	if existing != null:
		remove_child(existing)
		existing.queue_free()
	var mgr := SaveManager.new()
	mgr.name = "SaveManager"
	add_child(mgr)
	return mgr


func _ensure_update_checker() -> UpdateChecker:
	var existing: Node = get_node_or_null("UpdateChecker")
	var checker: UpdateChecker = existing as UpdateChecker
	if checker == null:
		if existing != null:
			remove_child(existing)
			existing.queue_free()
		checker = UpdateChecker.new()
		checker.name = "UpdateChecker"
		add_child(checker)
	if not checker.update_available.is_connected(_on_update_available):
		checker.update_available.connect(_on_update_available)
	if not checker.check_completed.is_connected(_on_update_check_completed):
		checker.check_completed.connect(_on_update_check_completed)
	return checker


func _connect_events() -> void:
	var bus: Node = get_node_or_null("/root/GameEvents")
	if bus == null:
		return
	var hub_sig := Signal(bus, &"hub_requested")
	if bus.has_signal(&"hub_requested") and not hub_sig.is_connected(_on_hub_requested):
		hub_sig.connect(_on_hub_requested, CONNECT_DEFERRED)
	var stage_sig := Signal(bus, &"stage_requested")
	if bus.has_signal(&"stage_requested") and not stage_sig.is_connected(_on_stage_requested):
		stage_sig.connect(_on_stage_requested, CONNECT_DEFERRED)


func _disconnect_events() -> void:
	var bus: Node = get_node_or_null("/root/GameEvents")
	if bus == null:
		return
	var hub_sig := Signal(bus, &"hub_requested")
	if bus.has_signal(&"hub_requested") and hub_sig.is_connected(_on_hub_requested):
		hub_sig.disconnect(_on_hub_requested)
	var stage_sig := Signal(bus, &"stage_requested")
	if bus.has_signal(&"stage_requested") and stage_sig.is_connected(_on_stage_requested):
		stage_sig.disconnect(_on_stage_requested)


func _get_scene_container() -> Node2D:
	if is_instance_valid(scene_container):
		return scene_container
	var found: Node2D = get_node_or_null("SceneContainer") as Node2D
	return found if is_instance_valid(found) else null


func _instantiate_route(route_key: StringName, fallback_name: String) -> Node:
	if _route_factories.has(route_key):
		var factory: Callable = _route_factories[route_key]
		if factory.is_valid():
			var produced: Variant = factory.call()
			if produced is Node:
				var node: Node = produced as Node
				if is_instance_valid(node) and node.get_parent() == null:
					return node
		push_warning("Route factory '%s' failed to produce a valid unparented Node." % route_key)
	var placeholder := Node2D.new()
	placeholder.name = fallback_name
	return placeholder


func _transition_to(route: Route, stage_id: int, scene_instance: Node) -> Node:
	if not is_instance_valid(scene_instance):
		return null
	var container: Node2D = _get_scene_container()
	if container == null or scene_instance.get_parent() != null:
		if scene_instance.get_parent() == null:
			scene_instance.queue_free()
		return null
	_transition_seq += 1
	var my_seq: int = _transition_seq
	var existing_children: Array[Node] = container.get_children()
	for child: Node in existing_children:
		container.remove_child(child)
		child.queue_free()
	if my_seq != _transition_seq:
		scene_instance.queue_free()
		return null
	current_route = route
	active_stage_id = stage_id
	if is_instance_valid(save_manager) and scene_instance.has_method(&"hydrate_from_profile"):
		scene_instance.call(&"hydrate_from_profile", save_manager.get_profile().to_dictionary())
	if route == Route.HUB and scene_instance.has_signal(&"update_prompt_dismissed"):
		var sig := Signal(scene_instance, &"update_prompt_dismissed")
		if not sig.is_connected(_on_update_prompt_dismissed):
			sig.connect(_on_update_prompt_dismissed)
	if route == Route.HUB and scene_instance.has_signal(&"manual_update_check_requested"):
		var manual_sig := Signal(scene_instance, &"manual_update_check_requested")
		if not manual_sig.is_connected(_on_manual_update_check_requested):
			manual_sig.connect(_on_manual_update_check_requested)
	container.add_child(scene_instance)
	if route == Route.HUB:
		_try_present_update_prompt()
	return scene_instance


func _on_hub_requested() -> void:
	navigate_to_hub()


func _on_stage_requested(stage_id: int) -> void:
	navigate_to_stage(stage_id)


func _on_update_available(update_info: Dictionary) -> void:
	if bool(update_info.get("is_manual", false)):
		return
	if _update_prompt_dismissed:
		return
	_pending_update_info = update_info.duplicate(true)
	_try_present_update_prompt()


func _on_update_check_completed(outcome: Dictionary) -> void:
	var is_manual: bool = bool(outcome.get("is_manual", false))
	var status: String = String(outcome.get("status", ""))
	if not is_manual:
		return
	if not _manual_check_pending:
		return
	_manual_check_pending = false
	var active: Node = get_active_scene()
	if active == null or current_route != Route.HUB:
		return
	if status == "update_available" and active.has_method(&"show_update_prompt"):
		_update_prompt_dismissed = false
		_pending_update_info = outcome.duplicate(true)
		active.call(&"show_update_prompt", _pending_update_info)
	elif status == "up_to_date" and active.has_method(&"show_update_up_to_date"):
		active.call(&"show_update_up_to_date", String(outcome.get("current_version", "")))
	elif active.has_method(&"show_update_error"):
		active.call(&"show_update_error", "")


func _on_manual_update_check_requested() -> void:
	_manual_check_pending = true
	if is_instance_valid(update_checker):
		update_checker.check_for_updates(false, true)


func _try_present_update_prompt() -> void:
	if _update_prompt_dismissed or _pending_update_info.is_empty() or current_route != Route.HUB:
		return
	var active: Node = get_active_scene()
	if active != null and active.has_method(&"show_update_prompt"):
		active.call(&"show_update_prompt", _pending_update_info)


func _on_update_prompt_dismissed() -> void:
	_manual_check_pending = false
	_update_prompt_dismissed = true
	_pending_update_info.clear()
