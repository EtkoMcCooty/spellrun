class_name Stage2Boss
extends BossBase

## Stage 2 Boss (Archon Sovereign) with escalated multi-phase storm/arcane barrage.

const BOSS_ID: StringName = &"archon_sovereign"

var _attack_index: int = 0


func _ready() -> void:
	max_health = 320
	move_speed = 135.0
	attack_cooldown_sec = 1.25
	telegraph_duration_sec = 0.4
	recover_duration_sec = 0.5
	super._ready()


func get_boss_id() -> StringName:
	return BOSS_ID


func get_reward_bundle() -> Dictionary:
	return {
		"currency": 100,
		"gear_ids": ["robe_astral", "hat_archmage"],
		"spell_ids": ["storm_lance"],
	}


func _select_attack_name() -> StringName:
	_attack_index += 1
	if current_phase >= 2:
		return &"sovereign_tempest_barrage" if _attack_index % 2 == 0 else &"void_surge"
	return &"arcane_bolt"


func _on_phase_changed(new_phase: int) -> void:
	if new_phase >= 2:
		move_speed = 180.0
		attack_cooldown_sec = 0.8
		telegraph_duration_sec = 0.3
		recover_duration_sec = 0.35
		_emit_feedback(JuiceHelpers.TIER_LARGE)


func _perform_telegraphed_attack(target: Node2D) -> void:
	var base_dir := Vector2(float(facing_direction), 0.0)
	if is_instance_valid(target):
		var delta_vec: Vector2 = target.global_position - global_position
		if delta_vec.length() > 1.0:
			base_dir = delta_vec.normalized()

	if current_phase >= 2:
		if _pending_attack_name == &"void_surge":
			velocity.x = float(facing_direction) * 480.0
			if is_instance_valid(target) and target is PlayerMage:
				if global_position.distance_to(target.global_position) <= 175.0:
					(target as PlayerMage).apply_damage(24.0, &"arcane", global_position)
		var muzzle := Vector2(32.0, -14.0)
		_spawn_boss_projectile(base_dir.rotated(-0.18), 410.0, 20.0, &"storm", muzzle)
		_spawn_boss_projectile(base_dir, 430.0, 22.0, &"arcane", muzzle)
		_spawn_boss_projectile(base_dir.rotated(0.18), 410.0, 20.0, &"storm", muzzle)
		_emit_feedback(JuiceHelpers.TIER_LARGE)
		return

	_spawn_boss_projectile(base_dir, 370.0, 18.0, &"arcane", Vector2(32.0, -14.0))
	_emit_feedback(JuiceHelpers.TIER_MEDIUM)
