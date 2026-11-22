extends TestSuite

const BOSS_BASE_PATH: String = "res://features/bosses/boss_base.gd"
const BOSS_1_SCENE_PATH: String = "res://features/bosses/stage_1_boss.tscn"
const BOSS_2_SCENE_PATH: String = "res://features/bosses/stage_2_boss.tscn"
const STAGE_ENEMY_SCENE_PATH: String = "res://features/stages/stage_enemy.tscn"
const STAGE_1_SCENE_PATH: String = "res://features/stages/stage_1.tscn"
const STAGE_2_SCENE_PATH: String = "res://features/stages/stage_2.tscn"
const TILESET_PATH: String = "res://features/stages/stage_tileset.tres"
const PLAYER_SCENE_PATH: String = "res://features/player/player_mage.tscn"


func test_player_damage_dodge_iframes_and_defeat() -> bool:
	var packed: PackedScene = load(PLAYER_SCENE_PATH) as PackedScene
	assert_not_null(packed, "PlayerMage scene must load")
	if packed == null:
		return true

	var player: PlayerMage = packed.instantiate() as PlayerMage
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(player)
	await tree.process_frame

	assert_true(
		player.has_method(&"apply_damage"),
		"PlayerMage must implement apply_damage() for stage/boss combat",
	)
	if not player.has_method(&"apply_damage"):
		player.queue_free()
		await tree.process_frame
		return true

	var stats := MageStats.new()
	stats.max_health = 100
	stats.defence = 5.0
	player.set(&"current_stats", stats)
	player.call(&"reset_for_stage", Vector2.ZERO)

	var defeated_flag: Dictionary = {"count": 0}
	var on_defeated := func() -> void: defeated_flag["count"] = int(defeated_flag["count"]) + 1
	if player.has_signal(&"defeated"):
		Signal(player, &"defeated").connect(on_defeated)

	var dealt: int = int(player.call(&"apply_damage", 25.0, &"physical", Vector2(40.0, 0.0)))
	assert_eq(dealt, 20, "Defence of 5 should mitigate 25 damage down to 20")
	assert_eq(player.current_health, 80, "Player health should decrease to 80")

	# Dodge grants i-frames
	player.request_dodge()
	var dodged_dmg: int = int(player.call(&"apply_damage", 50.0, &"fire", Vector2(40.0, 0.0)))
	assert_eq(dodged_dmg, 0, "Dodging must grant invulnerability frames")
	assert_eq(player.current_health, 80, "Health must remain 80 during dodge")

	# Reset and deal lethal damage
	player.call(&"reset_for_stage", Vector2.ZERO)
	assert_eq(player.current_health, 100, "reset_for_stage must restore full health")
	player.call(&"apply_damage", 500.0, &"arcane", Vector2(40.0, 0.0))
	assert_eq(player.current_health, 0, "Lethal damage must clamp health at 0")
	assert_eq(int(defeated_flag["count"]), 1, "Lethal damage must emit player defeated once")

	if player.has_signal(&"defeated") and Signal(player, &"defeated").is_connected(on_defeated):
		Signal(player, &"defeated").disconnect(on_defeated)
	player.queue_free()
	await tree.process_frame
	return true


func test_boss_base_and_stage_bosses_escalation() -> bool:
	assert_true(ResourceLoader.exists(BOSS_BASE_PATH), "boss_base.gd must exist")
	assert_true(ResourceLoader.exists(BOSS_1_SCENE_PATH), "stage_1_boss.tscn must exist")
	assert_true(ResourceLoader.exists(BOSS_2_SCENE_PATH), "stage_2_boss.tscn must exist")
	if (
		not ResourceLoader.exists(BOSS_BASE_PATH)
		or not ResourceLoader.exists(BOSS_1_SCENE_PATH)
		or not ResourceLoader.exists(BOSS_2_SCENE_PATH)
	):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var b1_packed: PackedScene = load(BOSS_1_SCENE_PATH) as PackedScene
	var b2_packed: PackedScene = load(BOSS_2_SCENE_PATH) as PackedScene
	var boss1: CharacterBody2D = b1_packed.instantiate() as CharacterBody2D
	var boss2: CharacterBody2D = b2_packed.instantiate() as CharacterBody2D
	tree.root.add_child(boss1)
	tree.root.add_child(boss2)
	await tree.process_frame

	assert_eq(
		StringName(boss1.call(&"get_boss_id")), &"stone_warden", "Boss 1 ID must be stone_warden"
	)
	assert_eq(
		StringName(boss2.call(&"get_boss_id")),
		&"archon_sovereign",
		"Boss 2 ID must be archon_sovereign",
	)
	assert_true(
		int(boss2.get(&"max_health")) > int(boss1.get(&"max_health")),
		"Boss 2 must have higher max_health than Boss 1",
	)

	var events: Dictionary = {"telegraphs": 0, "phase": 1, "b1_rewards": {}, "b2_rewards": {}}
	var on_tele := func(_name: StringName, _dur: float) -> void:
		events["telegraphs"] = int(events["telegraphs"]) + 1
	var on_phase := func(new_p: int) -> void: events["phase"] = new_p
	var on_b1_def := func(_id: StringName, rewards: Dictionary) -> void:
		events["b1_rewards"] = rewards
	var on_b2_def := func(_id: StringName, rewards: Dictionary) -> void:
		events["b2_rewards"] = rewards

	Signal(boss1, &"telegraph_started").connect(on_tele)
	Signal(boss1, &"boss_defeated").connect(on_b1_def)
	Signal(boss2, &"phase_changed").connect(on_phase)
	Signal(boss2, &"boss_defeated").connect(on_b2_def)

	var dummy_target := Node2D.new()
	dummy_target.position = Vector2(200.0, 0.0)
	tree.root.add_child(dummy_target)
	boss1.position = Vector2(500.0, 0.0)
	for i: int in range(15):
		boss1.call(&"step_boss", 0.1, dummy_target)
	assert_true(int(events["telegraphs"]) >= 1, "Boss 1 must telegraph attacks when engaging")

	# Boss 2 escalates to phase 2 at <= 50% HP
	var b2_max: int = int(boss2.get(&"max_health"))
	boss2.call(&"apply_damage", float(b2_max) * 0.6, &"fire", Vector2.ZERO)
	assert_eq(int(events["phase"]), 2, "Boss 2 must transition to Phase 2 below 50% HP")
	assert_eq(int(boss2.get(&"current_phase")), 2, "Boss 2 current_phase property must be 2")

	# Defeat both bosses and verify rewards
	boss1.call(&"apply_damage", 9999.0, &"arcane", Vector2.ZERO)
	boss2.call(&"apply_damage", 9999.0, &"storm", Vector2.ZERO)
	var b1_rew: Dictionary = events["b1_rewards"]
	var b2_rew: Dictionary = events["b2_rewards"]
	assert_true(int(b1_rew.get("currency", 0)) > 0, "Boss 1 must award currency")
	assert_true(
		"wand_storm" in (b1_rew.get("gear_ids", []) as Array),
		"Boss 1 must award wand_storm gear drop",
	)
	assert_true(int(b2_rew.get("currency", 0)) > 0, "Boss 2 must award currency")
	assert_true(
		"robe_astral" in (b2_rew.get("gear_ids", []) as Array),
		"Boss 2 must award robe_astral gear drop",
	)

	dummy_target.queue_free()
	boss1.queue_free()
	boss2.queue_free()
	await tree.process_frame
	return true


func test_stage_enemy_combat_and_drop() -> bool:
	assert_true(ResourceLoader.exists(STAGE_ENEMY_SCENE_PATH), "stage_enemy.tscn must exist")
	if not ResourceLoader.exists(STAGE_ENEMY_SCENE_PATH):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var packed: PackedScene = load(STAGE_ENEMY_SCENE_PATH) as PackedScene
	var enemy: CharacterBody2D = packed.instantiate() as CharacterBody2D
	tree.root.add_child(enemy)
	await tree.process_frame

	var drop_info: Dictionary = {"count": 0, "currency": 0}
	var on_defeated := func(_e: Node, reward: int) -> void:
		drop_info["count"] = int(drop_info["count"]) + 1
		drop_info["currency"] = reward
	Signal(enemy, &"defeated").connect(on_defeated)

	enemy.set(&"max_health", 40)
	enemy.set(&"current_health", 40)
	enemy.set(&"currency_reward", 15)
	enemy.call(&"apply_damage", 15.0, &"fire", Vector2.ZERO)
	assert_eq(int(enemy.get(&"current_health")), 25, "Enemy HP should decrease to 25")
	assert_eq(int(drop_info["count"]), 0, "Enemy should not be defeated yet")

	enemy.call(&"apply_damage", 30.0, &"arcane", Vector2.ZERO)
	assert_eq(int(drop_info["count"]), 1, "Enemy defeat signal should fire once")
	assert_eq(int(drop_info["currency"]), 15, "Enemy defeat should report 15 currency")

	await tree.process_frame
	return true


func test_stage_tileset_and_tilemap_scenes_valid() -> bool:
	assert_true(ResourceLoader.exists(TILESET_PATH), "stage_tileset.tres must exist")
	assert_true(ResourceLoader.exists(STAGE_1_SCENE_PATH), "stage_1.tscn must exist")
	assert_true(ResourceLoader.exists(STAGE_2_SCENE_PATH), "stage_2.tscn must exist")
	if (
		not ResourceLoader.exists(TILESET_PATH)
		or not ResourceLoader.exists(STAGE_1_SCENE_PATH)
		or not ResourceLoader.exists(STAGE_2_SCENE_PATH)
	):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for scene_info: Array in [[STAGE_1_SCENE_PATH, 1], [STAGE_2_SCENE_PATH, 2]]:
		var path: String = String(scene_info[0])
		var expected_id: int = int(scene_info[1])
		var packed: PackedScene = load(path) as PackedScene
		assert_not_null(packed, "Should load stage scene %s" % path)
		var stage_root: Node2D = packed.instantiate() as Node2D
		tree.root.add_child(stage_root)
		await tree.process_frame

		var tile_layer: TileMapLayer = stage_root.get_node_or_null("TerrainLayer") as TileMapLayer
		assert_not_null(tile_layer, "%s must contain TileMapLayer named TerrainLayer" % path)
		if tile_layer != null:
			assert_not_null(tile_layer.tile_set, "%s TerrainLayer must have a TileSet" % path)
			assert_true(
				tile_layer.get_used_cells().size() > 0,
				"%s TerrainLayer must have painted terrain cells" % path,
			)
		assert_eq(
			int(stage_root.call(&"get_stage_id")),
			expected_id,
			"%s must report stage_id %d" % [path, expected_id],
		)
		stage_root.queue_free()
		await tree.process_frame
	return true


func test_stage_wave_progression_victory_rewards_and_retry() -> bool:
	assert_true(ResourceLoader.exists(STAGE_1_SCENE_PATH), "stage_1.tscn must exist")
	if not ResourceLoader.exists(STAGE_1_SCENE_PATH):
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var packed: PackedScene = load(STAGE_1_SCENE_PATH) as PackedScene
	var stage: Node2D = packed.instantiate() as Node2D
	tree.root.add_child(stage)
	await tree.process_frame

	var bus: Node = tree.root.get_node_or_null("GameEvents")
	var sig_counts: Dictionary = {
		"stage_completed": 0,
		"boss_defeated": 0,
		"player_defeated": 0,
		"last_rewards": {},
	}
	var on_stage_done := func(sid: int, rewards: Dictionary) -> void:
		if sid == 1:
			sig_counts["stage_completed"] = int(sig_counts["stage_completed"]) + 1
			sig_counts["last_rewards"] = rewards
	var on_boss_done := func(_bid: StringName, _sid: int) -> void:
		sig_counts["boss_defeated"] = int(sig_counts["boss_defeated"]) + 1
	var on_player_dead := func(_sid: int) -> void:
		sig_counts["player_defeated"] = int(sig_counts["player_defeated"]) + 1

	if bus != null:
		Signal(bus, &"stage_completed").connect(on_stage_done)
		Signal(bus, &"boss_defeated").connect(on_boss_done)
		Signal(bus, &"player_defeated").connect(on_player_dead)

	# Simulate player defeat and retry without corrupting rewards
	var player: PlayerMage = stage.call(&"get_player") as PlayerMage
	assert_not_null(player, "StageController must expose PlayerMage")
	if player != null:
		player.call(&"apply_damage", 9999.0, &"physical", Vector2.ZERO)
		assert_eq(int(sig_counts["player_defeated"]), 1, "Player defeat must emit player_defeated")
		assert_true(
			bool(stage.call(&"is_outcome_visible")), "Defeat must show retry outcome overlay"
		)
		stage.call(&"retry_stage")
		assert_false(bool(stage.call(&"is_outcome_visible")), "retry_stage must hide overlay")
		assert_eq(
			player.current_health,
			player.current_stats.max_health,
			"retry_stage must restore player health",
		)
		assert_eq(int(sig_counts["stage_completed"]), 0, "Retry must not trigger stage_completed")

	# Clear all waves until boss spawns, then defeat boss
	var safety: int = 0
	while stage.call(&"get_active_boss") == null and safety < 10:
		safety += 1
		var enemies: Array = stage.call(&"get_active_enemies") as Array
		if enemies.is_empty():
			break
		for enemy: Node in enemies:
			if is_instance_valid(enemy):
				enemy.call(&"apply_damage", 9999.0, &"fire", Vector2.ZERO)
		await tree.process_frame

	var boss: Node = stage.call(&"get_active_boss") as Node
	assert_not_null(boss, "Clearing stage enemy waves must spawn the Stage Boss")
	if boss != null:
		boss.call(&"apply_damage", 9999.0, &"arcane", Vector2.ZERO)
		await tree.process_frame

	assert_eq(int(sig_counts["boss_defeated"]), 1, "Boss defeat must emit GameEvents.boss_defeated")
	assert_eq(
		int(sig_counts["stage_completed"]), 1, "Clearing boss must emit GameEvents.stage_completed"
	)
	assert_true(bool(stage.call(&"is_outcome_visible")), "Victory must show outcome overlay")

	# Verify stale actors/projectiles are cleared on retry_stage()
	var actors_layer: Node = stage.get_node_or_null("ActorsLayer")
	if actors_layer != null:
		var stray := Node2D.new()
		actors_layer.add_child(stray)
		stage.call(&"retry_stage")
		await tree.process_frame
		assert_false(
			is_instance_valid(stray),
			"retry_stage must clear stray projectiles/children in ActorsLayer",
		)

	if bus != null:
		if Signal(bus, &"stage_completed").is_connected(on_stage_done):
			Signal(bus, &"stage_completed").disconnect(on_stage_done)
		if Signal(bus, &"boss_defeated").is_connected(on_boss_done):
			Signal(bus, &"boss_defeated").disconnect(on_boss_done)
		if Signal(bus, &"player_defeated").is_connected(on_player_dead):
			Signal(bus, &"player_defeated").disconnect(on_player_dead)

	stage.queue_free()
	await tree.process_frame
	return true


func test_boss_projectile_dodge_and_stage2_currency_accumulation() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	var proj_packed: PackedScene = (
		load("res://features/bosses/boss_attack_projectile.tscn") as PackedScene
	)
	var player_packed: PackedScene = load(PLAYER_SCENE_PATH) as PackedScene
	assert_not_null(proj_packed, "BossAttackProjectile scene must load")
	assert_not_null(player_packed, "PlayerMage scene must load")
	if proj_packed == null or player_packed == null:
		return true

	var player: PlayerMage = player_packed.instantiate() as PlayerMage
	tree.root.add_child(player)
	await tree.process_frame
	player.reset_for_stage(Vector2(100.0, 100.0))

	var proj: Area2D = proj_packed.instantiate() as Area2D
	tree.root.add_child(proj)
	proj.global_position = Vector2(104.0, 100.0)
	proj.call(&"configure", Vector2.LEFT, 200.0, 20.0, &"arcane")

	# Dodging lets projectile pass harmlessly without expiring or dealing damage
	player.request_dodge()
	await tree.physics_frame
	await tree.physics_frame
	assert_eq(player.current_health, 100, "Dodging player must take 0 projectile damage")
	assert_true(is_instance_valid(proj), "Projectile must pass through dodging player")

	# Clear dodge and verify projectile hits when overlapping
	player.reset_for_stage(Vector2(100.0, 100.0))
	if is_instance_valid(proj):
		proj.global_position = Vector2(104.0, 100.0)
	await tree.physics_frame
	await tree.physics_frame
	assert_eq(player.current_health, 80, "Non-dodging player must take 20 projectile damage")
	if is_instance_valid(proj):
		proj.queue_free()
	player.queue_free()
	await tree.process_frame

	# Verify Stage 2 preserves prior saved currency via GameEvents.save_loaded
	if bus != null and bus.has_signal(&"save_loaded"):
		Signal(bus, &"save_loaded").emit({"currency": 45})
	var stage2_packed: PackedScene = load(STAGE_2_SCENE_PATH) as PackedScene
	var stage2: Node2D = stage2_packed.instantiate() as Node2D
	tree.root.add_child(stage2)
	await tree.process_frame

	var captured_bal: Dictionary = {"new_bal": -1}
	var on_cur := func(new_bal: int, _delta: int) -> void: captured_bal["new_bal"] = new_bal
	if bus != null:
		Signal(bus, &"currency_changed").connect(on_cur)

	var safety: int = 0
	while stage2.call(&"get_active_boss") == null and safety < 10:
		safety += 1
		var enemies: Array = stage2.call(&"get_active_enemies") as Array
		for enemy: Node in enemies:
			if is_instance_valid(enemy):
				enemy.call(&"apply_damage", 9999.0, &"storm", Vector2.ZERO)
		await tree.process_frame

	var boss2: Node = stage2.call(&"get_active_boss") as Node
	assert_not_null(boss2, "Stage 2 waves must spawn Stage2Boss")
	if boss2 != null:
		boss2.call(&"apply_damage", 9999.0, &"arcane", Vector2.ZERO)
		await tree.process_frame

	assert_true(
		int(captured_bal["new_bal"]) > 45,
		"Stage 2 victory must add rewards onto prior saved currency (45)",
	)
	if bus != null and Signal(bus, &"currency_changed").is_connected(on_cur):
		Signal(bus, &"currency_changed").disconnect(on_cur)

	stage2.queue_free()
	await tree.process_frame
	return true
