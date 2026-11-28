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
var _known_currency: int = 0

var _active_enemies: Array[StageEnemy] = []
var _active_boss: BossBase = null
var _enemy_scene: PackedScene = null
var _boss_scene: PackedScene = null
var _pending_profile: Dictionary = {}
var _has_pending_profile: bool = false
var _bound_viewport: Viewport = null

@onready var player: PlayerMage = get_node_or_null("PlayerMage") as PlayerMage
@onready var spell_caster: SpellCaster = get_node_or_null("PlayerMage/SpellCaster") as SpellCaster
@onready var touch_hud: TouchHUD = get_node_or_null("TouchHUD") as TouchHUD
@onready var actors_layer: Node2D = get_node_or_null("ActorsLayer") as Node2D
@onready var top_bar: MarginContainer = get_node_or_null("StageHUD/TopBar") as MarginContainer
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
	_connect_event_bus()
	_bind_player_and_hud()
	_sync_top_bar_safe_area()
	if _has_pending_profile:
		_has_pending_profile = false
		_apply_profile_loadout(_pending_profile, false)
	start_stage()


func _exit_tree() -> void:
	JuiceHelpers.reset_time_scale()
	_disconnect_ui_buttons()
	_disconnect_event_bus()
	if is_instance_valid(player) and player.defeated.is_connected(_on_player_defeated):
		player.defeated.disconnect(_on_player_defeated)
	if is_instance_valid(player) and player.health_changed.is_connected(_on_player_health_changed):
		player.health_changed.disconnect(_on_player_health_changed)


func hydrate_from_profile(profile_dict: Dictionary) -> void:
	var normalised: SaveProfile = SaveProfile.from_dictionary(profile_dict)
	var clean_dict: Dictionary = normalised.to_dictionary()
	if not is_node_ready():
		_pending_profile = clean_dict
		_has_pending_profile = true
		return
	_apply_profile_loadout(clean_dict, not stage_finished)


func _apply_profile_loadout(clean_dict: Dictionary, reset_player_pose: bool) -> void:
	set_currency_balance(int(clean_dict.get("currency", 0)))
	var inv: GearInventory = GearInventory.create_with_defaults(false)
	inv.apply_save_dictionary(clean_dict)
	var stats: MageStats = inv.get_current_stats()
	if is_instance_valid(player):
		player.current_stats = stats.clone_deep()
		if reset_player_pose:
			player.reset_for_stage(player_spawn_pos)
		else:
			player.current_health = clampi(player.current_health, 0, stats.max_health)
	if is_instance_valid(spell_caster):
		spell_caster.current_stats = stats.clone_deep()
		spell_caster.apply_save_dictionary(clean_dict)
	if is_instance_valid(touch_hud) and is_instance_valid(spell_caster):
		touch_hud.bind_spell_caster(spell_caster)
	_update_hud_label()


func set_currency_balance(balance: int) -> void:
	_known_currency = maxi(balance, 0)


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
	_set_combat_active(true)
	if is_instance_valid(outcome_overlay):
		outcome_overlay.visible = false
	if is_instance_valid(player):
		player.reset_for_stage(player_spawn_pos)
	if is_instance_valid(spell_caster):
		spell_caster.clear_cooldowns()
	if is_instance_valid(touch_hud):
		touch_hud.refresh_spell_buttons()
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
		if is_instance_valid(touch_hud):
			touch_hud.bind_spell_caster(spell_caster)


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
	if is_instance_valid(actors_layer):
		for child: Node in actors_layer.get_children():
			if is_instance_valid(child) and not child.is_queued_for_deletion():
				child.queue_free()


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
	var total_currency: int = earned_currency + maxi(int(boss_rewards.get("currency", 0)), 0)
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

	var combined_spells: Array[String] = []
	var seen_spells: Dictionary[String, bool] = {}
	var raw_boss_spells: Variant = boss_rewards.get("spell_ids", [])
	if raw_boss_spells is Array:
		for s_entry: Variant in raw_boss_spells as Array:
			var sid: String = String(s_entry).strip_edges()
			if not sid.is_empty() and not seen_spells.has(sid):
				seen_spells[sid] = true
				combined_spells.append(sid)
	if config != null:
		for s_id: String in config.completion_spell_ids:
			var clean_sid: String = s_id.strip_edges()
			if not clean_sid.is_empty() and not seen_spells.has(clean_sid):
				seen_spells[clean_sid] = true
				combined_spells.append(clean_sid)

	var reward_payload: Dictionary = {
		"currency": total_currency,
		"gear_ids": combined_gear,
		"spell_ids": combined_spells,
	}
	_emit_victory_events(boss_id, total_currency, reward_payload)
	_set_combat_active(false)
	var outcome_detail: String = (
		"Earned %d currency and %d gear drop(s)." % [total_currency, combined_gear.size()]
	)
	if not combined_spells.is_empty():
		outcome_detail = (
			"Earned %d currency, %d gear drop(s), and %d new spell(s)!"
			% [total_currency, combined_gear.size(), combined_spells.size()]
		)
	_show_outcome("Stage %d Cleared!" % get_stage_id(), outcome_detail)


func _on_player_defeated() -> void:
	if stage_finished:
		return
	stage_finished = true
	_set_combat_active(false)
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
	var safe_earned: int = clampi(total_currency, 0, SaveProfile.MAX_SAFE_JSON_INT)
	var headroom: int = maxi(SaveProfile.MAX_SAFE_JSON_INT - _known_currency, 0)
	var next_bal: int = _known_currency + mini(safe_earned, headroom)
	_known_currency = next_bal
	if bus.has_signal(&"boss_defeated"):
		Signal(bus, &"boss_defeated").emit(boss_id, get_stage_id())
	if bus.has_signal(&"currency_changed"):
		Signal(bus, &"currency_changed").emit(next_bal, safe_earned)
	if bus.has_signal(&"stage_completed"):
		Signal(bus, &"stage_completed").emit(get_stage_id(), reward_payload)
	if bus.has_signal(&"save_requested"):
		Signal(bus, &"save_requested").emit()


func _set_combat_active(active: bool) -> void:
	if is_instance_valid(player):
		player.set_physics_process(active)
	if is_instance_valid(spell_caster):
		spell_caster.set_physics_process(active)
	if is_instance_valid(actors_layer):
		actors_layer.process_mode = (
			Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		)
	if is_instance_valid(touch_hud):
		if not active:
			touch_hud.set_virtual_axis(0.0)
		touch_hud.visible = active
		touch_hud.process_mode = (
			Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
		)


func _connect_event_bus() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	var cached: Variant = bus.get(&"latest_currency")
	if cached is int:
		_known_currency = maxi(cached as int, 0)
	if bus.has_signal(&"save_loaded"):
		var save_sig := Signal(bus, &"save_loaded")
		if not save_sig.is_connected(_on_save_loaded):
			save_sig.connect(_on_save_loaded)
	if bus.has_signal(&"currency_changed"):
		var cur_sig := Signal(bus, &"currency_changed")
		if not cur_sig.is_connected(_on_currency_changed):
			cur_sig.connect(_on_currency_changed)
	if bus.has_signal(&"feedback_requested"):
		var fb_sig := Signal(bus, &"feedback_requested")
		if not fb_sig.is_connected(_on_feedback_requested):
			fb_sig.connect(_on_feedback_requested)
	var vp: Viewport = get_viewport()
	if vp != null:
		_bound_viewport = vp
		if not vp.size_changed.is_connected(_sync_top_bar_safe_area):
			vp.size_changed.connect(_sync_top_bar_safe_area)


func _disconnect_event_bus() -> void:
	var vp: Viewport = _bound_viewport if is_instance_valid(_bound_viewport) else get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_top_bar_safe_area):
		vp.size_changed.disconnect(_sync_top_bar_safe_area)
	_bound_viewport = null
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	if bus.has_signal(&"save_loaded"):
		var save_sig := Signal(bus, &"save_loaded")
		if save_sig.is_connected(_on_save_loaded):
			save_sig.disconnect(_on_save_loaded)
	if bus.has_signal(&"currency_changed"):
		var cur_sig := Signal(bus, &"currency_changed")
		if cur_sig.is_connected(_on_currency_changed):
			cur_sig.disconnect(_on_currency_changed)
	if bus.has_signal(&"feedback_requested"):
		var fb_sig := Signal(bus, &"feedback_requested")
		if fb_sig.is_connected(_on_feedback_requested):
			fb_sig.disconnect(_on_feedback_requested)


func _on_feedback_requested(tier: StringName, _world_pos: Vector2) -> void:
	if not is_instance_valid(player) or not is_instance_valid(player.shake_camera):
		return
	var profile: Dictionary = JuiceHelpers.get_tier_profile(tier)
	var trauma: float = float(profile.get("trauma", 0.0))
	if trauma > 0.0:
		player.shake_camera.add_trauma(trauma)


func _sync_top_bar_safe_area() -> void:
	SafeAreaHelpers.sync_from_display(top_bar, self, 24, false)


func _on_save_loaded(profile: Dictionary) -> void:
	var normalised: SaveProfile = SaveProfile.from_dictionary(profile)
	_apply_profile_loadout(normalised.to_dictionary(), false)


func _on_currency_changed(new_balance: int, _delta: int) -> void:
	_known_currency = maxi(new_balance, 0)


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
