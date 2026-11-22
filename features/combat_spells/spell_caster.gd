class_name SpellCaster
extends Node2D

## Player/entity spell-casting controller managing active slots, cooldowns, and VFX spawns.

signal spell_spawned(slot_index: int, spell: SpellResource, delivery_node: Node2D)

const INPUT_ACTIONS: Array[StringName] = [
	&"cast_spell_1",
	&"cast_spell_2",
]
const PROJECTILE_SCENE_PATH: String = "res://features/combat_spells/spell_projectile.tscn"
const AOE_SCENE_PATH: String = "res://features/combat_spells/spell_aoe_burst.tscn"

@export var handle_input_actions: bool = true
@export var enable_hit_stop: bool = true
@export var muzzle_offset: Vector2 = Vector2(32.0, -4.0)

var spell_book: SpellBook = null
var current_stats: MageStats = MageStats.new()
var projectile_parent: Node = null

var _projectile_scene: PackedScene = null
var _aoe_scene: PackedScene = null
var _triggered_hit_stop: bool = false


static func ensure_input_actions() -> void:
	for action: StringName in INPUT_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)


func _enter_tree() -> void:
	_connect_events()


func _ready() -> void:
	ensure_input_actions()
	_ensure_spell_book()


func _exit_tree() -> void:
	_disconnect_events()
	if _triggered_hit_stop:
		_triggered_hit_stop = false
		JuiceHelpers.reset_time_scale()


func _physics_process(delta: float) -> void:
	_ensure_spell_book().step_cooldowns(delta)
	if handle_input_actions:
		if InputMap.has_action(&"cast_spell_1") and Input.is_action_just_pressed(&"cast_spell_1"):
			cast_slot(0)
		if InputMap.has_action(&"cast_spell_2") and Input.is_action_just_pressed(&"cast_spell_2"):
			cast_slot(1)


func get_facing_direction() -> int:
	var owner_node: Node = get_parent()
	if owner_node != null:
		var raw_facing: Variant = owner_node.get(&"facing_direction")
		if raw_facing is int:
			return -1 if (raw_facing as int) < 0 else 1
	return 1


func get_remaining_cooldown(slot_index: int) -> float:
	return _ensure_spell_book().get_remaining_cooldown(slot_index)


func equip_spell(slot_index: int, spell_id: StringName) -> bool:
	return _ensure_spell_book().equip_spell_to_slot(slot_index, spell_id)


func unlock_spell(spell_id: StringName) -> bool:
	return _ensure_spell_book().unlock_spell(spell_id)


func apply_save_dictionary(profile: Dictionary) -> void:
	_ensure_spell_book().apply_save_dictionary(profile)


func clear_cooldowns() -> void:
	_ensure_spell_book().clear_cooldowns()


func get_equipped_spell_name(slot_index: int) -> String:
	return _ensure_spell_book().get_equipped_spell_name(slot_index)


func cast_slot(slot_index: int) -> Node2D:
	if not is_inside_tree():
		return null
	var book: SpellBook = _ensure_spell_book()
	var packed: PackedScene = _resolve_delivery_scene(slot_index, book)
	if packed == null:
		return null

	var cast_result: Dictionary = book.try_start_cast(slot_index, current_stats)
	var spell: SpellResource = cast_result.get("spell", null) as SpellResource
	if not cast_result.get("ok", false) or spell == null:
		return null

	var damage: float = float(cast_result.get("damage", 0.0))
	var delivery_node: Node2D = _instantiate_delivery(packed, spell, get_facing_direction(), damage)
	if delivery_node == null:
		return null

	var safe_spell: SpellResource = spell.clone_deep()
	spell_spawned.emit(slot_index, safe_spell, delivery_node)
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"spell_cast"):
		Signal(bus, &"spell_cast").emit(safe_spell)
	return delivery_node


func _resolve_delivery_scene(slot_index: int, book: SpellBook) -> PackedScene:
	if not book.can_cast_slot(slot_index):
		return null
	var preview_spell: SpellResource = book.get_equipped_spell(slot_index)
	if preview_spell == null:
		return null
	var is_aoe: bool = preview_spell.delivery_type == SpellResource.DELIVERY_AOE
	return _get_aoe_scene() if is_aoe else _get_projectile_scene()


func _instantiate_delivery(
	packed: PackedScene, spell: SpellResource, facing: int, damage: float
) -> Node2D:
	var is_aoe: bool = spell.delivery_type == SpellResource.DELIVERY_AOE
	var container: Node = _resolve_spawn_container()
	var spawn_pos: Vector2 = global_position
	if not is_aoe:
		spawn_pos += Vector2(float(facing) * muzzle_offset.x, muzzle_offset.y)

	var instance: Node2D = packed.instantiate() as Node2D
	if instance == null:
		return null

	if instance is SpellAoeBurst:
		var burst: SpellAoeBurst = instance as SpellAoeBurst
		burst.configure(spell, damage, get_parent())
		burst.target_hit.connect(_on_delivery_target_hit.bind(burst.feedback_tier))
	elif instance is SpellProjectile:
		var proj: SpellProjectile = instance as SpellProjectile
		proj.configure(spell, facing, damage, get_parent())
		proj.target_hit.connect(_on_delivery_target_hit.bind(proj.feedback_tier))

	container.add_child(instance)
	instance.global_position = spawn_pos
	return instance


func _resolve_spawn_container() -> Node:
	if is_instance_valid(projectile_parent) and projectile_parent.is_inside_tree():
		return projectile_parent
	var owner_node: Node = get_parent()
	if is_instance_valid(owner_node) and owner_node.is_inside_tree():
		var world_node: Node = owner_node.get_parent()
		if is_instance_valid(world_node) and world_node.is_inside_tree():
			return world_node
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree != null:
		if is_instance_valid(tree.current_scene):
			return tree.current_scene
		if is_instance_valid(tree.root):
			return tree.root
	return self


func _ensure_spell_book() -> SpellBook:
	if spell_book == null:
		spell_book = SpellBook.create_with_defaults(true)
		spell_book.register_fused_defaults()
	return spell_book


func _get_projectile_scene() -> PackedScene:
	if _projectile_scene == null:
		_projectile_scene = load(PROJECTILE_SCENE_PATH) as PackedScene
	return _projectile_scene


func _get_aoe_scene() -> PackedScene:
	if _aoe_scene == null:
		_aoe_scene = load(AOE_SCENE_PATH) as PackedScene
	return _aoe_scene


func _get_event_bus() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameEvents")


func _event_bindings() -> Array[Array]:
	return [
		[&"spell_cast_requested", _on_spell_cast_requested],
		[&"stats_recalculated", _on_stats_recalculated],
		[&"save_loaded", _on_save_loaded],
		[&"spell_fused", _on_spell_fused],
	]


func _connect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	for binding: Array in _event_bindings():
		var sig_name: StringName = binding[0] as StringName
		var cb: Callable = binding[1] as Callable
		if bus.has_signal(sig_name):
			var sig := Signal(bus, sig_name)
			if not sig.is_connected(cb):
				sig.connect(cb)


func _disconnect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	for binding: Array in _event_bindings():
		var sig_name: StringName = binding[0] as StringName
		var cb: Callable = binding[1] as Callable
		if bus.has_signal(sig_name):
			var sig := Signal(bus, sig_name)
			if sig.is_connected(cb):
				sig.disconnect(cb)


func _on_spell_cast_requested(slot_index: int) -> void:
	if is_physics_processing():
		cast_slot(slot_index)


func _on_stats_recalculated(stats: MageStats) -> void:
	if stats == null:
		current_stats = MageStats.new()
		return
	var clone: MageStats = stats.clone_deep()
	if clone == null:
		return
	clone.spell_power = maxf(clone.spell_power, 0.0) if is_finite(clone.spell_power) else 0.0
	var raw_speed: float = clone.cast_speed_multiplier
	clone.cast_speed_multiplier = clampf(
		raw_speed if is_finite(raw_speed) else MageStats.BASE_CAST_SPEED_MULTIPLIER,
		MageStats.MIN_CAST_SPEED_MULTIPLIER,
		MageStats.MAX_CAST_SPEED_MULTIPLIER,
	)
	current_stats = clone


func _on_save_loaded(profile: Dictionary) -> void:
	_ensure_spell_book().apply_save_dictionary(profile)


func _on_spell_fused(result_spell: SpellResource, _currency_spent: int) -> void:
	if result_spell == null or not result_spell.is_valid():
		return
	var book: SpellBook = _ensure_spell_book()
	if book.register_spell(result_spell):
		book.unlock_spell(result_spell.id)


func _on_delivery_target_hit(
	_target: Node, _damage: float, _world_position: Vector2, feedback_tier: StringName
) -> void:
	if not is_inside_tree() or not enable_hit_stop or Engine.time_scale < 0.99:
		return
	if feedback_tier == JuiceHelpers.TIER_MEDIUM or feedback_tier == JuiceHelpers.TIER_LARGE:
		var profile: Dictionary = JuiceHelpers.get_tier_profile(feedback_tier)
		var hit_stop: float = float(profile.get("hit_stop_sec", 0.0))
		if hit_stop > 0.0:
			_triggered_hit_stop = true
			JuiceHelpers.trigger_hit_stop(get_tree(), hit_stop, 0.05)
