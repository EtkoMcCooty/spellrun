class_name SpellAoeBurst
extends Area2D

## Expanding radial AoE spell burst applying deduped damage, knockback, and tween cleanup.

signal target_hit(target: Node, damage: float, world_position: Vector2)

@export_range(0.05, 5.0, 0.05, "or_greater") var duration_sec: float = 0.35
@export_range(0.0, 2000.0, 10.0, "or_greater") var knockback_force: float = 240.0
@export var knockback_lift: float = -130.0

var spell: SpellResource = null
var damage: float = 0.0
var caster: Node = null
var feedback_tier: StringName = JuiceHelpers.TIER_MEDIUM

var _elapsed_sec: float = 0.0
var _expired: bool = false
var _hit_instance_ids: Dictionary[int, bool] = {}
var _burst_tween: Tween = null

@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite2D


func _enter_tree() -> void:
	_connect_collision_signals()


func _ready() -> void:
	_connect_collision_signals()
	_update_visuals()
	_start_burst_tween()


func _exit_tree() -> void:
	_disconnect_collision_signals()
	if _burst_tween != null and _burst_tween.is_valid():
		_burst_tween.kill()
	_burst_tween = null
	var pivot: Node2D = _get_visual_pivot()
	if pivot != null:
		pivot.scale = Vector2.ONE


func _physics_process(delta: float) -> void:
	step_burst(delta)


func configure(next_spell: SpellResource, next_damage: float, next_caster: Node = null) -> void:
	spell = next_spell.clone_deep() if next_spell != null else null
	damage = maxf(next_damage, 0.0) if is_finite(next_damage) else 0.0
	caster = next_caster
	_elapsed_sec = 0.0
	_expired = false
	_hit_instance_ids.clear()
	_update_visuals()
	if is_inside_tree():
		_start_burst_tween()


func step_burst(delta: float) -> void:
	if _expired or not is_finite(delta) or delta <= 0.0:
		return
	_scan_overlaps()
	_elapsed_sec += delta
	var safe_duration: float = maxf(duration_sec, 0.05) if is_finite(duration_sec) else 0.35
	if _elapsed_sec >= safe_duration:
		_expire()


func _scan_overlaps() -> void:
	if not monitoring:
		return
	for body: Node2D in get_overlapping_bodies():
		if _expired:
			return
		_try_hit_target(body)
	for area: Area2D in get_overlapping_areas():
		if _expired:
			return
		_try_hit_target(area)


func _try_hit_target(target: Node) -> void:
	if _expired or target == null or not is_instance_valid(target):
		return
	if target == caster or target.is_queued_for_deletion():
		return
	if not target.has_method(&"apply_damage"):
		return
	var target_id: int = target.get_instance_id()
	if _hit_instance_ids.has(target_id):
		return
	_hit_instance_ids[target_id] = true

	var element: StringName = spell.element if spell != null else &"arcane"
	target.call(&"apply_damage", damage, element, global_position)
	if target.has_method(&"apply_knockback"):
		var safe_force: float = maxf(knockback_force, 0.0) if is_finite(knockback_force) else 0.0
		target.call(&"apply_knockback", global_position, safe_force, knockback_lift)

	target_hit.emit(target, damage, global_position)
	_emit_feedback()


func _expire() -> void:
	if _expired:
		return
	_expired = true
	set_deferred(&"monitoring", false)
	queue_free()


func _emit_feedback() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus != null and bus.has_signal(&"feedback_requested"):
		Signal(bus, &"feedback_requested").emit(feedback_tier, global_position)


func _start_burst_tween() -> void:
	var pivot: Node2D = _get_visual_pivot()
	if pivot == null or not is_inside_tree():
		return
	if _burst_tween != null and _burst_tween.is_valid():
		_burst_tween.kill()
	pivot.scale = Vector2(0.4, 0.4)
	var safe_duration: float = maxf(duration_sec, 0.05) if is_finite(duration_sec) else 0.35
	_burst_tween = pivot.create_tween()
	(
		_burst_tween
		. tween_property(pivot, "scale", Vector2(1.35, 1.35), safe_duration)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)


func _update_visuals() -> void:
	var sprite_node: Sprite2D = (
		sprite if is_instance_valid(sprite) else get_node_or_null("VisualPivot/Sprite2D")
		as Sprite2D
	)
	if sprite_node == null:
		return
	var frame_idx: int = SpellBook.get_vfx_frame(spell.element) if spell != null else 2
	sprite_node.frame = clampi(frame_idx, 0, 3) if frame_idx >= 0 else 2


func _get_visual_pivot() -> Node2D:
	if is_instance_valid(visual_pivot):
		return visual_pivot
	return get_node_or_null("VisualPivot") as Node2D


func _connect_collision_signals() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)


func _disconnect_collision_signals() -> void:
	if body_entered.is_connected(_on_body_entered):
		body_entered.disconnect(_on_body_entered)
	if area_entered.is_connected(_on_area_entered):
		area_entered.disconnect(_on_area_entered)


func _on_body_entered(body: Node2D) -> void:
	_try_hit_target(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit_target(area)
