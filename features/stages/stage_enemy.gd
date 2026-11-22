class_name StageEnemy
extends CharacterBody2D

## Sidescrolling stage enemy with chase AI, contact damage, knockback, and currency drop.

signal defeated(enemy: StageEnemy, currency_reward: int)

@export_range(1, 9999, 1, "or_greater") var max_health: int = 40
@export_range(0.0, 600.0, 5.0, "or_greater") var move_speed: float = 95.0
@export_range(1.0, 500.0, 1.0, "or_greater") var contact_damage: float = 10.0
@export_range(0, 9999, 1, "or_greater") var currency_reward: int = 10
@export_range(0, 3, 1) var sprite_frame: int = 0
@export_range(10.0, 200.0, 2.0) var contact_range: float = 42.0
@export_range(0.1, 5.0, 0.05) var contact_cooldown_sec: float = 0.75

var current_health: int = 40
var facing_direction: int = -1
var target_node: Node2D = null

var _contact_timer_sec: float = 0.0
var _is_defeated: bool = false
var _squash_tween: Tween = null

@onready var sprite: Sprite2D = get_node_or_null("VisualPivot/Sprite2D") as Sprite2D


func _ready() -> void:
	current_health = maxi(max_health, 1)
	_apply_sprite_frame()


func _exit_tree() -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = null


func _physics_process(delta: float) -> void:
	if not _is_defeated:
		step_enemy(delta, target_node)


func configure(
	p_health: int,
	p_speed: float,
	p_damage: float,
	p_currency: int,
	p_frame: int,
) -> void:
	max_health = maxi(p_health, 1)
	current_health = max_health
	move_speed = maxf(p_speed, 0.0)
	contact_damage = maxf(p_damage, 1.0)
	currency_reward = maxi(p_currency, 0)
	sprite_frame = clampi(p_frame, 0, 3)
	_apply_sprite_frame()


func set_target(target: Node2D) -> void:
	target_node = target


func apply_damage(
	amount: float,
	_element: StringName = &"arcane",
	_source_pos: Vector2 = Vector2.ZERO,
) -> int:
	if _is_defeated or current_health <= 0:
		return 0
	if not is_finite(amount) or amount <= 0.0:
		return 0
	var dmg: int = maxi(int(round(amount)), 1)
	var actual: int = mini(dmg, current_health)
	current_health -= actual
	var pivot: Node2D = get_node_or_null("VisualPivot") as Node2D
	if pivot != null and pivot.is_inside_tree():
		_squash_tween = JuiceHelpers.apply_squash_pop(pivot, Vector2(0.8, 1.2), 0.12, _squash_tween)
	if current_health <= 0:
		_handle_defeat()
	return actual


func apply_knockback(source_pos: Vector2, force: float, upward_lift: float = -100.0) -> void:
	if _is_defeated or not is_finite(force) or force <= 0.0:
		return
	velocity = JuiceHelpers.compute_knockback_velocity(
		source_pos, global_position, force, upward_lift
	)


func step_enemy(delta: float, target: Node2D) -> void:
	if _is_defeated or not is_finite(delta) or delta <= 0.0:
		return
	if not is_on_floor():
		velocity += get_gravity() * delta
	_contact_timer_sec = maxf(_contact_timer_sec - delta, 0.0)

	if is_instance_valid(target):
		var dx: float = target.global_position.x - global_position.x
		if absf(dx) > 12.0:
			facing_direction = 1 if dx > 0.0 else -1
			velocity.x = float(facing_direction) * move_speed
		else:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		if (
			target is PlayerMage
			and _contact_timer_sec <= 0.0
			and global_position.distance_to(target.global_position) <= contact_range
		):
			_contact_timer_sec = maxf(contact_cooldown_sec, 0.1)
			(target as PlayerMage).apply_damage(contact_damage, &"physical", global_position)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)

	move_and_slide()
	if is_instance_valid(sprite):
		sprite.flip_h = facing_direction > 0


func _handle_defeat() -> void:
	if _is_defeated:
		return
	_is_defeated = true
	defeated.emit(self, maxi(currency_reward, 0))
	queue_free()


func _apply_sprite_frame() -> void:
	if is_instance_valid(sprite):
		sprite.frame = clampi(sprite_frame, 0, 3)
