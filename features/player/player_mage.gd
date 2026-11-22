class_name PlayerMage
extends CharacterBody2D

## Sidescrolling CharacterBody2D mage controller with grounded jump, dodge dash, and game feel.

signal health_changed(current_hp: int, max_hp: int)
signal defeated

enum State {
	IDLE,
	RUN,
	JUMP,
	FALL,
	DODGE,
}

const INPUT_ACTIONS: Array[StringName] = [
	&"move_left",
	&"move_right",
	&"jump",
	&"dodge",
]

@export_range(0.0, 2000.0, 5.0, "or_greater") var move_speed: float = 280.0
@export_range(0.0, 10000.0, 50.0, "or_greater") var acceleration: float = 2200.0
@export_range(0.0, 10000.0, 50.0, "or_greater") var friction: float = 2600.0
@export_range(-2000.0, 0.0, 10.0, "or_less") var jump_velocity: float = -480.0
@export_range(0.0, 5.0, 0.05, "or_greater") var gravity_scale: float = 1.0
@export_range(0.0, 3000.0, 10.0, "or_greater") var dodge_speed: float = 560.0
@export_range(0.01, 2.0, 0.01) var dodge_duration_sec: float = 0.22
@export_range(0.0, 10.0, 0.05, "or_greater") var dodge_cooldown_sec: float = 0.65
@export_range(0.0, 5.0, 0.05, "or_greater") var hurt_invuln_sec: float = 0.45

var current_state: State = State.IDLE
var facing_direction: int = 1
var current_stats: MageStats = MageStats.new()
var current_health: int = MageStats.BASE_MAX_HEALTH

var _virtual_axis: float = 0.0
var _dodge_timer_sec: float = 0.0
var _dodge_cooldown_timer_sec: float = 0.0
var _invuln_timer_sec: float = 0.0
var _was_on_floor: bool = false
var _squash_tween: Tween = null

@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite2D
@onready var shake_camera: ShakeCamera2D = $ShakeCamera2D


static func ensure_input_actions() -> void:
	for action: StringName in INPUT_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)


static func _safe_non_neg(value: float, fallback: float) -> float:
	return maxf(value, 0.0) if is_finite(value) else fallback


func _enter_tree() -> void:
	_connect_events()


func _exit_tree() -> void:
	_disconnect_events()
	_virtual_axis = 0.0
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = null
	var pivot: Node2D = _get_visual_pivot()
	if pivot != null:
		pivot.scale = Vector2.ONE


func _ready() -> void:
	ensure_input_actions()
	_was_on_floor = is_on_floor()
	_update_visuals()


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed(&"jump"):
		request_jump()
	if Input.is_action_just_pressed(&"dodge"):
		request_dodge()
	step_movement(delta)


func set_virtual_axis(axis: float) -> void:
	if not is_finite(axis):
		return
	_virtual_axis = clampf(axis, -1.0, 1.0)


func request_jump() -> bool:
	if current_state == State.DODGE or current_state == State.JUMP or not is_on_floor():
		return false
	velocity.y = minf(jump_velocity, 0.0) if is_finite(jump_velocity) else -480.0
	current_state = State.JUMP
	_trigger_squash(Vector2(0.78, 1.28), 0.16)
	_update_visuals()
	return true


func request_dodge() -> bool:
	if current_state == State.DODGE or _dodge_cooldown_timer_sec > 0.0:
		return false
	var axis: float = _read_move_axis()
	if not is_zero_approx(axis):
		facing_direction = 1 if axis > 0.0 else -1
	current_state = State.DODGE
	_dodge_timer_sec = (
		clampf(dodge_duration_sec, 0.01, 5.0) if is_finite(dodge_duration_sec) else 0.22
	)
	_dodge_cooldown_timer_sec = _safe_non_neg(dodge_cooldown_sec, 0.65)
	velocity.x = float(facing_direction) * _safe_non_neg(dodge_speed, 560.0)
	velocity.y = 0.0
	_trigger_squash(Vector2(1.32, 0.72), 0.14)
	_update_visuals()
	return true


func is_invulnerable() -> bool:
	return current_state == State.DODGE or _invuln_timer_sec > 0.0


func reset_for_stage(spawn_pos: Vector2 = Vector2.ZERO) -> void:
	position = spawn_pos
	velocity = Vector2.ZERO
	facing_direction = 1
	_virtual_axis = 0.0
	current_state = State.IDLE
	_dodge_timer_sec = 0.0
	_dodge_cooldown_timer_sec = 0.0
	_invuln_timer_sec = 0.0
	_was_on_floor = false
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_tween = null
	var pivot: Node2D = _get_visual_pivot()
	if pivot != null:
		pivot.scale = Vector2.ONE
	var max_hp: int = (
		maxi(current_stats.max_health, 1) if current_stats != null else MageStats.BASE_MAX_HEALTH
	)
	current_health = max_hp
	health_changed.emit(current_health, max_hp)
	_update_visuals()


func apply_damage(
	amount: float,
	_element: StringName = &"physical",
	source_pos: Vector2 = Vector2.ZERO,
) -> int:
	if current_health <= 0 or not is_finite(amount) or amount <= 0.0 or is_invulnerable():
		return 0
	var defence: float = (
		maxf(current_stats.defence, 0.0)
		if current_stats != null and is_finite(current_stats.defence)
		else 0.0
	)
	var mitigated: int = maxi(int(round(amount - defence)), 1)
	var actual_damage: int = mini(mitigated, current_health)
	current_health -= actual_damage
	_invuln_timer_sec = _safe_non_neg(hurt_invuln_sec, 0.45)
	apply_knockback(source_pos, 220.0, -140.0)
	var max_hp: int = (
		maxi(current_stats.max_health, 1) if current_stats != null else MageStats.BASE_MAX_HEALTH
	)
	health_changed.emit(current_health, max_hp)
	if current_health <= 0:
		defeated.emit()
	return actual_damage


func apply_knockback(source_pos: Vector2, force: float, upward_lift: float = -120.0) -> void:
	if not is_finite(force) or force <= 0.0:
		return
	if current_state == State.DODGE:
		_dodge_timer_sec = 0.0
		current_state = State.IDLE if is_on_floor() else State.FALL
	velocity = JuiceHelpers.compute_knockback_velocity(
		source_pos, global_position, force, upward_lift
	)
	_trigger_squash(Vector2(0.82, 1.2), 0.14)
	_update_visuals()


func step_movement(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not is_finite(velocity.x) or not is_finite(velocity.y):
		velocity = Vector2.ZERO

	_dodge_cooldown_timer_sec = maxf(_dodge_cooldown_timer_sec - delta, 0.0)
	_invuln_timer_sec = maxf(_invuln_timer_sec - delta, 0.0)
	var move_axis: float = _read_move_axis()

	if current_state == State.DODGE:
		_dodge_timer_sec -= delta
		if _dodge_timer_sec <= 0.0:
			_dodge_timer_sec = 0.0
			current_state = State.IDLE
		else:
			velocity.x = float(facing_direction) * _safe_non_neg(dodge_speed, 560.0)
			velocity.y = 0.0

	if current_state != State.DODGE:
		if not is_on_floor():
			velocity += get_gravity() * _safe_non_neg(gravity_scale, 1.0) * delta
		if not is_zero_approx(move_axis):
			facing_direction = 1 if move_axis > 0.0 else -1
			var safe_speed: float = _safe_non_neg(move_speed, 280.0)
			var safe_accel: float = _safe_non_neg(acceleration, 2200.0)
			velocity.x = move_toward(velocity.x, move_axis * safe_speed, safe_accel * delta)
		else:
			var safe_friction: float = _safe_non_neg(friction, 2600.0)
			velocity.x = move_toward(velocity.x, 0.0, safe_friction * delta)

	move_and_slide()

	var grounded_now: bool = is_on_floor()
	var landed_now: bool = grounded_now and not _was_on_floor
	_was_on_floor = grounded_now
	if landed_now:
		_trigger_squash(Vector2(1.28, 0.72), 0.16)

	if current_state != State.DODGE:
		if not grounded_now:
			current_state = State.JUMP if velocity.y < 0.0 else State.FALL
		elif absf(velocity.x) > 5.0 or not is_zero_approx(move_axis):
			current_state = State.RUN
		else:
			current_state = State.IDLE

	_update_visuals()


func _read_move_axis() -> float:
	var input_axis: float = 0.0
	if InputMap.has_action(&"move_left") and InputMap.has_action(&"move_right"):
		input_axis = Input.get_axis(&"move_left", &"move_right")
	return clampf(_virtual_axis + input_axis, -1.0, 1.0)


func _trigger_squash(stretch_scale: Vector2, duration_sec: float) -> void:
	var pivot: Node2D = _get_visual_pivot()
	if pivot == null or not pivot.is_inside_tree():
		return
	_squash_tween = JuiceHelpers.apply_squash_pop(pivot, stretch_scale, duration_sec, _squash_tween)


func _update_visuals() -> void:
	var spr: Sprite2D = _get_sprite()
	if spr == null:
		return
	spr.flip_h = facing_direction < 0
	match current_state:
		State.RUN:
			spr.frame = 1
		State.JUMP, State.FALL:
			spr.frame = 2
		State.DODGE:
			spr.frame = 3
		_:
			spr.frame = 0


func _get_visual_pivot() -> Node2D:
	if is_instance_valid(visual_pivot):
		return visual_pivot
	return get_node_or_null("VisualPivot") as Node2D


func _get_sprite() -> Sprite2D:
	if is_instance_valid(sprite):
		return sprite
	return get_node_or_null("VisualPivot/Sprite2D") as Sprite2D


func _get_event_bus() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameEvents")


func _connect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null or not bus.has_signal(&"stats_recalculated"):
		return
	var sig := Signal(bus, &"stats_recalculated")
	if not sig.is_connected(_on_stats_recalculated):
		sig.connect(_on_stats_recalculated)


func _disconnect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null or not bus.has_signal(&"stats_recalculated"):
		return
	var sig := Signal(bus, &"stats_recalculated")
	if sig.is_connected(_on_stats_recalculated):
		sig.disconnect(_on_stats_recalculated)


func _on_stats_recalculated(stats: MageStats) -> void:
	if stats == null:
		return
	var cloned: MageStats = stats.clone_deep()
	if cloned == null:
		return
	cloned.max_health = maxi(cloned.max_health, 1)
	cloned.spell_power = maxf(cloned.spell_power, 0.0) if is_finite(cloned.spell_power) else 0.0
	cloned.defence = maxf(cloned.defence, 0.0) if is_finite(cloned.defence) else 0.0
	var raw_speed: float = (
		cloned.cast_speed_multiplier
		if is_finite(cloned.cast_speed_multiplier)
		else MageStats.BASE_CAST_SPEED_MULTIPLIER
	)
	cloned.cast_speed_multiplier = clampf(
		raw_speed,
		MageStats.MIN_CAST_SPEED_MULTIPLIER,
		MageStats.MAX_CAST_SPEED_MULTIPLIER,
	)
	current_stats = cloned
	current_health = clampi(current_health, 0, current_stats.max_health)
