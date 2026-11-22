class_name StageController
extends Node2D

## Coordinates sidescrolling waves, boss encounter, currency/gear rewards, and victory/retry UI.

const ENEMY_SCENE_PATH: String = "res://features/stages/stage_enemy.tscn"

@export var config: StageConfig = null
@export var player_spawn_pos: Vector2 = Vector2(180.0, 440.0)
@export var boss_spawn_pos: Vector2 = Vector2(960.0, 420.0)

var current_wave_index: int = 0
var earned_currency: int = 0
var stage_finished: bool = false

var _active_enemies: Array[StageEnemy] = []
var _active_boss: BossBase = null
var _enemy_scene: PackedScene = null
var _boss_scene: PackedScene = null

@onready var player: PlayerMage = get_node_or_null("PlayerMage") as PlayerMage
@onready var spell_caster: SpellCaster = get_node_or_null("PlayerMage/SpellCaster") as SpellCaster
@onready var touch_hud: TouchHUD = get_node_or_null("TouchHUD") as TouchHUD
@onready var actors_layer: Node2D = get_node_or_null("ActorsLayer") as Node2D
@onready var status_hud_label: Label = get_node_or_null("StageHUD/TopBar/StageStatusLabel") as Label
@onready var outcome_overlay: Control = get_node_or_null("StageHUD/OutcomeOverlay") as Control
@onready var outcome_title_label: Label = (
	get_node_or_null("StageHUD/OutcomeOverlay/CenterPanel/VBox/OutcomeTitleLabel") as Label
)
@onready var outcome_detail_label: Label = (
	get_node_or_null("StageHUD/OutcomeOverlay/CenterPanel/VBox/OutcomeDetailLabel") as Label
)
@onready var retry_button: Button = (
	get_node_or_null("StageHUD/OutcomeOverlay/CenterPanel/VBox/Buttons/RetryButton") as Button
)
@onready var hub_button: Button = (
	get_node_or_null("StageHUD/OutcomeOverlay/CenterPanel/VBox/Buttons/HubButton") as Button
)


func _ready() -> void:
	_connect_ui_buttons()
	_bind_player_and_hud()
	start_stage()


func _exit_tree() -> void:
	_disconnect_ui_buttons()
	if is_instance_valid(player) and player.defeated.is_connected(_on_player_defeated):
		player.defeated.disconnect(_on_player_defeated)
	if is_instance_valid(player) and player.health_changed.is_connected(_on_player_health_changed):
		player.health_changed.disconnect(_on_player_health_changed)


func get_stage_id() -> int:
	return config.stage_id if config != null else 1


func get_player() -> PlayerMage:
	return player


func get_active_enemies() -> Array[StageEnemy]:
	var alive: Array[StageEnemy] = []
	for enemy: StageEnemy in _active_enemies:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			alive.append(enemy)
	_active_enemies = alive
	return alive


func get_active_boss() -> BossBase:
	if is_instance_valid(_active_boss) and not _active_boss.is_queued_for_deletion():
		return _active_boss
	return null


func is_outcome_visible() -> bool:
	return is_instance_valid(outcome_overlay) and outcome_overlay.visible


func start_stage() -> void:
	_clear_encounters()
	current_wave_index = 0
	earned_currency = 0
	stage_finished = false
	if is_instance_valid(outcome_overlay):
		outcome_overlay.visible = false
	if is_instance_valid(player):
		player.reset_for_stage(player_spawn_pos)
	_spawn_wave(0)
	_update_hud_label()


func retry_stage() -> void:
	start_stage()


func _bind_player_and_hud() -> void:
	if is_instance_valid(player):
		if not player.defeated.is_connected(_on_player_defeated):
			player.defeated.connect(_on_player_defeated)
		if not player.health_changed.is_connected(_on_player_health_changed):
			player.health_changed.connect(_on_player_health_changed)
	if is_instance_valid(touch_hud) and is_instance_valid(player):
		touch_hud.bind_player(player)
	if is_instance_valid(spell_caster):
		var container: Node = actors_layer if is_instance_valid(actors_layer) else self
		spell_caster.projectile_parent = container


func _clear_encounters() -> void:
	for enemy: StageEnemy in _active_enemies:
		if is_instance_valid(enemy):
			if enemy.defeated.is_connected(_on_enemy_defeated):
				enemy.defeated.disconnect(_on_enemy_defeated)
			enemy.queue_free()
	_active_enemies.clear()
	if is_instance_valid(_active_boss):
		if _active_boss.boss_defeated.is_connected(_on_boss_defeated):
			_active_boss.boss_defeated.disconnect(_on_boss_defeated)
		_active_boss.queue_free()
	_active_boss = null


func _spawn_wave(wave_idx: int) -> void:
	var wave_counts: Array[int] = config.wave_enemy_counts if config != null else [2]
	if wave_idx >= wave_counts.size():
		_spawn_boss()
		return
	var count: int = maxi(wave_counts[wave_idx], 1)
	if _enemy_scene == null and ResourceLoader.exists(ENEMY_SCENE_PATH):
		_enemy_scene = load(ENEMY_SCENE_PATH) as PackedScene
	if _enemy_scene == null:
		_spawn_boss()
		return
	var host: Node = actors_layer if is_instance_valid(actors_layer) else self
	for idx: int in range(count):
		var enemy: StageEnemy = _enemy_scene.instantiate() as StageEnemy
		if enemy == null:
			continue
		var offset_x: float = 680.0 + float(idx) * 110.0
		enemy.position = Vector2(offset_x, player_spawn_pos.y)
		host.add_child(enemy)
		if config != null:
			(
				enemy
				. configure(
					config.enemy_max_health,
					config.enemy_move_speed,
					config.enemy_contact_damage,
					config.enemy_currency_reward,
					config.enemy_sprite_frame,
				)
			)
		enemy.set_target(player)
		enemy.defeated.connect(_on_enemy_defeated)
		_active_enemies.append(enemy)
	_update_hud_label()


func _spawn_boss() -> void:
	if _active_boss != null:
		return
	var boss_path: String = (
		config.boss_scene_path
		if config != null and not config.boss_scene_path.is_empty()
		else "res://features/bosses/stage_1_boss.tscn"
	)
	if _boss_scene == null and ResourceLoader.exists(boss_path):
		_boss_scene = load(boss_path) as PackedScene
	if _boss_scene == null:
		return
	var host: Node = actors_layer if is_instance_valid(actors_layer) else self
	var boss: BossBase = _boss_scene.instantiate() as BossBase
	if boss == null:
		return
	boss.position = boss_spawn_pos
	boss.projectile_parent = host
	host.add_child(boss)
	boss.set_target(player)
	boss.boss_defeated.connect(_on_boss_defeated)
	_active_boss = boss
	_update_hud_label()


func _on_enemy_defeated(enemy: StageEnemy, currency_reward: int) -> void:
	_active_enemies.erase(enemy)
	earned_currency += maxi(currency_reward, 0)
	if stage_finished:
		return
	if get_active_enemies().is_empty():
		current_wave_index += 1
		_spawn_wave(current_wave_index)
	else:
		_update_hud_label()


func _on_boss_defeated(boss_id: StringName, boss_rewards: Dictionary) -> void:
	if stage_finished:
		return
	stage_finished = true
	_active_boss = null
	var total_currency: int = earned_currency + int(boss_rewards.get("currency", 0))
	if config != null:
		total_currency += maxi(config.completion_currency, 0)

	var combined_gear: Array[String] = []
	var seen_gear: Dictionary[String, bool] = {}
	var raw_boss_gear: Variant = boss_rewards.get("gear_ids", [])
	if raw_boss_gear is Array:
		for g_entry: Variant in raw_boss_gear as Array:
			var gid: String = String(g_entry).strip_edges()
			if not gid.is_empty() and not seen_gear.has(gid):
				seen_gear[gid] = true
				combined_gear.append(gid)
	if config != null:
		for g_id: String in config.completion_gear_ids:
			var clean_id: String = g_id.strip_edges()
			if not clean_id.is_empty() and not seen_gear.has(clean_id):
				seen_gear[clean_id] = true
				combined_gear.append(clean_id)

	var reward_payload: Dictionary = {
		"currency": total_currency,
		"gear_ids": combined_gear,
	}
	_emit_victory_events(boss_id, total_currency, reward_payload)
	_show_outcome(
		"Stage %d Cleared!" % get_stage_id(),
		"Earned %d currency and %d gear drop(s)." % [total_currency, combined_gear.size()],
	)


func _on_player_defeated() -> void:
	if stage_finished:
		return
	stage_finished = true
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"player_defeated"):
		Signal(bus, &"player_defeated").emit(get_stage_id())
	_show_outcome(
		"Defeated",
		"Your mage fell in battle. Retry the stage or return to the Hub.",
	)


func _on_player_health_changed(_current_hp: int, _max_hp: int) -> void:
	_update_hud_label()


func _emit_victory_events(
	boss_id: StringName,
	total_currency: int,
	reward_payload: Dictionary,
) -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	var current_bal: int = _read_saved_currency()
	var next_bal: int = current_bal + maxi(total_currency, 0)
	if bus.has_signal(&"boss_defeated"):
		Signal(bus, &"boss_defeated").emit(boss_id, get_stage_id())
	if bus.has_signal(&"currency_changed"):
		Signal(bus, &"currency_changed").emit(next_bal, maxi(total_currency, 0))
	if bus.has_signal(&"stage_completed"):
		Signal(bus, &"stage_completed").emit(get_stage_id(), reward_payload)
	if bus.has_signal(&"save_requested"):
		Signal(bus, &"save_requested").emit()


func _read_saved_currency() -> int:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return 0
	var main_node: Node = tree.root.get_node_or_null("Main")
	if main_node != null:
		var save_mgr: Variant = main_node.get(&"save_manager")
		if save_mgr is SaveManager:
			var prof: SaveProfile = (save_mgr as SaveManager).get_profile()
			if prof != null:
				return maxi(prof.currency, 0)
	return 0


func _show_outcome(title_text: String, detail_text: String) -> void:
	if is_instance_valid(outcome_title_label):
		outcome_title_label.text = title_text
	if is_instance_valid(outcome_detail_label):
		outcome_detail_label.text = detail_text
	if is_instance_valid(outcome_overlay):
		outcome_overlay.visible = true


func _update_hud_label() -> void:
	if not is_instance_valid(status_hud_label):
		return
	var hp_text: String = ""
	if is_instance_valid(player):
		var max_hp: int = player.current_stats.max_health if player.current_stats != null else 100
		hp_text = "HP: %d/%d" % [player.current_health, max_hp]
	var phase_text: String = ""
	if is_instance_valid(_active_boss):
		phase_text = (
			" | Boss: %d/%d (P%d)"
			% [
				_active_boss.current_health,
				_active_boss.max_health,
				_active_boss.current_phase,
			]
		)
	else:
		phase_text = " | Wave %d" % (current_wave_index + 1)
	status_hud_label.text = "Stage %d | %s%s" % [get_stage_id(), hp_text, phase_text]


func _on_retry_pressed() -> void:
	retry_stage()


func _on_hub_pressed() -> void:
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"hub_requested"):
		Signal(bus, &"hub_requested").emit()


func _connect_ui_buttons() -> void:
	if is_instance_valid(retry_button) and not retry_button.pressed.is_connected(_on_retry_pressed):
		retry_button.pressed.connect(_on_retry_pressed)
	if is_instance_valid(hub_button) and not hub_button.pressed.is_connected(_on_hub_pressed):
		hub_button.pressed.connect(_on_hub_pressed)


func _disconnect_ui_buttons() -> void:
	if is_instance_valid(retry_button) and retry_button.pressed.is_connected(_on_retry_pressed):
		retry_button.pressed.disconnect(_on_retry_pressed)
	if is_instance_valid(hub_button) and hub_button.pressed.is_connected(_on_hub_pressed):
		hub_button.pressed.disconnect(_on_hub_pressed)


func _get_event_bus() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameEvents")
