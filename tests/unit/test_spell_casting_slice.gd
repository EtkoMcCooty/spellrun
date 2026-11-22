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


class DummyFacingHolder:
	extends Node2D

	var facing_direction: int = 1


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
	bare_book.apply_save_dictionary({"version": 1.0, "unlocked_spell_ids": ["firebolt"]})
	assert_true(bare_book.is_unlocked(&"firebolt"), "Bare book hydrates float version 1.0")

	var book := SpellBook.create_with_defaults(true)
	assert_eq(book.get_all_catalogue_spells().size(), 4, "Catalogue registers 4 base spells")
	assert_true(book.is_unlocked(&"firebolt"), "Starter unlocks firebolt")
	assert_true(book.is_unlocked(&"frost_shard"), "Starter unlocks frost_shard")
	assert_false(book.is_unlocked(&"storm_lance"), "Starter does not unlock storm_lance")
	assert_eq(book.get_equipped_spell(0).id, &"firebolt", "Starter equips firebolt in slot 0")
	assert_eq(book.get_equipped_spell(1).id, &"frost_shard", "Starter equips frost_shard in slot 1")

	# Verify get_spell clone isolation & base-spell collision protection.
	var fb_a: SpellResource = book.get_spell(&"firebolt")
	var fb_b: SpellResource = book.get_spell(&"firebolt")
	assert_ne(fb_a, fb_b, "get_spell returns distinct cloned SpellResource instances")
	fb_a.base_damage = 999.0
	assert_approx(
		book.get_spell(&"firebolt").base_damage, 18.0, 0.001, "get_spell isolates catalogue"
	)
	var collision := _make_custom_spell(&"firebolt", &"fire")
	assert_false(
		book.register_spell(collision),
		"Fused spell cannot overwrite an existing base spell ID",
	)

	# Out-of-range and locked slot guards.
	assert_false(book.equip_spell_to_slot(0, &"storm_lance"), "Locked spell cannot be equipped")
	assert_false(book.equip_spell_to_slot(2, &"firebolt"), "Out-of-range slot 2 rejected")
	assert_false(book.equip_spell_to_slot(-1, &"firebolt"), "Negative slot -1 rejected")
	assert_false(book.can_cast_slot(-1), "can_cast_slot(-1) is false")
	assert_false(book.can_cast_slot(2), "can_cast_slot(2) is false")
	assert_false(book.try_start_cast(2).get("ok", true), "try_start_cast(2) fails cleanly")
	assert_approx(book.get_remaining_cooldown(2), 0.0, 0.001, "Invalid slot cooldown is 0.0")

	# Verify try_start_cast scales damage & cooldown and slot swap preserves spell cooldown.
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

	# Swapping firebolt from slot 0 -> slot 1 swaps cleanly without duplicating or clearing CD.
	assert_true(
		book.equip_spell_to_slot(1, &"firebolt"),
		"Equipping firebolt to slot 1 swaps with slot 0",
	)
	assert_eq(book.get_equipped_spell(1).id, &"firebolt", "Slot 1 now holds firebolt")
	assert_eq(book.get_equipped_spell(0).id, &"frost_shard", "Slot 0 received swapped frost_shard")
	assert_false(book.can_cast_slot(1), "Firebolt stays on cooldown after swapping to slot 1")
	assert_true(book.can_cast_slot(0), "Frost Shard remains ready in slot 0 after swap")
	assert_true(book.equip_spell_to_slot(0, &"firebolt"), "Swap firebolt back to slot 0")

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

	# Boundary cast_speed_multiplier clamping (0.0 -> 0.25x, NAN -> 1.0x, 10.0 -> 3.0x).
	var slow_stats := MageStats.new()
	slow_stats.cast_speed_multiplier = 0.0
	var slow_cast: Dictionary = book.try_start_cast(0, slow_stats)
	assert_approx(slow_cast.get("cooldown_sec", 0.0), 2.4, 0.001, "0.0 speed clamps to 0.25x")
	book.step_cooldowns(5.0)
	var nan_stats := MageStats.new()
	nan_stats.cast_speed_multiplier = NAN
	var nan_cast: Dictionary = book.try_start_cast(0, nan_stats)
	assert_approx(nan_cast.get("cooldown_sec", 0.0), 0.6, 0.001, "NAN speed defaults to 1.0x")
	book.step_cooldowns(5.0)
	var fast_stats := MageStats.new()
	fast_stats.cast_speed_multiplier = 10.0
	var fast_cast: Dictionary = book.try_start_cast(0, fast_stats)
	assert_approx(fast_cast.get("cooldown_sec", 0.0), 0.2, 0.001, "10.0 speed clamps to 3.0x")
	book.step_cooldowns(5.0)

	# Save hydration: deduplication, whitespace trim, non-string ignores & missing version fallback.
	assert_true(book.unlock_spell(&"storm_lance"), "Unlocking storm_lance succeeds")
	assert_true(book.equip_spell_to_slot(1, &"storm_lance"), "Equipping storm_lance in slot 1")
	assert_eq(book.get_equipped_spell(1).id, &"storm_lance", "Slot 1 now holds storm_lance")

	(
		book
		. apply_save_dictionary(
			{
				"version": 1,
				"unlocked_spell_ids": [" firebolt ", "arcane_nova", 123, null, {}, "fake_spell"],
				"equipped_spell_ids": ["arcane_nova", "arcane_nova", "storm_lance", "firebolt"],
			}
		)
	)
	assert_true(book.is_unlocked(&"arcane_nova"), "apply_save_dictionary unlocks arcane_nova")
	assert_false(book.is_unlocked(&"fake_spell"), "apply_save_dictionary ignores unknown IDs")
	assert_eq(
		book.get_equipped_spell(0).id,
		&"arcane_nova",
		"apply_save_dictionary equips arcane_nova in slot 0",
	)
	assert_eq(
		book.get_equipped_spell(1).id,
		&"firebolt",
		"apply_save_dictionary dedupes arcane_nova, skips locked storm_lance, equips firebolt",
	)

	book.apply_save_dictionary({})
	assert_eq(book.get_equipped_spell(0).id, &"firebolt", "Empty dict restores starter slot 0")
	assert_eq(book.get_equipped_spell(1).id, &"frost_shard", "Empty dict restores starter slot 1")

	book.apply_save_dictionary({"unlocked_spell_ids": ["storm_lance"]})
	assert_false(
		book.is_unlocked(&"storm_lance"),
		"Missing version key rejects payload and falls back to starters",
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

	var firebolt: SpellResource = _load_spell_tres(SPELL_TRES_PATHS[&"firebolt"])
	var storm: SpellResource = _load_spell_tres(SPELL_TRES_PATHS[&"storm_lance"])
	var nova: SpellResource = _load_spell_tres(SPELL_TRES_PATHS[&"arcane_nova"])

	# Off-tree step_projectile / step_burst and invalid delta guards produce zero errors.
	var off_proj: SpellProjectile = proj_scene.instantiate() as SpellProjectile
	off_proj.configure(firebolt, 1, 20.0, null)
	var off_pos: Vector2 = off_proj.position
	off_proj.step_projectile(0.0)
	off_proj.step_projectile(-0.1)
	off_proj.step_projectile(NAN)
	off_proj.step_projectile(INF)
	assert_eq(off_proj.position, off_pos, "Invalid delta step_projectile leaves position intact")
	off_proj.step_projectile(0.016)
	off_proj.free()

	var off_aoe: SpellAoeBurst = aoe_scene.instantiate() as SpellAoeBurst
	off_aoe.configure(nova, 20.0, null)
	off_aoe.step_burst(0.0)
	off_aoe.step_burst(-0.1)
	off_aoe.step_burst(NAN)
	off_aoe.step_burst(0.016)
	off_aoe.free()

	var arena := Node2D.new()
	tree.root.add_child(arena)
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	var feedback_tiers: Array[StringName] = []
	var on_fb := func(tier: StringName, _pos: Vector2) -> void: feedback_tiers.append(tier)
	if bus != null:
		Signal(bus, &"feedback_requested").connect(on_fb)

	# 1. Single-target projectile (Firebolt) moves right, ignores caster, damages & frees.
	var caster_body: DummyCombatTarget = _make_dummy_target(Vector2(0.0, 0.0))
	var t1: DummyCombatTarget = _make_dummy_target(Vector2(60.0, 0.0))
	arena.add_child(caster_body)
	arena.add_child(t1)
	var proj: SpellProjectile = proj_scene.instantiate() as SpellProjectile
	proj.configure(firebolt, 1, 28.0, caster_body)
	arena.add_child(proj)
	proj.position = Vector2(0.0, 0.0)

	await _step_physics_frames(tree, 15)
	assert_eq(caster_body.hit_count, 0, "Projectile never damages its own caster")
	assert_eq(t1.hit_count, 1, "Firebolt projectile hits target exactly once")
	assert_approx(t1.total_damage, 28.0, 0.001, "Firebolt applies 28.0 damage")
	assert_eq(t1.last_element, &"fire", "Firebolt delivers fire element")
	assert_true(t1.velocity.x > 0.0, "Firebolt applies rightward knockback velocity")
	assert_true(not is_instance_valid(proj), "Single-hit Firebolt projectile frees on impact")
	assert_true(
		feedback_tiers.has(JuiceHelpers.TIER_SMALL),
		"Firebolt impact emits TIER_SMALL feedback_requested",
	)

	# 2. Left-facing cast at close range (dx == 0) flips sprite & knocks target LEFT.
	var close_left: DummyCombatTarget = _make_dummy_target(Vector2(0.0, 60.0))
	arena.add_child(close_left)
	var left_proj: SpellProjectile = proj_scene.instantiate() as SpellProjectile
	left_proj.configure(firebolt, -1, 20.0, null)
	arena.add_child(left_proj)
	left_proj.position = Vector2(0.0, 60.0)
	var left_sprite: Sprite2D = left_proj.get_node("Sprite2D") as Sprite2D
	assert_true(left_sprite.flip_h, "Left-facing projectile flips Sprite2D horizontally")
	await _step_physics_frames(tree, 6)
	assert_eq(close_left.hit_count, 1, "Left-facing close-range projectile hits target once")
	assert_true(
		close_left.velocity.x < 0.0,
		"Left-facing close-range hit knocks target leftward instead of into caster",
	)

	# 3. Lifetime expiration frees projectile cleanly when no targets are hit.
	var miss_proj: SpellProjectile = proj_scene.instantiate() as SpellProjectile
	miss_proj.configure(firebolt, 1, 10.0, null)
	miss_proj.lifetime_sec = 0.08
	arena.add_child(miss_proj)
	miss_proj.position = Vector2(0.0, -200.0)
	await _step_physics_frames(tree, 12)
	assert_true(
		not is_instance_valid(miss_proj),
		"Projectile auto-frees cleanly after lifetime expires with no hit",
	)

	# 4. Piercing beam (Storm Lance) caps at 3 targets, leaves 4th untouched & frees.
	var t2: DummyCombatTarget = _make_dummy_target(Vector2(45.0, 140.0))
	var t3: DummyCombatTarget = _make_dummy_target(Vector2(105.0, 140.0))
	var t4: DummyCombatTarget = _make_dummy_target(Vector2(165.0, 140.0))
	var t5: DummyCombatTarget = _make_dummy_target(Vector2(240.0, 140.0))
	arena.add_child(t2)
	arena.add_child(t3)
	arena.add_child(t4)
	arena.add_child(t5)
	var beam: SpellProjectile = proj_scene.instantiate() as SpellProjectile
	beam.configure(storm, 1, 42.0, null)
	arena.add_child(beam)
	beam.position = Vector2(0.0, 140.0)

	await _step_physics_frames(tree, 25)
	assert_eq(t2.hit_count, 1, "Storm Lance hits target 1 once")
	assert_eq(t3.hit_count, 1, "Storm Lance hits target 2 once")
	assert_eq(t4.hit_count, 1, "Storm Lance hits target 3 once (pierce cap 3)")
	assert_eq(t5.hit_count, 0, "Storm Lance expires before hitting 4th target")
	assert_true(not is_instance_valid(beam), "Storm Lance frees after reaching pierce cap")
	assert_true(
		feedback_tiers.has(JuiceHelpers.TIER_MEDIUM),
		"Storm Lance emits TIER_MEDIUM feedback_requested",
	)

	# 5. Radial AoE Burst (Arcane Nova) hits wave targets once each & emits feedback once.
	feedback_tiers.clear()
	var aoe_t1: DummyCombatTarget = _make_dummy_target(Vector2(28.0, 280.0))
	var aoe_t2: DummyCombatTarget = _make_dummy_target(Vector2(-28.0, 280.0))
	arena.add_child(aoe_t1)
	arena.add_child(aoe_t2)
	var aoe: SpellAoeBurst = aoe_scene.instantiate() as SpellAoeBurst
	aoe.configure(nova, 38.0, null)
	arena.add_child(aoe)
	aoe.position = Vector2(0.0, 280.0)

	await _step_physics_frames(tree, 28)
	assert_eq(aoe_t1.hit_count, 1, "Arcane Nova damages right overlapping target once")
	assert_eq(aoe_t2.hit_count, 1, "Arcane Nova damages left overlapping target once")
	assert_approx(aoe_t1.total_damage, 38.0, 0.001, "Arcane Nova applies 38.0 damage")
	assert_true(aoe_t1.velocity.x > 0.0, "Arcane Nova pushes right target rightward")
	assert_true(aoe_t2.velocity.x < 0.0, "Arcane Nova pushes left target leftward")
	assert_eq(
		feedback_tiers.size(),
		1,
		"Arcane Nova wave emits TIER_MEDIUM feedback exactly once per burst",
	)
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
	var holder := DummyFacingHolder.new()
	holder.position = Vector2(100.0, 80.0)
	arena.add_child(holder)

	# Leave projectile_parent == null to verify default world-container detachment.
	var caster := SpellCaster.new()
	caster.handle_input_actions = true
	caster.enable_hit_stop = true
	holder.add_child(caster)
	tree.root.add_child(arena)
	await tree.process_frame

	var cast_events: Array[SpellResource] = []
	var on_cast := func(s: SpellResource) -> void: cast_events.append(s)
	Signal(bus, &"spell_cast").connect(on_cast)

	var stats := MageStats.new()
	stats.spell_power = 25.0
	stats.cast_speed_multiplier = 2.0
	Signal(bus, &"stats_recalculated").emit(stats)

	# Left-facing cast mirrors muzzle_offset and detaches from moving holder.
	holder.facing_direction = -1
	var left_node: Node2D = caster.cast_slot(0)
	assert_not_null(left_node, "Slot 0 spawns SpellProjectile cleanly")
	assert_eq(left_node.get_parent(), arena, "Default spawn container uses arena, not holder")
	assert_approx(
		left_node.global_position.x,
		100.0 - caster.muzzle_offset.x,
		0.01,
		"Left-facing cast mirrors muzzle_offset.x",
	)
	var before_y: float = left_node.global_position.y
	holder.position += Vector2(200.0, -150.0)
	assert_approx(
		left_node.global_position.y,
		before_y,
		0.01,
		"Moving holder does not shift in-flight projectile world Y",
	)
	assert_eq(cast_events.size(), 1, "cast_slot emits GameEvents.spell_cast")
	assert_eq(cast_events[0].id, &"firebolt", "Slot 0 casts firebolt")
	assert_true(caster.get_remaining_cooldown(0) > 0.0, "Slot 0 enters cooldown after cast")

	# Immediate duplicate cast blocked by cooldown.
	Signal(bus, &"spell_cast_requested").emit(0)
	assert_eq(cast_events.size(), 1, "Immediate duplicate slot 0 cast blocked by cooldown")

	# AoE cast & hit-stop recovery verification.
	holder.facing_direction = 1
	holder.position = Vector2(320.0, 200.0)
	assert_true(caster.unlock_spell(&"arcane_nova"), "Unlock arcane_nova on SpellCaster")
	assert_true(caster.equip_spell(1, &"arcane_nova"), "Equip arcane_nova in slot 1")
	var aoe_target: DummyCombatTarget = _make_dummy_target(Vector2(340.0, 200.0))
	arena.add_child(aoe_target)
	var aoe_node: Node2D = caster.cast_slot(1)
	assert_true(aoe_node is SpellAoeBurst, "Casting arcane_nova spawns SpellAoeBurst")
	await _step_physics_frames(tree, 6)
	await tree.create_timer(0.10, true, false, true).timeout
	assert_approx(Engine.time_scale, 1.0, 0.01, "Hit-stop recovers Engine.time_scale back to 1.0")

	# Input action cast path (`cast_spell_1`) after cooldown finishes.
	caster.spell_book.step_cooldowns(5.0)
	Input.action_press(&"cast_spell_1")
	await _step_physics_frames(tree, 2)
	Input.action_release(&"cast_spell_1")
	assert_eq(cast_events.size(), 3, "Input action cast_spell_1 triggers slot 0 cast")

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
