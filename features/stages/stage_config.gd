class_name StageConfig
extends Resource

## Data-driven configuration for a sidescrolling stage, enemy waves, boss, and rewards.

@export_range(1, 99, 1, "or_greater") var stage_id: int = 1
@export var title: String = "Stage 1"
@export var wave_enemy_counts: Array[int] = [2, 3]
@export_range(1, 9999, 1, "or_greater") var enemy_max_health: int = 40
@export_range(0.0, 500.0, 5.0, "or_greater") var enemy_move_speed: float = 95.0
@export_range(1.0, 500.0, 1.0, "or_greater") var enemy_contact_damage: float = 10.0
@export_range(0, 9999, 1, "or_greater") var enemy_currency_reward: int = 10
@export_range(0, 3, 1) var enemy_sprite_frame: int = 0
@export var boss_scene_path: String = "res://features/bosses/stage_1_boss.tscn"
@export_range(0, 9999, 1, "or_greater") var completion_currency: int = 25
@export var completion_gear_ids: Array[String] = []
@export var completion_spell_ids: Array[String] = []
