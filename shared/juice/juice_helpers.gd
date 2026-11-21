class_name JuiceHelpers
extends RefCounted

## Shared game-feel helpers for tiered impact feedback, overlapping-safe hit-stop, and squash pops.

const TIER_SMALL: StringName = &"small"
const TIER_MEDIUM: StringName = &"medium"
const TIER_LARGE: StringName = &"large"

static var _hit_stop_id: int = 0
static var _hit_stop_until_usec: int = 0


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
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	if existing_tween != null and existing_tween.is_valid():
		existing_tween.kill()
	var safe_duration: float = maxf(duration_sec, 0.01) if is_finite(duration_sec) else 0.18
	var safe_scale: Vector2 = (
		stretch_scale
		if is_finite(stretch_scale.x) and is_finite(stretch_scale.y)
		else Vector2(1.3, 0.7)
	)
	node.scale = safe_scale
	var tween: Tween = node.create_tween()
	(
		tween
		. tween_property(node, "scale", Vector2.ONE, safe_duration)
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
	if not is_finite(force) or force <= 0.0:
		return Vector2.ZERO
	var safe_lift: float = upward_lift if is_finite(upward_lift) else 0.0
	var dx: float = target_pos.x - source_pos.x
	var dir_x: float = 1.0 if (not is_finite(dx) or is_zero_approx(dx)) else signf(dx)
	return Vector2(dir_x * force, safe_lift)


static func trigger_hit_stop(
	tree: SceneTree, duration_sec: float = 0.06, time_scale: float = 0.05
) -> void:
	if tree == null or not is_instance_valid(tree):
		return
	if not is_finite(duration_sec) or duration_sec <= 0.0:
		return
	var now_usec: int = Time.get_ticks_usec()
	var remaining_sec: float = maxf(float(_hit_stop_until_usec - now_usec) / 1_000_000.0, 0.0)
	var effective_duration: float = maxf(duration_sec, remaining_sec)
	var target_scale: float = clampf(time_scale, 0.001, 1.0) if is_finite(time_scale) else 0.05
	_hit_stop_id += 1
	var my_id: int = _hit_stop_id
	if remaining_sec > 0.0:
		Engine.time_scale = minf(maxf(Engine.time_scale, 0.001), target_scale)
	else:
		Engine.time_scale = target_scale
	_hit_stop_until_usec = now_usec + int(round(effective_duration * 1_000_000.0))
	await tree.create_timer(effective_duration, true, false, true).timeout
	if my_id == _hit_stop_id:
		_hit_stop_until_usec = 0
		Engine.time_scale = 1.0


static func reset_time_scale() -> void:
	_hit_stop_id += 1
	_hit_stop_until_usec = 0
	Engine.time_scale = 1.0
