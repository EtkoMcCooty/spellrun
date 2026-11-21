extends TestSuite


func test_gear_item_validation_and_deep_clone() -> bool:
	var item := GearItemResource.new()
	assert_false(item.is_valid(), "empty gear item is invalid")
	assert_eq(item.slot, GearItemResource.GearSlot.WEAPON, "default slot is WEAPON")
	assert_approx(item.cast_speed_multiplier, 1.0, 0.001, "default cast speed is 1.0")

	item.id = &"wand_ember"
	item.display_name = "Ember Wand"
	item.slot = GearItemResource.GearSlot.WEAPON
	item.bonus_health = 25
	item.bonus_spell_power = 12.5
	item.bonus_defence = 2.0
	item.cast_speed_multiplier = 1.2
	assert_true(item.is_valid(), "populated gear item is valid")

	var cloned: GearItemResource = item.clone_deep()
	assert_not_null(cloned, "clone_deep returns a GearItemResource")
	assert_ne(cloned, item, "clone_deep creates a distinct instance")
	cloned.bonus_health = 999
	cloned.bonus_spell_power = 500.0
	assert_eq(item.bonus_health, 25, "original health remains isolated after clone mutation")
	assert_approx(item.bonus_spell_power, 12.5, 0.001, "original spell power remains isolated")
	return true


func test_mage_stats_base_floor_and_gear_derivation() -> bool:
	var empty_gear: Dictionary[int, GearItemResource] = {}
	var base_stats: MageStats = MageStats.compute_from_gear(empty_gear)
	assert_eq(base_stats.max_health, 100, "base floor max_health is 100")
	assert_approx(base_stats.spell_power, 10.0, 0.001, "base floor spell_power is 10.0")
	assert_approx(base_stats.defence, 0.0, 0.001, "base floor defence is 0.0")
	assert_approx(base_stats.cast_speed_multiplier, 1.0, 0.001, "base floor cast_speed is 1.0")

	var wand := GearItemResource.new()
	wand.id = &"wand_oak"
	wand.display_name = "Oak Wand"
	wand.slot = GearItemResource.GearSlot.WEAPON
	wand.bonus_health = 10
	wand.bonus_spell_power = 15.0
	wand.cast_speed_multiplier = 1.25

	var robe := GearItemResource.new()
	robe.id = &"robe_linen"
	robe.display_name = "Linen Robe"
	robe.slot = GearItemResource.GearSlot.ROBE
	robe.bonus_health = 40
	robe.bonus_defence = 6.5
	robe.cast_speed_multiplier = 1.1

	var hat := GearItemResource.new()
	hat.id = &"hat_pointy"
	hat.display_name = "Pointy Hat"
	hat.slot = GearItemResource.GearSlot.HAT
	hat.bonus_health = 15
	hat.bonus_spell_power = 5.0
	hat.bonus_defence = 2.5
	hat.cast_speed_multiplier = 1.0

	var wrong_slot_hat := GearItemResource.new()
	wrong_slot_hat.id = &"hat_wrong"
	wrong_slot_hat.display_name = "Mismatched Hat"
	wrong_slot_hat.slot = GearItemResource.GearSlot.ROBE
	wrong_slot_hat.bonus_health = 500

	var equipped: Dictionary[int, GearItemResource] = {
		GearItemResource.GearSlot.WEAPON: wand,
		GearItemResource.GearSlot.ROBE: robe,
		GearItemResource.GearSlot.HAT: hat,
	}
	var full_stats: MageStats = MageStats.compute_from_gear(equipped)
	assert_eq(full_stats.max_health, 165, "3-slot health sums base + bonuses")
	assert_approx(full_stats.spell_power, 30.0, 0.001, "3-slot spell_power sums accurately")
	assert_approx(full_stats.defence, 9.0, 0.001, "3-slot defence sums accurately")
	assert_approx(
		full_stats.cast_speed_multiplier,
		1.35,
		0.001,
		"3-slot cast speed stacks delta from 1.0 cleanly",
	)

	var unsafe_equipped: Dictionary[int, GearItemResource] = {
		GearItemResource.GearSlot.WEAPON: null,
		GearItemResource.GearSlot.HAT: wrong_slot_hat,
	}
	var safe_stats: MageStats = MageStats.compute_from_gear(unsafe_equipped)
	assert_eq(safe_stats.max_health, 100, "null and mismatched slots are safely ignored")

	var extreme_wand := GearItemResource.new()
	extreme_wand.id = &"wand_hyper"
	extreme_wand.display_name = "Hyper Wand"
	extreme_wand.slot = GearItemResource.GearSlot.WEAPON
	extreme_wand.cast_speed_multiplier = 10.0
	var clamped_high: MageStats = MageStats.compute_from_gear(
		{GearItemResource.GearSlot.WEAPON: extreme_wand}
	)
	assert_approx(
		clamped_high.cast_speed_multiplier,
		MageStats.MAX_CAST_SPEED_MULTIPLIER,
		0.001,
		"cast speed is clamped to MAX_CAST_SPEED_MULTIPLIER",
	)

	var slow_wand := GearItemResource.new()
	slow_wand.id = &"wand_sloth"
	slow_wand.display_name = "Sloth Wand"
	slow_wand.slot = GearItemResource.GearSlot.WEAPON
	slow_wand.cast_speed_multiplier = 0.01
	var clamped_low: MageStats = MageStats.compute_from_gear(
		{GearItemResource.GearSlot.WEAPON: slow_wand}
	)
	assert_approx(
		clamped_low.cast_speed_multiplier,
		MageStats.MIN_CAST_SPEED_MULTIPLIER,
		0.001,
		"cast speed is clamped to MIN_CAST_SPEED_MULTIPLIER",
	)

	assert_approx(
		full_stats.compute_effective_cooldown(2.7),
		2.0,
		0.001,
		"effective cooldown divides base cooldown by cast speed",
	)

	var delta: Dictionary[StringName, float] = full_stats.delta_against(base_stats)
	assert_approx(delta.get(&"max_health", 0.0), 65.0, 0.001, "delta_against max_health")
	assert_approx(delta.get(&"spell_power", 0.0), 20.0, 0.001, "delta_against spell_power")
	assert_approx(delta.get(&"defence", 0.0), 9.0, 0.001, "delta_against defence")
	assert_approx(
		delta.get(&"cast_speed_multiplier", 0.0),
		0.35,
		0.001,
		"delta_against cast_speed_multiplier",
	)
	return true


func test_spell_resource_validation_and_scaling() -> bool:
	var spell := SpellResource.new()
	assert_false(spell.is_valid(), "empty spell resource is invalid")
	assert_eq(spell.delivery_type, SpellResource.DELIVERY_PROJECTILE, "default delivery projectile")

	spell.id = &"firebolt"
	spell.display_name = "Firebolt"
	spell.element = &"fire"
	spell.base_damage = 20.0
	spell.cooldown_sec = 0.8
	spell.delivery_type = SpellResource.DELIVERY_AOE
	assert_true(spell.is_valid(), "populated spell with valid delivery is valid")

	var invalid_spell: SpellResource = spell.clone_deep()
	assert_ne(invalid_spell, spell, "spell clone_deep returns distinct instance")
	invalid_spell.delivery_type = &"invalid_mode"
	assert_false(invalid_spell.is_valid(), "unknown delivery_type fails validation")
	assert_true(spell.is_valid(), "original spell unaffected by clone mutation")

	var stats := MageStats.new()
	stats.spell_power = 25.0
	var scaled: float = spell.compute_scaled_damage(stats)
	assert_true(scaled > spell.base_damage, "spell power increases scaled damage")
	assert_approx(scaled, 45.0, 0.001, "scaled damage equals base_damage + spell_power")
	return true


func test_game_events_autoload_and_signals() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	assert_not_null(tree, "SceneTree main loop is available")
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	assert_not_null(bus, "GameEvents autoload singleton is registered in SceneTree.root")
	if bus == null:
		return true

	var received: Dictionary = {
		"gear_slot": -1,
		"stats": null,
		"stage_id": -1,
		"hub": false,
		"feedback_tier": &"",
	}

	var on_gear := func(slot: int, _item: GearItemResource) -> void: received["gear_slot"] = slot
	var on_stats := func(s: MageStats) -> void: received["stats"] = s
	var on_stage := func(id: int) -> void: received["stage_id"] = id
	var on_hub := func() -> void: received["hub"] = true
	var on_feedback := func(tier: StringName, _pos: Vector2) -> void:
		received["feedback_tier"] = tier

	bus.connect("gear_equipped", on_gear)
	bus.connect("stats_recalculated", on_stats)
	bus.connect("stage_requested", on_stage)
	bus.connect("hub_requested", on_hub)
	bus.connect("feedback_requested", on_feedback)

	var sample_gear := GearItemResource.new()
	var sample_stats := MageStats.new()
	bus.emit_signal("gear_equipped", GearItemResource.GearSlot.ROBE, sample_gear)
	bus.emit_signal("stats_recalculated", sample_stats)
	bus.emit_signal("stage_requested", 2)
	bus.emit_signal("hub_requested")
	bus.emit_signal("feedback_requested", &"large", Vector2(120.0, 40.0))

	assert_eq(
		received["gear_slot"], GearItemResource.GearSlot.ROBE, "gear_equipped signal received"
	)
	assert_eq(received["stats"], sample_stats, "stats_recalculated signal received")
	assert_eq(received["stage_id"], 2, "stage_requested signal received")
	assert_true(bool(received["hub"]), "hub_requested signal received")
	assert_eq(received["feedback_tier"], &"large", "feedback_requested signal received")

	bus.disconnect("gear_equipped", on_gear)
	bus.disconnect("stats_recalculated", on_stats)
	bus.disconnect("stage_requested", on_stage)
	bus.disconnect("hub_requested", on_hub)
	bus.disconnect("feedback_requested", on_feedback)
	return true


func test_shake_camera_trauma_decay_and_rest() -> bool:
	var cam := ShakeCamera2D.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(cam)
	await tree.process_frame

	assert_false(cam.ignore_rotation, "ShakeCamera2D disables ignore_rotation so roll works")
	cam.decay = 2.0
	cam.add_trauma(0.6)
	cam.add_trauma(0.8)
	assert_approx(cam.trauma, 1.0, 0.001, "trauma clamps at 1.0")

	var previous_scale: float = Engine.time_scale
	Engine.time_scale = 0.05
	cam.step_shake(0.01)
	assert_true(cam.trauma < 1.0, "shake decays using real time even during hit-stop")
	assert_true(
		cam.offset != Vector2.ZERO or absf(cam.rotation) > 0.0,
		"non-zero trauma displaces camera offset or rotation",
	)
	Engine.time_scale = previous_scale

	var step_count: int = 0
	var max_steps: int = 20
	while cam.trauma > 0.0 and step_count < max_steps:
		cam.step_shake(0.05)
		step_count += 1

	assert_approx(cam.trauma, 0.0, 0.0001, "trauma decays to 0 within 1 / decay seconds")
	assert_eq(cam.offset, Vector2.ZERO, "camera offset resets cleanly at rest")
	assert_approx(cam.rotation, 0.0, 0.0001, "camera rotation resets cleanly at rest")

	cam.queue_free()
	await tree.process_frame
	return true


func test_juice_helpers_hit_stop_overlap_and_squash_pop() -> bool:
	var small_profile: Dictionary = JuiceHelpers.get_tier_profile(JuiceHelpers.TIER_SMALL)
	var medium_profile: Dictionary = JuiceHelpers.get_tier_profile(JuiceHelpers.TIER_MEDIUM)
	var large_profile: Dictionary = JuiceHelpers.get_tier_profile(JuiceHelpers.TIER_LARGE)

	assert_true(float(small_profile.get("trauma", 0.0)) > 0.0, "small tier has positive trauma")
	assert_approx(float(small_profile.get("hit_stop_sec", 1.0)), 0.0, 0.001, "small has no stop")
	assert_true(
		float(medium_profile.get("hit_stop_sec", 0.0)) > 0.0,
		"medium tier defines hit-stop duration",
	)
	assert_true(
		float(large_profile.get("trauma", 0.0)) > float(medium_profile.get("trauma", 0.0)),
		"large tier trauma exceeds medium tier",
	)

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var juice := JuiceHelpers.new()
	juice.trigger_hit_stop(tree, 0.05, 0.05)
	assert_approx(Engine.time_scale, 0.05, 0.001, "first hit-stop slows Engine.time_scale")

	await tree.create_timer(0.03, true, false, true).timeout
	juice.trigger_hit_stop(tree, 0.08, 0.05)

	await tree.create_timer(0.035, true, false, true).timeout
	assert_approx(
		Engine.time_scale,
		0.05,
		0.001,
		"overlapping second hit-stop stays slowed after first timer elapses",
	)

	await tree.create_timer(0.07, true, false, true).timeout
	assert_approx(
		Engine.time_scale,
		1.0,
		0.001,
		"Engine.time_scale restores to 1.0 after longer overlapping hit-stop",
	)
	juice.reset_time_scale()

	var pop_node := Node2D.new()
	tree.root.add_child(pop_node)
	var tw: Tween = JuiceHelpers.apply_squash_pop(pop_node, Vector2(1.3, 0.7), 0.06)
	assert_not_null(tw, "apply_squash_pop returns active Tween")
	await tw.finished
	assert_approx(pop_node.scale.x, 1.0, 0.01, "squash/stretch pop returns X scale to 1.0")
	assert_approx(pop_node.scale.y, 1.0, 0.01, "squash/stretch pop returns Y scale to 1.0")
	pop_node.queue_free()

	var kb_right: Vector2 = JuiceHelpers.compute_knockback_velocity(
		Vector2(10.0, 0.0), Vector2(50.0, 0.0), 200.0, -100.0
	)
	assert_approx(kb_right.x, 200.0, 0.001, "knockback pushes target away from source")
	assert_approx(kb_right.y, -100.0, 0.001, "knockback applies upward lift")

	await tree.process_frame
	return true


func test_app_router_hub_and_stage_navigation() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var packed: PackedScene = load("res://main.tscn")
	assert_not_null(packed, "res://main.tscn loads cleanly")
	if packed == null:
		return true

	var main_node: Node = packed.instantiate()
	tree.root.add_child(main_node)
	await tree.process_frame

	assert_eq(main_node.get("current_route"), 0, "Main starts on Route.HUB")
	var hub_scene: Node = main_node.call("get_active_scene")
	assert_not_null(hub_scene, "initial Hub scene is mounted in SceneContainer")

	var stage1_scene: Node = main_node.call("navigate_to_stage", 1)
	assert_not_null(stage1_scene, "navigate_to_stage(1) mounts Stage 1 scene")
	assert_eq(main_node.get("current_route"), 1, "current_route updates to Route.STAGE")
	assert_eq(main_node.get("active_stage_id"), 1, "active_stage_id updates to 1")
	await tree.process_frame
	assert_false(is_instance_valid(hub_scene), "previous Hub scene is freed on transition")

	var bus: Node = tree.root.get_node_or_null("GameEvents")
	assert_not_null(bus, "GameEvents available for router signal navigation")
	if bus != null:
		bus.emit_signal("stage_requested", 2)
		assert_eq(main_node.get("active_stage_id"), 2, "GameEvents.stage_requested mounts Stage 2")
		await tree.process_frame
		assert_false(is_instance_valid(stage1_scene), "Stage 1 scene freed when entering Stage 2")

		bus.emit_signal("hub_requested")
		assert_eq(main_node.get("current_route"), 0, "GameEvents.hub_requested returns to HUB")
		assert_not_null(main_node.call("get_active_scene"), "Hub scene re-mounted via signal")

	main_node.queue_free()
	await tree.process_frame
	return true
