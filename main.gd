extends Node2D

## Root application shell managing Hub and Stage scene transitions via GameEvents.

enum Route {
	HUB,
	STAGE,
}

const ROUTE_HUB: StringName = &"hub"
const ROUTE_STAGE_PREFIX: String = "stage_"

var current_route: Route = Route.HUB
var active_stage_id: int = 0
var _route_factories: Dictionary[StringName, Callable] = {}

@onready var scene_container: Node2D = $SceneContainer


func _ready() -> void:
	_connect_events()
	navigate_to_hub()


func _exit_tree() -> void:
	_disconnect_events()


func register_route(route_key: StringName, factory: Callable) -> void:
	if route_key == &"" or not factory.is_valid():
		return
	_route_factories[route_key] = factory


func navigate_to_hub() -> Node:
	current_route = Route.HUB
	active_stage_id = 0
	var hub_scene: Node = _instantiate_route(ROUTE_HUB, "HubPlaceholder")
	_mount_scene(hub_scene)
	return hub_scene


func navigate_to_stage(stage_id: int) -> Node:
	var safe_stage_id: int = maxi(stage_id, 1)
	current_route = Route.STAGE
	active_stage_id = safe_stage_id
	var stage_key: StringName = StringName("%s%d" % [ROUTE_STAGE_PREFIX, safe_stage_id])
	var stage_scene: Node = _instantiate_route(stage_key, "Stage%dPlaceholder" % safe_stage_id)
	_mount_scene(stage_scene)
	return stage_scene


func get_active_scene() -> Node:
	var container: Node2D = _get_scene_container()
	if container == null or container.get_child_count() == 0:
		return null
	return container.get_child(0)


func _connect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	if not bus.is_connected("hub_requested", _on_hub_requested):
		bus.connect("hub_requested", _on_hub_requested)
	if not bus.is_connected("stage_requested", _on_stage_requested):
		bus.connect("stage_requested", _on_stage_requested)


func _disconnect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	if bus.is_connected("hub_requested", _on_hub_requested):
		bus.disconnect("hub_requested", _on_hub_requested)
	if bus.is_connected("stage_requested", _on_stage_requested):
		bus.disconnect("stage_requested", _on_stage_requested)


func _get_event_bus() -> Node:
	return get_node_or_null("/root/GameEvents")


func _get_scene_container() -> Node2D:
	if scene_container != null:
		return scene_container
	return get_node_or_null("SceneContainer") as Node2D


func _instantiate_route(route_key: StringName, fallback_name: String) -> Node:
	if _route_factories.has(route_key):
		var factory: Callable = _route_factories[route_key]
		if factory.is_valid():
			var produced: Variant = factory.call()
			if produced is Node:
				return produced as Node
	var placeholder := Node2D.new()
	placeholder.name = fallback_name
	return placeholder


func _mount_scene(scene_instance: Node) -> void:
	var container: Node2D = _get_scene_container()
	if container == null or scene_instance == null:
		return
	var existing_children: Array[Node] = container.get_children()
	for child: Node in existing_children:
		container.remove_child(child)
		child.queue_free()
	container.add_child(scene_instance)


func _on_hub_requested() -> void:
	navigate_to_hub()


func _on_stage_requested(stage_id: int) -> void:
	navigate_to_stage(stage_id)
