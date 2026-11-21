class_name PlayerMage
extends CharacterBody2D

## Sidescrolling CharacterBody2D mage controller with grounded jump, dodge dash, and game feel.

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
	&"cast_spell_1",
	&"cast_spell_2",
]

@export var move_speed: float = 280.0
@export var acceleration: float = 2200.0
@export var friction: float = 2600.0
@export var jump_velocity: float = -480.0
@export var gravity_scale: float = 1.0
@export var dodge_speed: float = 560.0
@export var dodge_duration_sec: float = 0.22
@export var dodge_cooldown_sec: float = 0.65

var current_state: State = State.IDLE
var facing_direction: int = 1
var current_stats: MageStats = MageStats.new()
var current_health: int = MageStats.BASE_MAX_HEALTH

var _virtual_axis: float = 0.0
var _dodge_timer_sec: float = 0.0
var _dodge_cooldown_timer_sec: float = 0.0
var _was_on_floor: bool = false
var _squash_tween: Tween = null

@onready var visual_pivot: Node2D = $VisualPivot
@onready var sprite: Sprite2D = $VisualPivot/Sprite2D
@onready var shake_camera: ShakeCamera2D = $ShakeCamera2D


static func ensure_input_actions() -> void:
	for action: StringName in INPUT_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)


func _enter_tree() -> void:
	_connect_events()


func _exit_tree() -> void:
	_disconnect_events()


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
	if current_state == State.DODGE or not is_on_floor():
		return false
	velocity.y = jump_velocity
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
	_dodge_timer_sec = maxf(dodge_duration_sec, 0.01)
	_dodge_cooldown_timer_sec = maxf(dodge_cooldown_sec, 0.0)
	velocity.x = float(facing_direction) * dodge_speed
	velocity.y = minf(velocity.y, 0.0)
	_trigger_squash(Vector2(1.32, 0.72), 0.14)
	_update_visuals()
	return true


func apply_knockback(source_pos: Vector2, force: float, upward_lift: float = -120.0) -> void:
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

	_dodge_cooldown_timer_sec = maxf(_dodge_cooldown_timer_sec - delta, 0.0)

	if current_state == State.DODGE:
		_dodge_timer_sec -= delta
		if _dodge_timer_sec <= 0.0:
			_dodge_timer_sec = 0.0
			current_state = State.IDLE
		else:
			velocity.x = float(facing_direction) * dodge_speed
			velocity.y = 0.0

	if current_state != State.DODGE:
		if not is_on_floor():
			velocity += get_gravity() * gravity_scale * delta
		var axis: float = _read_move_axis()
		if not is_zero_approx(axis):
			facing_direction = 1 if axis > 0.0 else -1
			velocity.x = move_toward(velocity.x, axis * move_speed, acceleration * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta)

	move_and_slide()

	var grounded_now: bool = is_on_floor()
	var landed_now: bool = grounded_now and not _was_on_floor
	_was_on_floor = grounded_now
	if landed_now:
		_trigger_squash(Vector2(1.28, 0.72), 0.16)

	if current_state != State.DODGE:
		if not grounded_now:
			current_state = State.JUMP if velocity.y < 0.0 else State.FALL
		elif absf(velocity.x) > 5.0 or not is_zero_approx(_read_move_axis()):
			current_state = State.RUN
		else:
			current_state = State.IDLE

	_update_visuals()


func _read_move_axis() -> float:
	if not is_zero_approx(_virtual_axis):
		return _virtual_axis
	if InputMap.has_action(&"move_left") and InputMap.has_action(&"move_right"):
		return clampf(Input.get_axis(&"move_left", &"move_right"), -1.0, 1.0)
	return 0.0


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
	current_stats = stats.clone_deep()
	current_health = clampi(current_health, 0, maxi(current_stats.max_health, 1))
