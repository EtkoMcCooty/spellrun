class_name Stage1Boss
extends BossBase

## Stage 1 Boss (Stone Warden) with telegraphed ground lunge and boulder shockwave.

const BOSS_ID: StringName = &"stone_warden"

var _attack_index: int = 0


func _ready() -> void:
	max_health = 180
	move_speed = 115.0
	attack_cooldown_sec = 1.4
	telegraph_duration_sec = 0.45
	recover_duration_sec = 0.55
	super._ready()


func get_boss_id() -> StringName:
	return BOSS_ID


func get_reward_bundle() -> Dictionary:
	return {
		"currency": 60,
		"gear_ids": ["wand_storm"],
		"spell_ids": ["arcane_nova"],
	}


func _select_attack_name() -> StringName:
	_attack_index += 1
	return &"stone_lunge" if _attack_index % 2 == 1 else &"ember_shockwave"


func _on_phase_changed(new_phase: int) -> void:
	if new_phase >= 2:
		move_speed = 140.0
		attack_cooldown_sec = 1.1


func _perform_telegraphed_attack(target: Node2D) -> void:
	if _pending_attack_name == &"stone_lunge":
		velocity.x = float(facing_direction) * 420.0
		if is_instance_valid(target) and target is PlayerMage:
			var dist: float = global_position.distance_to(target.global_position)
			if dist <= 170.0:
				(target as PlayerMage).apply_damage(18.0, &"physical", global_position)
		_emit_feedback(JuiceHelpers.TIER_MEDIUM)
		return

	_spawn_boss_projectile(Vector2(float(facing_direction), 0.0), 320.0, 16.0, &"fire")
	_emit_feedback(JuiceHelpers.TIER_MEDIUM)
