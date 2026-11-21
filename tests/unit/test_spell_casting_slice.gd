extends TestSuite

const SPELL_TRES_PATHS: Dictionary[StringName, String] = {
	&"firebolt": "res://features/combat_spells/data/firebolt.tres",
	&"frost_shard": "res://features/combat_spells/data/frost_shard.tres",
	&"arcane_nova": "res://features/combat_spells/data/arcane_nova.tres",
	&"storm_lance": "res://features/combat_spells/data/storm_lance.tres",
}


class DummyCombatTarget:
	extends CharacterBody2D

	var total_damage: float = 0.0
	var hit_count: int = 0
	var last_element: StringName = &""
	var last_knockback_force: float = 0.0

	func apply_damage(amount: float, element: StringName, _source_pos: Vector2) -> void:
		total_damage += amount
		hit_count += 1
		last_element = element

	func apply_knockback(source_pos: Vector2, force: float, upward_lift: float = -120.0) -> void:
		last_knockback_force = force
		velocity = JuiceHelpers.compute_knockback_velocity(
			source_pos, global_position, force, upward_lift
		)


func _load_vfx_sheet() -> Texture2D:
	return load("res://assets/vfx/spell_vfx_sheet.png") as Texture2D


func _load_spell_tres(path: String) -> SpellResource:
	return load(path) as SpellResource


func _load_projectile_scene() -> PackedScene:
	return load("res://features/combat_spells/spell_projectile.tscn") as PackedScene


func _load_aoe_scene() -> PackedScene:
	return load("res://features/combat_spells/spell_aoe_burst.tscn") as PackedScene


func _make_dummy_target(pos: Vector2) -> DummyCombatTarget:
	var target := DummyCombatTarget.new()
	target.position = pos
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 20.0
	shape_node.shape = circle
	target.add_child(shape_node)
	return target


func _make_custom_spell(spell_id: StringName, element: StringName = &"fire") -> SpellResource:
	var res := SpellResource.new()
	res.id = spell_id
	res.display_name = "Custom %s" % String(spell_id)
	res.element = element
	res.base_damage = 22.0
	res.cooldown_sec = 0.8
	res.delivery_type = SpellResource.DELIVERY_PROJECTILE
	res.is_fused = true
	return res


func _step_physics_frames(tree: SceneTree, count: int) -> void:
	for _i: int in range(count):
		await tree.physics_frame


func test_spell_tres_resources_and_vfx_sheet_load() -> bool:
	var vfx_sheet: Texture2D = _load_vfx_sheet()
	assert_not_null(vfx_sheet, "Blender spell_vfx_sheet.png loads as Texture2D")
	if vfx_sheet != null:
		assert_eq(vfx_sheet.get_width(), 256, "spell_vfx_sheet width is 256px (4x64)")
		assert_eq(vfx_sheet.get_height(), 64, "spell_vfx_sheet height is 64px")

	assert_eq(SpellBook.get_vfx_frame(&"fire"), 0, "Fire element maps to VFX frame 0")
	assert_eq(SpellBook.get_vfx_frame(&"frost"), 1, "Frost element maps to VFX frame 1")
	assert_eq(SpellBook.get_vfx_frame(&"arcane"), 2, "Arcane element maps to VFX frame 2")
	assert_eq(SpellBook.get_vfx_frame(&"storm"), 3, "Storm element maps to VFX frame 3")
	assert_eq(
		SpellBook.get_vfx_frame(&""),
		SpellBook.INVALID_VFX_FRAME,
		"Empty element maps to INVALID_VFX_FRAME (-1)",
	)

	var padded := SpellResource.new()
	padded.id = &" bad_spell "
	padded.display_name = "Bad"
	padded.element = &"fire"
	assert_false(padded.is_valid(), "SpellResource rejects whitespace in id")
	padded.id = &"ok_spell"
	padded.element = &" fire "
	assert_false(padded.is_valid(), "SpellResource rejects whitespace in element")

	var expected_meta: Dictionary[StringName, Array] = {
		&"firebolt": [&"fire", SpellResource.DELIVERY_PROJECTILE],
		&"frost_shard": [&"frost", SpellResource.DELIVERY_PROJECTILE],
		&"arcane_nova": [&"arcane", SpellResource.DELIVERY_AOE],
		&"storm_lance": [&"storm", SpellResource.DELIVERY_BEAM],
	}
	for spell_id: StringName in SPELL_TRES_PATHS:
		var res: SpellResource = _load_spell_tres(SPELL_TRES_PATHS[spell_id])
		assert_not_null(res, "Spell .tres loads cleanly: %s" % spell_id)
		if res == null:
			continue
		assert_true(res.is_valid(), "Spell .tres passes is_valid(): %s" % spell_id)
		assert_eq(res.id, spell_id, "Spell .tres id matches key: %s" % spell_id)
		assert_eq(res.element, expected_meta[spell_id][0], "Element matches for %s" % spell_id)
		assert_eq(
			res.delivery_type, expected_meta[spell_id][1], "Delivery matches for %s" % spell_id
		)
		assert_false(res.is_fused, "Base elemental spell %s has is_fused = false" % spell_id)

		var clone: SpellResource = res.clone_deep()
		assert_not_null(clone, "clone_deep returns valid SpellResource")
		if clone != null:
			var orig_dmg: float = res.base_damage
			clone.base_damage += 50.0
			assert_approx(
				res.base_damage,
				orig_dmg,
				0.001,
				"Mutating clone_deep preserves loaded .tres template",
			)
	return true


func test_spell_book_catalogue_cooldowns_and_save_hydration() -> bool:
	var bare_book := SpellBook.create_with_defaults(false)
	assert_true(bare_book.get_unlocked_ids().is_empty(), "create_with_defaults(false) empty")
	assert_false(bare_book.register_spell(null), "register_spell(null) rejected")
	assert_false(bare_book.register_spell(SpellResource.new()), "Invalid spell rejected")

	var book := SpellBook.create_with_defaults(true)
	assert_eq(book.get_all_catalogue_spells().size(), 4, "Catalogue registers 4 base spells")
	assert_true(book.is_unlocked(&"firebolt"), "Starter unlocks firebolt")
	assert_true(book.is_unlocked(&"frost_shard"), "Starter unlocks frost_shard")
	assert_false(book.is_unlocked(&"storm_lance"), "Starter does not unlock storm_lance")
	assert_eq(book.get_equipped_spell(0).id, &"firebolt", "Starter equips firebolt in slot 0")
	assert_eq(book.get_equipped_spell(1).id, &"frost_shard", "Starter equips frost_shard in slot 1")

	assert_false(
		book.equip_spell_to_slot(0, &"storm_lance"),
		"Locked spell cannot be equipped",
	)
	assert_false(
		book.equip_spell_to_slot(2, &"firebolt"),
		"Out-of-range slot 2 cannot be equipped",
	)
	assert_false(
		book.equip_spell_to_slot(-1, &"firebolt"),
		"Negative slot -1 cannot be equipped",
	)

	# Verify try_start_cast scales damage & cooldown from MageStats and enforces cooldowns.
	var stats := MageStats.new()
	stats.spell_power = 22.0
	stats.cast_speed_multiplier = 2.0

	var cast_ok: Dictionary = book.try_start_cast(0, stats)
	assert_true(cast_ok.get("ok", false), "Firebolt cast succeeds when slot 0 ready")
	assert_approx(cast_ok.get("damage", 0.0), 40.0, 0.001, "Firebolt scales damage 18 + 22 = 40")
	assert_approx(
		cast_ok.get("cooldown_sec", 0.0),
		0.3,
		0.001,
		"Firebolt cooldown scales 0.6 / 2.0 = 0.3s",
	)
	assert_false(book.can_cast_slot(0), "Slot 0 blocked while on cooldown")
	assert_false(
		book.try_start_cast(0, stats).get("ok", true),
		"Duplicate cast while on cooldown fails",
	)

	# Non-finite and non-positive deltas never alter remaining cooldowns.
	var before_cd: float = book.get_remaining_cooldown(0)
	book.step_cooldowns(0.0)
	book.step_cooldowns(-0.5)
	book.step_cooldowns(NAN)
	book.step_cooldowns(INF)
	assert_approx(
		book.get_remaining_cooldown(0),
		before_cd,
		0.0001,
		"Invalid delta step_cooldowns leaves cooldown intact",
	)

	book.step_cooldowns(0.15)
	assert_approx(book.get_remaining_cooldown(0), 0.15, 0.001, "Stepping 0.15s leaves 0.15s")
	book.step_cooldowns(0.20)
	assert_approx(book.get_remaining_cooldown(0), 0.0, 0.001, "Cooldown clamps cleanly at 0.0")
	assert_true(book.can_cast_slot(0), "Slot 0 ready again after cooldown finishes")

	# Verify unlock + equip + save hydration.
	assert_true(book.unlock_spell(&"storm_lance"), "Unlocking storm_lance succeeds")
	assert_true(book.equip_spell_to_slot(1, &"storm_lance"), "Equipping storm_lance in slot 1")
	assert_eq(book.get_equipped_spell(1).id, &"storm_lance", "Slot 1 now holds storm_lance")

	(
		book
		. apply_save_dictionary(
			{
				"version": 1,
				"unlocked_spell_ids": ["firebolt", "arcane_nova", "fake_spell"],
				"equipped_spell_ids": ["arcane_nova", "storm_lance", "firebolt"],
			}
		)
	)
	assert_true(book.is_unlocked(&"arcane_nova"), "apply_save_dictionary unlocks arcane_nova")
	assert_false(book.is_unlocked(&"fake_spell"), "apply_save_dictionary ignores unknown IDs")
	assert_eq(
		book.get_equipped_spell(0).id,
		&"arcane_nova",
		"apply_save_dictionary equips first valid unlocked spell in slot 0",
	)
	assert_eq(
		book.get_equipped_spell(1).id,
		&"firebolt",
		"apply_save_dictionary skips unowned storm_lance and equips firebolt in slot 1",
	)

	book.apply_save_dictionary({"version": 99, "unlocked_spell_ids": ["storm_lance"]})
	assert_true(
		book.is_unlocked(&"firebolt") and not book.is_unlocked(&"storm_lance"),
		"Unsupported schema version restores starter spells cleanly",
	)
	return true


func test_spell_projectile_beam_and_aoe_delivery_hit_and_knockback() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var proj_scene: PackedScene = _load_projectile_scene()
	var aoe_scene: PackedScene = _load_aoe_scene()
	assert_not_null(proj_scene, "spell_projectile.tscn loads cleanly")
	assert_not_null(aoe_scene, "spell_aoe_burst.tscn loads cleanly")
	if proj_scene == null or aoe_scene == null:
		return true

	var arena := Node2D.new()
	tree.root.add_child(arena)
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	var feedback_tiers: Array[StringName] = []
	var on_fb := func(tier: StringName, _pos: Vector2) -> void: feedback_tiers.append(tier)
	if bus != null:
		Signal(bus, &"feedback_requested").connect(on_fb)

	# 1. Single-target projectile (Firebolt) moves right, damages, knocks back & frees itself.
	var firebolt: SpellResource = _load_spell_tres(SPELL_TRES_PATHS[&"firebolt"])
	var t1: DummyCombatTarget = _make_dummy_target(Vector2(60.0, 0.0))
	arena.add_child(t1)
	var proj: SpellProjectile = proj_scene.instantiate() as SpellProjectile
	proj.position = Vector2(0.0, 0.0)
	arena.add_child(proj)
	proj.configure(firebolt, 1, 28.0, null)

	await _step_physics_frames(tree, 15)
	assert_eq(t1.hit_count, 1, "Firebolt projectile hits target exactly once")
	assert_approx(t1.total_damage, 28.0, 0.001, "Firebolt applies 28.0 damage")
	assert_eq(t1.last_element, &"fire", "Firebolt delivers fire element")
	assert_true(t1.velocity.x > 0.0, "Firebolt applies rightward knockback velocity")
	assert_true(not is_instance_valid(proj), "Single-hit Firebolt projectile frees on impact")
	assert_true(
		feedback_tiers.has(JuiceHelpers.TIER_SMALL),
		"Firebolt impact emits TIER_SMALL feedback_requested",
	)

	# 2. Piercing beam (Storm Lance) pierces two targets cleanly without double-hits.
	var storm: SpellResource = _load_spell_tres(SPELL_TRES_PATHS[&"storm_lance"])
	var t2: DummyCombatTarget = _make_dummy_target(Vector2(50.0, 120.0))
	var t3: DummyCombatTarget = _make_dummy_target(Vector2(140.0, 120.0))
	arena.add_child(t2)
	arena.add_child(t3)
	var beam: SpellProjectile = proj_scene.instantiate() as SpellProjectile
	beam.position = Vector2(0.0, 120.0)
	arena.add_child(beam)
	beam.configure(storm, 1, 42.0, null)

	await _step_physics_frames(tree, 18)
	assert_eq(t2.hit_count, 1, "Storm Lance hits first target once")
	assert_eq(t3.hit_count, 1, "Storm Lance pierces and hits second target once")
	assert_approx(t3.total_damage, 42.0, 0.001, "Storm Lance deals full damage to pierced target")
	assert_true(
		feedback_tiers.has(JuiceHelpers.TIER_MEDIUM),
		"Storm Lance emits TIER_MEDIUM feedback_requested",
	)

	# 3. Radial AoE Burst (Arcane Nova) expands and damages overlapping target once, then frees.
	var nova: SpellResource = _load_spell_tres(SPELL_TRES_PATHS[&"arcane_nova"])
	var t4: DummyCombatTarget = _make_dummy_target(Vector2(30.0, 260.0))
	arena.add_child(t4)
	var aoe: SpellAoeBurst = aoe_scene.instantiate() as SpellAoeBurst
	aoe.position = Vector2(0.0, 260.0)
	arena.add_child(aoe)
	aoe.configure(nova, 38.0, null)

	await _step_physics_frames(tree, 28)
	assert_eq(t4.hit_count, 1, "Arcane Nova AoE damages overlapping target once")
	assert_approx(t4.total_damage, 38.0, 0.001, "Arcane Nova applies 38.0 damage")
	assert_true(t4.velocity.x > 0.0, "Arcane Nova applies radial knockback away from centre")
	assert_true(not is_instance_valid(aoe), "Arcane Nova auto-frees cleanly after burst duration")

	if bus != null and Signal(bus, &"feedback_requested").is_connected(on_fb):
		Signal(bus, &"feedback_requested").disconnect(on_fb)
	JuiceHelpers.reset_time_scale()
	assert_approx(Engine.time_scale, 1.0, 0.001, "Engine.time_scale resets cleanly to 1.0")
	arena.queue_free()
	await tree.process_frame
	return true


func test_spell_caster_game_events_and_signal_lifecycle() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	assert_not_null(bus, "GameEvents available for SpellCaster lifecycle test")
	if bus == null:
		return true

	var base_req_conns: int = Signal(bus, &"spell_cast_requested").get_connections().size()
	var base_stats_conns: int = Signal(bus, &"stats_recalculated").get_connections().size()
	var base_save_conns: int = Signal(bus, &"save_loaded").get_connections().size()
	var base_fused_conns: int = Signal(bus, &"spell_fused").get_connections().size()

	var arena := Node2D.new()
	var holder := Node2D.new()
	holder.position = Vector2(100.0, 80.0)
	arena.add_child(holder)

	var caster := SpellCaster.new()
	caster.handle_input_actions = false
	caster.enable_hit_stop = false
	caster.projectile_parent = arena
	holder.add_child(caster)
	tree.root.add_child(arena)
	await tree.process_frame

	var cast_events: Array[SpellResource] = []
	var on_cast := func(s: SpellResource) -> void: cast_events.append(s)
	Signal(bus, &"spell_cast").connect(on_cast)

	# Sync boosted MageStats before casting slot 0.
	var stats := MageStats.new()
	stats.spell_power = 25.0
	stats.cast_speed_multiplier = 2.0
	Signal(bus, &"stats_recalculated").emit(stats)

	Signal(bus, &"spell_cast_requested").emit(0)
	await tree.process_frame
	assert_eq(cast_events.size(), 1, "spell_cast_requested emits GameEvents.spell_cast")
	assert_eq(cast_events[0].id, &"firebolt", "Slot 0 casts firebolt")
	assert_true(caster.get_remaining_cooldown(0) > 0.0, "Slot 0 enters cooldown after cast")

	# Spawned projectile exists in arena cleanly and blocked from immediate recast.
	Signal(bus, &"spell_cast_requested").emit(0)
	assert_eq(cast_events.size(), 1, "Immediate duplicate slot 0 cast blocked by cooldown")

	# Unlock a fused spell via GameEvents.spell_fused and equip it.
	var fused := _make_custom_spell(&"steam_blast", &"frost")
	Signal(bus, &"spell_fused").emit(fused, 40)
	assert_true(
		caster.spell_book.is_unlocked(&"steam_blast"),
		"spell_fused registers and unlocks fused spell on SpellCaster",
	)
	assert_true(caster.equip_spell(0, &"steam_blast"), "Fused spell equips cleanly to slot 0")

	# Save hydration resets to loaded equipped spells.
	(
		Signal(bus, &"save_loaded")
		. emit(
			{
				"version": 1,
				"unlocked_spell_ids": ["firebolt", "frost_shard"],
				"equipped_spell_ids": ["frost_shard", "firebolt"],
			}
		)
	)
	assert_eq(
		caster.spell_book.get_equipped_spell(0).id,
		&"frost_shard",
		"save_loaded updates SpellCaster slot 0 to frost_shard",
	)

	if Signal(bus, &"spell_cast").is_connected(on_cast):
		Signal(bus, &"spell_cast").disconnect(on_cast)

	# Verify _exit_tree disconnects all 4 GameEvents listeners and _enter_tree restores cleanly.
	holder.remove_child(caster)
	await tree.process_frame
	assert_eq(
		Signal(bus, &"spell_cast_requested").get_connections().size(),
		base_req_conns,
		"_exit_tree disconnects spell_cast_requested",
	)
	assert_eq(
		Signal(bus, &"stats_recalculated").get_connections().size(),
		base_stats_conns,
		"_exit_tree disconnects stats_recalculated",
	)
	assert_eq(
		Signal(bus, &"save_loaded").get_connections().size(),
		base_save_conns,
		"_exit_tree disconnects save_loaded",
	)
	assert_eq(
		Signal(bus, &"spell_fused").get_connections().size(),
		base_fused_conns,
		"_exit_tree disconnects spell_fused",
	)

	holder.add_child(caster)
	await tree.process_frame
	assert_eq(
		Signal(bus, &"spell_cast_requested").get_connections().size(),
		base_req_conns + 1,
		"_enter_tree restores single spell_cast_requested connection",
	)
	assert_eq(
		Signal(bus, &"spell_fused").get_connections().size(),
		base_fused_conns + 1,
		"_enter_tree restores single spell_fused connection",
	)

	JuiceHelpers.reset_time_scale()
	arena.queue_free()
	await tree.process_frame
	return true
