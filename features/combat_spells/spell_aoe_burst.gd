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
var _feedback_emitted: bool = false
var _hit_instance_ids: Dictionary[int, bool] = {}
var _burst_tween: Tween = null

@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite2D


func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not area_entered.is_connected(_on_area_entered):
		area_entered.connect(_on_area_entered)
	_update_visuals()
	_start_burst_tween()


func _exit_tree() -> void:
	if _burst_tween != null and _burst_tween.is_valid():
		_burst_tween.kill()
	_burst_tween = null


func _physics_process(delta: float) -> void:
	step_burst(delta)


func configure(next_spell: SpellResource, next_damage: float, next_caster: Node = null) -> void:
	spell = next_spell.clone_deep() if next_spell != null else null
	damage = maxf(next_damage, 0.0) if is_finite(next_damage) else 0.0
	caster = next_caster
	_elapsed_sec = 0.0
	_expired = false
	_feedback_emitted = false
	_hit_instance_ids.clear()
	if is_node_ready():
		_update_visuals()
		_start_burst_tween()


func step_burst(delta: float) -> void:
	if _expired or not is_finite(delta) or delta <= 0.0:
		return
	# Poll overlaps on physics steps to catch targets already inside radius at spawn.
	_scan_overlaps()
	_elapsed_sec += delta
	var safe_duration: float = maxf(duration_sec, 0.05) if is_finite(duration_sec) else 0.35
	if _elapsed_sec >= safe_duration:
		_expire()


func _scan_overlaps() -> void:
	if not monitoring or not is_inside_tree():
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

	var hit_pos: Vector2 = global_position
	var element: StringName = spell.element if spell != null else &"arcane"
	target.call(&"apply_damage", damage, element, hit_pos)

	if (
		is_instance_valid(target)
		and not target.is_queued_for_deletion()
		and target.has_method(&"apply_knockback")
	):
		var safe_force: float = maxf(knockback_force, 0.0) if is_finite(knockback_force) else 0.0
		if safe_force > 0.0:
			var safe_lift: float = knockback_lift if is_finite(knockback_lift) else 0.0
			target.call(&"apply_knockback", hit_pos, safe_force, safe_lift)

	target_hit.emit(target, damage, hit_pos)
	if not _feedback_emitted:
		_feedback_emitted = true
		_emit_feedback(hit_pos)


func _expire() -> void:
	if _expired:
		return
	_expired = true
	set_deferred(&"monitoring", false)
	queue_free()


func _emit_feedback(hit_pos: Vector2) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus != null and bus.has_signal(&"feedback_requested"):
		Signal(bus, &"feedback_requested").emit(feedback_tier, hit_pos)


func _start_burst_tween() -> void:
	if not is_node_ready() or not is_instance_valid(visual_pivot) or not is_inside_tree():
		return
	if _burst_tween != null and _burst_tween.is_valid():
		_burst_tween.kill()
	visual_pivot.scale = Vector2(0.4, 0.4)
	var safe_duration: float = maxf(duration_sec, 0.05) if is_finite(duration_sec) else 0.35
	_burst_tween = visual_pivot.create_tween()
	(
		_burst_tween
		. tween_property(visual_pivot, "scale", Vector2(1.35, 1.35), safe_duration)
		. set_trans(Tween.TRANS_QUAD)
		. set_ease(Tween.EASE_OUT)
	)


func _update_visuals() -> void:
	if not is_node_ready() or not is_instance_valid(sprite):
		return
	var frame_idx: int = SpellBook.get_vfx_frame(spell.element) if spell != null else 2
	sprite.frame = clampi(frame_idx, 0, 3) if frame_idx >= 0 else 2


func _on_body_entered(body: Node2D) -> void:
	_try_hit_target(body)


func _on_area_entered(area: Area2D) -> void:
	_try_hit_target(area)
