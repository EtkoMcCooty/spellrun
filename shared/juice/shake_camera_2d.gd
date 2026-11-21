class_name ShakeCamera2D
extends Camera2D

## Trauma-based Camera2D shake using real-time decay so hit-stop never freezes shake off-centre.

@export var decay: float = 1.2
@export var max_offset: Vector2 = Vector2(12.0, 8.0)
@export var max_roll: float = 0.1
@export_range(0.0, 1.0, 0.05) var strength: float = 1.0

var trauma: float = 0.0
var _time: float = 0.0
var _is_shaking: bool = false


func _ready() -> void:
	ignore_rotation = false


func _process(delta: float) -> void:
	step_shake(delta)


func add_trauma(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	trauma = clampf(trauma + amount, 0.0, 1.0)


func step_shake(dt: float) -> void:
	if not is_finite(trauma) or trauma <= 0.0:
		trauma = 0.0
		if _is_shaking:
			offset = Vector2.ZERO
			rotation = 0.0
			_is_shaking = false
		return
	var safe_dt: float = maxf(dt, 0.0) if is_finite(dt) else 0.0
	var real_dt: float = safe_dt / maxf(Engine.time_scale, 0.0001)
	var safe_decay: float = maxf(decay, 0.001) if is_finite(decay) else 1.2
	trauma = maxf(trauma - safe_decay * real_dt, 0.0)
	if trauma == 0.0:
		offset = Vector2.ZERO
		rotation = 0.0
		_is_shaking = false
		return
	_is_shaking = true
	var safe_strength: float = clampf(strength, 0.0, 1.0) if is_finite(strength) else 1.0
	var shake: float = trauma * trauma * safe_strength
	_time += real_dt * 30.0
	offset = Vector2(
		max_offset.x * shake * sin(_time * 1.7),
		max_offset.y * shake * sin(_time * 2.3),
	)
	rotation = max_roll * shake * sin(_time * 1.1)
