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

	var whitespace_id: GearItemResource = item.clone_deep()
	whitespace_id.id = &"   "
	assert_false(whitespace_id.is_valid(), "whitespace-only id fails validation")

	var inf_speed: GearItemResource = item.clone_deep()
	inf_speed.cast_speed_multiplier = INF
	assert_false(inf_speed.is_valid(), "infinite cast_speed_multiplier fails validation")

	var nan_power: GearItemResource = item.clone_deep()
	nan_power.bonus_spell_power = NAN
	assert_false(nan_power.is_valid(), "NaN bonus_spell_power fails validation")

	var bad_slot: GearItemResource = item.clone_deep()
	bad_slot.slot = 99 as GearItemResource.GearSlot
	assert_false(bad_slot.is_valid(), "out-of-enum slot fails validation")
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

	var invalid_nan_hat := GearItemResource.new()
	invalid_nan_hat.id = &"hat_nan"
	invalid_nan_hat.display_name = "Corrupt Hat"
	invalid_nan_hat.slot = GearItemResource.GearSlot.HAT
	invalid_nan_hat.bonus_spell_power = NAN
	invalid_nan_hat.cast_speed_multiplier = NAN

	var out_of_enum_item := GearItemResource.new()
	out_of_enum_item.id = &"accessory_99"
	out_of_enum_item.display_name = "Out Of Enum"
	out_of_enum_item.slot = 99 as GearItemResource.GearSlot
	out_of_enum_item.bonus_health = 999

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
		99: out_of_enum_item,
	}
	var safe_stats: MageStats = MageStats.compute_from_gear(unsafe_equipped)
	assert_eq(safe_stats.max_health, 100, "null, mismatched, and out-of-enum slots ignored")

	var nan_safe: MageStats = MageStats.compute_from_gear(
		{GearItemResource.GearSlot.WEAPON: wand, GearItemResource.GearSlot.HAT: invalid_nan_hat}
	)
	assert_approx(nan_safe.spell_power, 25.0, 0.001, "invalid NaN gear does not poison stats")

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

	var curse_robe := GearItemResource.new()
	curse_robe.id = &"robe_cursed"
	curse_robe.display_name = "Cursed Robe"
	curse_robe.slot = GearItemResource.GearSlot.ROBE
	curse_robe.bonus_health = -500
	curse_robe.bonus_spell_power = -50.0
	curse_robe.bonus_defence = -20.0
	var floored: MageStats = MageStats.compute_from_gear(
		{GearItemResource.GearSlot.ROBE: curse_robe}
	)
	assert_eq(floored.max_health, 1, "max_health floors at 1")
	assert_approx(floored.spell_power, 0.0, 0.001, "spell_power floors at 0.0")
	assert_approx(floored.defence, 0.0, 0.001, "defence floors at 0.0")

	assert_approx(
		full_stats.compute_effective_cooldown(2.7),
		2.0,
		0.001,
		"effective cooldown divides base cooldown by cast speed",
	)

	var zero_speed_stats := MageStats.new()
	zero_speed_stats.cast_speed_multiplier = 0.0
	assert_approx(
		zero_speed_stats.compute_effective_cooldown(1.0),
		4.0,
		0.001,
		"zero cast_speed clamps to MIN_CAST_SPEED_MULTIPLIER without div-by-zero",
	)
	assert_approx(
		zero_speed_stats.compute_effective_cooldown(-2.0),
		0.0,
		0.001,
		"negative base cooldown floors at 0.0",
	)
	assert_approx(
		zero_speed_stats.compute_effective_cooldown(INF),
		0.0,
		0.001,
		"non-finite base cooldown returns 0.0",
	)

	var delta: Dictionary[StringName, float] = full_stats.delta_against(base_stats)
	assert_approx(float(delta.get(&"max_health", 0.0)), 65.0, 0.001, "delta_against max_health")
	assert_approx(float(delta.get(&"spell_power", 0.0)), 20.0, 0.001, "delta_against spell_power")
	assert_approx(float(delta.get(&"defence", 0.0)), 9.0, 0.001, "delta_against defence")
	assert_approx(
		float(delta.get(&"cast_speed_multiplier", 0.0)),
		0.35,
		0.001,
		"delta_against cast_speed_multiplier",
	)

	var null_delta: Dictionary[StringName, float] = full_stats.delta_against(null)
	assert_approx(float(null_delta.get(&"max_health", 0.0)), 65.0, 0.001, "delta_against(null)")

	var cloned_stats: MageStats = full_stats.clone_deep()
	assert_ne(cloned_stats, full_stats, "MageStats clone_deep creates distinct copy")
	cloned_stats.max_health = 999
	assert_eq(full_stats.max_health, 165, "original MageStats isolated from clone")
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

	var ws_element: SpellResource = spell.clone_deep()
	ws_element.element = &"  "
	assert_false(ws_element.is_valid(), "whitespace-only element fails validation")

	var bad_cd: SpellResource = spell.clone_deep()
	bad_cd.cooldown_sec = 0.0
	assert_false(bad_cd.is_valid(), "zero cooldown fails validation")

	var inf_dmg: SpellResource = spell.clone_deep()
	inf_dmg.base_damage = INF
	assert_false(inf_dmg.is_valid(), "infinite base_damage fails validation")

	var stats := MageStats.new()
	stats.spell_power = 25.0
	var scaled: float = spell.compute_scaled_damage(stats)
	assert_true(scaled > spell.base_damage, "spell power increases scaled damage")
	assert_approx(scaled, 45.0, 0.001, "scaled damage equals base_damage + spell_power")
	assert_approx(spell.compute_scaled_damage(null), 20.0, 0.001, "null stats uses base_damage")
	return true


func test_game_events_autoload_and_signals() -> bool:
	assert_true(is_instance_valid(GameEvents), "GameEvents autoload singleton is available")

	var declared_signals: Array[StringName] = [
		&"gear_equipped",
		&"stats_recalculated",
		&"spell_cast_requested",
		&"spell_cast",
		&"spell_fused",
		&"currency_changed",
		&"stage_requested",
		&"hub_requested",
		&"stage_completed",
		&"boss_defeated",
		&"player_defeated",
		&"feedback_requested",
		&"save_requested",
		&"save_loaded",
	]
	for sig_name: StringName in declared_signals:
		assert_true(GameEvents.has_signal(sig_name), "GameEvents declares signal %s" % sig_name)

	var received: Dictionary = {
		"gear_slot": -1,
		"gear_item": null,
		"stats": null,
		"stage_id": -1,
		"hub": false,
		"feedback_tier": &"",
		"feedback_pos": Vector2.ZERO,
		"currency": -1,
		"boss_id": &"",
	}

	var on_gear := func(slot: int, item: GearItemResource) -> void:
		received["gear_slot"] = slot
		received["gear_item"] = item
	var on_stats := func(s: MageStats) -> void: received["stats"] = s
	var on_stage := func(id: int) -> void: received["stage_id"] = id
	var on_hub := func() -> void: received["hub"] = true
	var on_feedback := func(tier: StringName, pos: Vector2) -> void:
		received["feedback_tier"] = tier
		received["feedback_pos"] = pos
	var on_currency := func(balance: int, _delta: int) -> void: received["currency"] = balance
	var on_boss := func(boss_id: StringName, _stage_id: int) -> void: received["boss_id"] = boss_id

	GameEvents.gear_equipped.connect(on_gear)
	GameEvents.stats_recalculated.connect(on_stats)
	GameEvents.stage_requested.connect(on_stage)
	GameEvents.hub_requested.connect(on_hub)
	GameEvents.feedback_requested.connect(on_feedback)
	GameEvents.currency_changed.connect(on_currency)
	GameEvents.boss_defeated.connect(on_boss)

	var sample_gear := GearItemResource.new()
	var sample_stats := MageStats.new()
	GameEvents.gear_equipped.emit(GearItemResource.GearSlot.ROBE, sample_gear)
	GameEvents.stats_recalculated.emit(sample_stats)
	GameEvents.stage_requested.emit(2)
	GameEvents.hub_requested.emit()
	GameEvents.feedback_requested.emit(&"large", Vector2(120.0, 40.0))
	GameEvents.currency_changed.emit(250, 50)
	GameEvents.boss_defeated.emit(&"boss_1", 1)

	assert_eq(received["gear_slot"], GearItemResource.GearSlot.ROBE, "gear_equipped slot received")
	assert_eq(received["gear_item"], sample_gear, "gear_equipped item payload received")
	assert_eq(received["stats"], sample_stats, "stats_recalculated signal received")
	assert_eq(received["stage_id"], 2, "stage_requested signal received")
	assert_true(bool(received["hub"]), "hub_requested signal received")
	assert_eq(received["feedback_tier"], &"large", "feedback_requested tier received")
	assert_eq(received["feedback_pos"], Vector2(120.0, 40.0), "feedback_requested pos received")
	assert_eq(received["currency"], 250, "currency_changed signal received")
	assert_eq(received["boss_id"], &"boss_1", "boss_defeated signal received")

	GameEvents.gear_equipped.disconnect(on_gear)
	GameEvents.stats_recalculated.disconnect(on_stats)
	GameEvents.stage_requested.disconnect(on_stage)
	GameEvents.hub_requested.disconnect(on_hub)
	GameEvents.feedback_requested.disconnect(on_feedback)
	GameEvents.currency_changed.disconnect(on_currency)
	GameEvents.boss_defeated.disconnect(on_boss)
	return true


func test_shake_camera_trauma_decay_and_rest() -> bool:
	var cam := ShakeCamera2D.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(cam)
	await tree.process_frame

	assert_false(cam.ignore_rotation, "ShakeCamera2D disables ignore_rotation so roll works")
	cam.decay = 2.0
	cam.add_trauma(-0.5)
	assert_approx(cam.trauma, 0.0, 0.0001, "negative trauma addition is ignored")
	cam.add_trauma(NAN)
	assert_approx(cam.trauma, 0.0, 0.0001, "NaN trauma addition is ignored")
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

	# Verify external trauma reset still snaps offset and rotation to exact rest.
	cam.trauma = 0.0
	cam.step_shake(0.016)
	assert_eq(cam.offset, Vector2.ZERO, "external trauma reset zeroes camera offset")
	assert_approx(cam.rotation, 0.0, 0.0001, "external trauma reset zeroes camera rotation")

	cam.add_trauma(1.0)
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
	var previous_scale: float = Engine.time_scale

	# Case 1: Shorter freeze followed by longer freeze restores after the longer freeze.
	JuiceHelpers.trigger_hit_stop(tree, 0.05, 0.05)
	assert_approx(Engine.time_scale, 0.05, 0.001, "first hit-stop slows Engine.time_scale")
	await tree.create_timer(0.03, true, false, true).timeout
	JuiceHelpers.trigger_hit_stop(tree, 0.08, 0.05)
	await tree.create_timer(0.04, true, false, true).timeout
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

	# Case 2: Longer freeze followed by shorter freeze must NOT end early.
	JuiceHelpers.trigger_hit_stop(tree, 0.12, 0.05)
	await tree.create_timer(0.03, true, false, true).timeout
	JuiceHelpers.trigger_hit_stop(tree, 0.03, 0.1)
	await tree.create_timer(0.045, true, false, true).timeout
	assert_approx(
		Engine.time_scale,
		0.05,
		0.001,
		"shorter overlapping hit-stop preserves remaining freeze duration",
	)
	await tree.create_timer(0.075, true, false, true).timeout
	assert_approx(
		Engine.time_scale,
		1.0,
		0.001,
		"Engine.time_scale restores to 1.0 after longer initial freeze completes",
	)
	JuiceHelpers.reset_time_scale()
	Engine.time_scale = previous_scale

	# Squash pop guards unparented nodes cleanly.
	var unparented := Node2D.new()
	var null_tw: Tween = JuiceHelpers.apply_squash_pop(unparented)
	assert_null(null_tw, "apply_squash_pop ignores nodes outside SceneTree")
	assert_eq(unparented.scale, Vector2.ONE, "unparented node scale remains undeformed")
	unparented.free()

	# Re-popping kills the prior tween and settles back to Vector2.ONE before timeout.
	var pop_node := Node2D.new()
	tree.root.add_child(pop_node)
	var tw_first: Tween = JuiceHelpers.apply_squash_pop(pop_node, Vector2(1.3, 0.7), 0.12)
	var tw: Tween = JuiceHelpers.apply_squash_pop(pop_node, Vector2(1.4, 0.6), 0.06, tw_first)
	assert_not_null(tw, "apply_squash_pop returns active Tween")
	if tw_first != null:
		assert_false(tw_first.is_valid(), "re-popping kills previous Tween cleanly")
	if tw != null:
		var deadline_usec: int = Time.get_ticks_usec() + 500_000
		while tw.is_running() and Time.get_ticks_usec() < deadline_usec:
			await tree.process_frame
		assert_false(tw.is_running(), "squash/stretch tween finishes before timeout")
		assert_approx(pop_node.scale.x, 1.0, 0.01, "squash/stretch pop returns X scale to 1.0")
		assert_approx(pop_node.scale.y, 1.0, 0.01, "squash/stretch pop returns Y scale to 1.0")
	pop_node.queue_free()

	var kb_right: Vector2 = JuiceHelpers.compute_knockback_velocity(
		Vector2(10.0, 0.0), Vector2(50.0, 0.0), 200.0, -100.0
	)
	assert_approx(kb_right.x, 200.0, 0.001, "knockback pushes target away from source")
	assert_approx(kb_right.y, -100.0, 0.001, "knockback applies upward lift")

	var kb_coincident: Vector2 = JuiceHelpers.compute_knockback_velocity(
		Vector2(20.0, 0.0), Vector2(20.0, 0.0), 150.0, -80.0
	)
	assert_approx(kb_coincident.x, 150.0, 0.001, "coincident knockback defaults rightwards")
	assert_eq(
		JuiceHelpers.compute_knockback_velocity(Vector2.ZERO, Vector2(10.0, 0.0), 0.0),
		Vector2.ZERO,
		"zero-force knockback returns Vector2.ZERO",
	)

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

	assert_null(main_node.call("navigate_to_stage", 0), "invalid stage_id 0 is rejected")
	assert_null(main_node.call("navigate_to_stage", -1), "negative stage_id is rejected")
	assert_eq(main_node.get("active_stage_id"), 1, "active_stage_id unchanged on invalid stage")

	GameEvents.stage_requested.emit(2)
	await tree.process_frame
	assert_eq(main_node.get("active_stage_id"), 2, "GameEvents.stage_requested mounts Stage 2")
	assert_false(is_instance_valid(stage1_scene), "Stage 1 scene freed when entering Stage 2")

	GameEvents.hub_requested.emit()
	await tree.process_frame
	assert_eq(main_node.get("current_route"), 0, "GameEvents.hub_requested returns to HUB")
	assert_not_null(main_node.call("get_active_scene"), "Hub scene re-mounted via signal")

	var stage1_factory := func() -> Node:
		var custom := Node2D.new()
		custom.name = "CustomStage1"
		return custom
	main_node.call("register_route", &"stage_1", stage1_factory)
	var custom_stage: Node = main_node.call("navigate_to_stage", 1)
	assert_not_null(custom_stage, "registered route factory produces stage scene")
	assert_eq(custom_stage.name, "CustomStage1", "registered factory overrides placeholder")

	main_node.call("register_route", &"", Callable())
	assert_not_null(main_node.call("navigate_to_hub"), "invalid route registration is ignored")

	main_node.queue_free()
	await tree.process_frame
	return true
