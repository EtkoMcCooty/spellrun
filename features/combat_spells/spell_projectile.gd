class_name SpellProjectile
extends Area2D

## Linear elemental projectile or piercing storm beam with deduped impact and knockback.

signal target_hit(target: Node, damage: float, world_position: Vector2)

@export_range(10.0, 3000.0, 10.0, "or_greater") var speed: float = 520.0
@export_range(0.05, 10.0, 0.05, "or_greater") var lifetime_sec: float = 1.6
@export_range(1, 20, 1, "or_greater") var pierce_count: int = 1
@export_range(0.0, 2000.0, 10.0, "or_greater") var knockback_force: float = 180.0
@export var knockback_lift: float = -90.0

var spell: SpellResource = null
var direction: int = 1
var damage: float = 0.0
var caster: Node = null
var feedback_tier: StringName = JuiceHelpers.TIER_SMALL

var _elapsed_sec: float = 0.0
var _remaining_pierce: int = 1
var _expired: bool = false
var _hit_instance_ids: Dictionary[int, bool] = {}

@onready var sprite: Sprite2D = $Sprite2D


func _enter_tree() -> void:
	_connect_collision_signals()


func _ready() -> void:
	_remaining_pierce = maxi(pierce_count, 1)
	_connect_collision_signals()
	_update_visuals()


func _exit_tree() -> void:
	_disconnect_collision_signals()


func _physics_process(delta: float) -> void:
	step_projectile(delta)


func configure(
	next_spell: SpellResource,
	next_direction: int,
	next_damage: float,
	next_caster: Node = null,
) -> void:
	spell = next_spell.clone_deep() if next_spell != null else null
	direction = -1 if next_direction < 0 else 1
	damage = maxf(next_damage, 0.0) if is_finite(next_damage) else 0.0
	caster = next_caster
	_elapsed_sec = 0.0
	_expired = false
	_hit_instance_ids.clear()

	if spell != null and spell.delivery_type == SpellResource.DELIVERY_BEAM:
		speed = 840.0
		lifetime_sec = 1.0
		pierce_count = 3
		knockback_force = 260.0
		feedback_tier = JuiceHelpers.TIER_MEDIUM
	else:
		speed = 520.0
		lifetime_sec = 1.6
		pierce_count = 1
		knockback_force = 180.0
		feedback_tier = JuiceHelpers.TIER_SMALL

	_remaining_pierce = pierce_count
	_update_visuals()


func step_projectile(delta: float) -> void:
	if _expired or not is_finite(delta) or delta <= 0.0:
		return
	var safe_speed: float = maxf(speed, 0.0) if is_finite(speed) else 520.0
	position.x += float(direction) * safe_speed * delta
	_scan_overlaps()
	if _expired:
		return
	_elapsed_sec += delta
	var safe_life: float = maxf(lifetime_sec, 0.05) if is_finite(lifetime_sec) else 1.6
	if _elapsed_sec >= safe_life:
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

	_remaining_pierce -= 1
	if _remaining_pierce <= 0:
		_expire()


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


func _update_visuals() -> void:
	var sprite_node: Sprite2D = (
		sprite if is_instance_valid(sprite) else get_node_or_null("Sprite2D") as Sprite2D
	)
	if sprite_node == null:
		return
	var frame_idx: int = SpellBook.get_vfx_frame(spell.element) if spell != null else 0
	sprite_node.frame = clampi(frame_idx, 0, 3) if frame_idx >= 0 else 0
	sprite_node.flip_h = direction < 0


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
