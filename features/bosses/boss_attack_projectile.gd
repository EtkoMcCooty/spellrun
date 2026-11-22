class_name BossAttackProjectile
extends Area2D

## Telegraphed enemy or boss projectile targeting PlayerMage.

const DEFAULT_SPEED: float = 340.0
const DEFAULT_LIFETIME_SEC: float = 2.4

var velocity_vec: Vector2 = Vector2(-DEFAULT_SPEED, 0.0)
var damage: float = 16.0
var element: StringName = &"arcane"
var lifetime_sec: float = DEFAULT_LIFETIME_SEC
var _elapsed_sec: float = 0.0
var _expired: bool = false

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	_update_visuals()


func _physics_process(delta: float) -> void:
	step_projectile(delta)


func configure(
	direction_vec: Vector2,
	speed: float,
	p_damage: float,
	p_element: StringName = &"arcane",
) -> void:
	var dir: Vector2 = (
		direction_vec.normalized() if direction_vec.length() > 0.001 else Vector2.LEFT
	)
	var safe_speed: float = maxf(speed, 10.0) if is_finite(speed) else DEFAULT_SPEED
	velocity_vec = dir * safe_speed
	damage = maxf(p_damage, 1.0) if is_finite(p_damage) else 10.0
	element = p_element
	_update_visuals()


func step_projectile(delta: float) -> void:
	if _expired or not is_finite(delta) or delta <= 0.0:
		return
	position += velocity_vec * delta
	_scan_overlaps()
	_elapsed_sec += delta
	if _elapsed_sec >= lifetime_sec:
		_expire()


func _scan_overlaps() -> void:
	if _expired or not is_inside_tree():
		return
	for body: Node2D in get_overlapping_bodies():
		if _expired:
			return
		_try_hit_body(body)


func _try_hit_body(body: Node2D) -> void:
	if _expired or not is_instance_valid(body):
		return
	if not (body is PlayerMage):
		return
	var player := body as PlayerMage
	var dealt: int = player.apply_damage(damage, element, global_position)
	if dealt > 0:
		_expire()


func _on_body_entered(body: Node2D) -> void:
	_try_hit_body(body)


func _expire() -> void:
	if _expired:
		return
	_expired = true
	set_deferred(&"monitoring", false)
	queue_free()


func _update_visuals() -> void:
	if is_instance_valid(sprite):
		var frame_idx: int = SpellBook.get_vfx_frame(element)
		sprite.frame = clampi(frame_idx, 0, 3) if frame_idx >= 0 else 2
		sprite.flip_h = velocity_vec.x < 0.0
