class_name Stage2Boss
extends BossBase

## Stage 2 Boss (Archon Sovereign) with escalated multi-phase storm/arcane barrage.

const BOSS_ID: StringName = &"archon_sovereign"
const PROJECTILE_SCENE_PATH: String = "res://features/bosses/boss_attack_projectile.tscn"

var _attack_index: int = 0
var _projectile_scene: PackedScene = null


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
				if global_position.distance_to(target.global_position) <= 150.0:
					(target as PlayerMage).apply_damage(24.0, &"arcane", global_position)
		_spawn_boss_projectile(base_dir.rotated(-0.18), 410.0, 20.0, &"storm")
		_spawn_boss_projectile(base_dir, 430.0, 22.0, &"arcane")
		_spawn_boss_projectile(base_dir.rotated(0.18), 410.0, 20.0, &"storm")
		_emit_feedback(JuiceHelpers.TIER_LARGE)
		return

	_spawn_boss_projectile(base_dir, 370.0, 18.0, &"arcane")
	_emit_feedback(JuiceHelpers.TIER_MEDIUM)


func _spawn_boss_projectile(
	direction_vec: Vector2,
	speed: float,
	dmg: float,
	element: StringName,
) -> void:
	if _projectile_scene == null and ResourceLoader.exists(PROJECTILE_SCENE_PATH):
		_projectile_scene = load(PROJECTILE_SCENE_PATH) as PackedScene
	if _projectile_scene == null:
		return
	var host: Node = projectile_parent if is_instance_valid(projectile_parent) else get_parent()
	if host == null or not is_inside_tree():
		return
	var proj: BossAttackProjectile = _projectile_scene.instantiate() as BossAttackProjectile
	if proj == null:
		return
	proj.global_position = global_position + Vector2(float(facing_direction) * 32.0, -14.0)
	host.add_child(proj)
	proj.configure(direction_vec, speed, dmg, element)
