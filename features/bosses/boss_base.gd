@abstract class_name BossBase
extends CharacterBody2D

## Abstract base contract for sidescrolling stage bosses with telegraphed attacks and phases.

signal health_changed(current_hp: int, max_hp: int)
signal phase_changed(new_phase: int)
signal telegraph_started(attack_name: StringName, duration_sec: float)
signal boss_defeated(boss_id: StringName, rewards: Dictionary)

enum BossState {
	IDLE,
	TELEGRAPH,
	ATTACK,
	RECOVER,
	DEFEATED,
}

const BOSS_PROJECTILE_SCENE_PATH: String = "res://features/bosses/boss_attack_projectile.tscn"

@export_range(1, 99999, 1, "or_greater") var max_health: int = 180
@export_range(0.0, 1000.0, 5.0, "or_greater") var move_speed: float = 110.0
@export_range(0.1, 10.0, 0.05, "or_greater") var attack_cooldown_sec: float = 1.6
@export_range(0.1, 5.0, 0.05, "or_greater") var telegraph_duration_sec: float = 0.55
@export_range(0.1, 5.0, 0.05, "or_greater") var recover_duration_sec: float = 0.65
@export_range(0.0, 1.0, 0.05) var phase_two_threshold: float = 0.5

var current_health: int = 180
var current_phase: int = 1
var current_state: BossState = BossState.IDLE
var facing_direction: int = -1
var target_node: Node2D = null
var projectile_parent: Node = null

var _state_timer_sec: float = 0.0
var _cooldown_timer_sec: float = 0.4
var _pending_attack_name: StringName = &"strike"
var _squash_tween: Tween = null
var _projectile_scene: PackedScene = null

@abstract func get_boss_id() -> StringName
@abstract func get_reward_bundle() -> Dictionary
@abstract func _select_attack_name() -> StringName
@abstract func _perform_telegraphed_attack(target: Node2D) -> void
@abstract func _on_phase_changed(new_phase: int) -> void


func _ready() -> void:
	current_health = maxi(max_health, 1)
	current_phase = 1
	current_state = BossState.IDLE


func _exit_tree() -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = null


func _physics_process(delta: float) -> void:
	if current_state != BossState.DEFEATED:
		step_boss(delta, target_node)


func set_target(target: Node2D) -> void:
	target_node = target


func apply_damage(
	amount: float,
	_element: StringName = &"arcane",
	_source_pos: Vector2 = Vector2.ZERO,
) -> int:
	if current_state == BossState.DEFEATED or current_health <= 0:
		return 0
	if not is_finite(amount) or amount <= 0.0:
		return 0
	var dmg: int = maxi(int(round(amount)), 1)
	var actual: int = mini(dmg, current_health)
	current_health -= actual
	health_changed.emit(current_health, maxi(max_health, 1))
	_play_squash_feedback(Vector2(0.86, 1.14), 0.12)

	if current_health > 0 and current_phase < 2:
		var ratio: float = float(current_health) / float(maxi(max_health, 1))
		if ratio <= phase_two_threshold:
			current_phase = 2
			_on_phase_changed(2)
			phase_changed.emit(2)

	if current_health <= 0:
		_handle_defeat()
	return actual


func apply_knockback(source_pos: Vector2, force: float, upward_lift: float = -60.0) -> void:
	if current_state == BossState.DEFEATED:
		return
	if not is_finite(force) or force <= 0.0:
		return
	velocity = JuiceHelpers.compute_knockback_velocity(
		source_pos, global_position, force * 0.35, upward_lift * 0.4
	)


func step_boss(delta: float, target: Node2D) -> void:
	if current_state == BossState.DEFEATED or not is_finite(delta) or delta <= 0.0:
		return
	if not is_on_floor():
		velocity += get_gravity() * delta

	if is_instance_valid(target):
		var dx: float = target.global_position.x - global_position.x
		if not is_zero_approx(dx):
			facing_direction = 1 if dx > 0.0 else -1

	match current_state:
		BossState.IDLE:
			_cooldown_timer_sec = maxf(_cooldown_timer_sec - delta, 0.0)
			if is_instance_valid(target):
				var dist_x: float = absf(target.global_position.x - global_position.x)
				if dist_x > 160.0:
					velocity.x = float(facing_direction) * move_speed
				else:
					velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
				if _cooldown_timer_sec <= 0.0:
					_begin_telegraph()
			else:
				velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		BossState.TELEGRAPH:
			velocity.x = move_toward(velocity.x, 0.0, 1400.0 * delta)
			_state_timer_sec -= delta
			if _state_timer_sec <= 0.0:
				current_state = BossState.ATTACK
				_perform_telegraphed_attack(target)
				if current_state != BossState.DEFEATED:
					current_state = BossState.RECOVER
					_state_timer_sec = maxf(recover_duration_sec, 0.1)
		BossState.RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_state_timer_sec -= delta
			if _state_timer_sec <= 0.0:
				current_state = BossState.IDLE
				_cooldown_timer_sec = maxf(attack_cooldown_sec, 0.2)

	move_and_slide()
	_update_visual_facing()


func _begin_telegraph() -> void:
	current_state = BossState.TELEGRAPH
	_state_timer_sec = maxf(telegraph_duration_sec, 0.15)
	_pending_attack_name = _select_attack_name()
	_play_squash_feedback(Vector2(1.22, 0.8), 0.18)
	telegraph_started.emit(_pending_attack_name, _state_timer_sec)


func _handle_defeat() -> void:
	current_state = BossState.DEFEATED
	velocity = Vector2.ZERO
	_emit_feedback(JuiceHelpers.TIER_LARGE)
	var rewards: Dictionary = get_reward_bundle()
	boss_defeated.emit(get_boss_id(), rewards)
	queue_free()


func _emit_feedback(tier: StringName) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus != null and bus.has_signal(&"feedback_requested"):
		Signal(bus, &"feedback_requested").emit(tier, global_position)


func _play_squash_feedback(stretch: Vector2, duration_sec: float) -> void:
	var pivot: Node2D = get_node_or_null("VisualPivot") as Node2D
	if pivot != null and pivot.is_inside_tree():
		_squash_tween = JuiceHelpers.apply_squash_pop(pivot, stretch, duration_sec, _squash_tween)


func _update_visual_facing() -> void:
	var spr: Sprite2D = get_node_or_null("VisualPivot/Sprite2D") as Sprite2D
	if spr != null:
		spr.flip_h = facing_direction > 0


func _spawn_boss_projectile(
	direction_vec: Vector2,
	speed: float,
	dmg: float,
	element: StringName,
	muzzle_offset: Vector2 = Vector2(28.0, -10.0),
) -> void:
	if _projectile_scene == null and ResourceLoader.exists(BOSS_PROJECTILE_SCENE_PATH):
		_projectile_scene = load(BOSS_PROJECTILE_SCENE_PATH) as PackedScene
	if _projectile_scene == null:
		return
	var host: Node = projectile_parent if is_instance_valid(projectile_parent) else get_parent()
	if host == null or not is_inside_tree():
		return
	var proj: BossAttackProjectile = _projectile_scene.instantiate() as BossAttackProjectile
	if proj == null:
		return
	var spawn_pos: Vector2 = (
		global_position + Vector2(float(facing_direction) * muzzle_offset.x, muzzle_offset.y)
	)
	host.add_child(proj)
	proj.global_position = spawn_pos
	proj.configure(direction_vec, speed, dmg, element)
