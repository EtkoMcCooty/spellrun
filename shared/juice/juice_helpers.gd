class_name JuiceHelpers
extends RefCounted

## Shared game-feel helpers for tiered impact feedback, overlapping-safe hit-stop, and squash pops.

const TIER_SMALL: StringName = &"small"
const TIER_MEDIUM: StringName = &"medium"
const TIER_LARGE: StringName = &"large"

var _hit_stop_id: int = 0


static func get_tier_profile(tier: StringName) -> Dictionary:
	match tier:
		TIER_LARGE:
			return {
				"trauma": 0.85,
				"hit_stop_sec": 0.12,
				"particles": 28,
			}
		TIER_MEDIUM:
			return {
				"trauma": 0.40,
				"hit_stop_sec": 0.05,
				"particles": 9,
			}
		_:
			return {
				"trauma": 0.15,
				"hit_stop_sec": 0.0,
				"particles": 2,
			}


static func apply_squash_pop(
	node: Node2D,
	stretch_scale: Vector2 = Vector2(1.3, 0.7),
	duration_sec: float = 0.18,
	existing_tween: Tween = null,
) -> Tween:
	if node == null or not is_instance_valid(node):
		return null
	if existing_tween != null and existing_tween.is_valid():
		existing_tween.kill()
	node.scale = stretch_scale
	var tween: Tween = node.create_tween()
	(
		tween
		. tween_property(node, "scale", Vector2.ONE, maxf(duration_sec, 0.01))
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	return tween


static func compute_knockback_velocity(
	source_pos: Vector2,
	target_pos: Vector2,
	force: float,
	upward_lift: float = -120.0,
) -> Vector2:
	var dx: float = target_pos.x - source_pos.x
	var dir_x: float = 1.0 if is_zero_approx(dx) else signf(dx)
	return Vector2(dir_x * maxf(force, 0.0), upward_lift)


func trigger_hit_stop(
	tree: SceneTree, duration_sec: float = 0.06, time_scale: float = 0.05
) -> void:
	if tree == null or duration_sec <= 0.0:
		return
	_hit_stop_id += 1
	var my_id: int = _hit_stop_id
	Engine.time_scale = clampf(time_scale, 0.001, 1.0)
	await tree.create_timer(duration_sec, true, false, true).timeout
	if my_id == _hit_stop_id:
		Engine.time_scale = 1.0


func reset_time_scale() -> void:
	_hit_stop_id += 1
	Engine.time_scale = 1.0
