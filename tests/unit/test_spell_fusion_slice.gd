extends TestSuite

const FUSION_RECIPE_SCRIPT_PATH: String = "res://features/spell_fusion/fusion_recipe.gd"
const FUSION_REGISTRY_SCRIPT_PATH: String = "res://features/spell_fusion/fusion_registry.gd"
const FUSION_PANEL_SCENE_PATH: String = "res://features/spell_fusion/spell_fusion_panel.tscn"


func _load_script(path: String) -> GDScript:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as GDScript


func _create_custom_recipe(
	ing_a: StringName,
	ing_b: StringName,
	res_id: StringName,
	cost: int,
	is_fused_flag: bool = true,
) -> Resource:
	var recipe_script: GDScript = _load_script(FUSION_RECIPE_SCRIPT_PATH)
	if recipe_script == null:
		return null
	var result := SpellResource.new()
	result.id = res_id
	result.display_name = String(res_id).capitalize()
	result.element = &"arcane"
	result.base_damage = 36.0
	result.cooldown_sec = 1.0
	result.delivery_type = SpellResource.DELIVERY_AOE
	result.is_fused = is_fused_flag

	var recipe: Resource = recipe_script.new()
	recipe.set("ingredient_a", ing_a)
	recipe.set("ingredient_b", ing_b)
	recipe.set("result_spell", result)
	recipe.set("currency_cost", cost)
	return recipe


func test_fusion_recipe_contract_validation() -> bool:
	var recipe_script: GDScript = _load_script(FUSION_RECIPE_SCRIPT_PATH)
	assert_not_null(recipe_script, "FusionRecipe script must exist")
	if recipe_script == null:
		return true

	var valid_recipe: Resource = _create_custom_recipe(
		&"firebolt", &"frost_shard", &"steam_burst", 50, true
	)
	assert_true(bool(valid_recipe.call("is_valid")), "Valid FusionRecipe should pass is_valid()")
	assert_true(
		bool(valid_recipe.call("matches", &"firebolt", &"frost_shard")),
		"Recipe should match (a, b)",
	)
	assert_true(
		bool(valid_recipe.call("matches", &"frost_shard", &"firebolt")),
		"Recipe should match (b, a) order-independently",
	)
	assert_false(
		bool(valid_recipe.call("matches", &"firebolt", &"arcane_nova")),
		"Recipe should not match unrelated pair",
	)

	var same_ing: Resource = _create_custom_recipe(
		&"firebolt", &"firebolt", &"steam_burst", 50, true
	)
	assert_false(
		bool(same_ing.call("is_valid")), "Identical ingredients must fail FusionRecipe.is_valid()"
	)

	var neg_cost: Resource = _create_custom_recipe(
		&"firebolt", &"frost_shard", &"steam_burst", -10, true
	)
	assert_false(
		bool(neg_cost.call("is_valid")), "Negative currency cost must fail FusionRecipe.is_valid()"
	)

	var non_fused_result: Resource = _create_custom_recipe(
		&"firebolt", &"frost_shard", &"steam_burst", 50, false
	)
	assert_false(
		bool(non_fused_result.call("is_valid")),
		"Result spell with is_fused == false must fail FusionRecipe.is_valid()",
	)
	return true


func test_fusion_registry_defaults_and_lookup() -> bool:
	var registry_script: GDScript = _load_script(FUSION_REGISTRY_SCRIPT_PATH)
	assert_not_null(registry_script, "FusionRegistry script must exist")
	if registry_script == null:
		return true

	var registry: RefCounted = registry_script.call("create_with_defaults") as RefCounted
	assert_not_null(registry, "create_with_defaults() should return a FusionRegistry")
	if registry == null:
		return true

	var all_recipes: Array = registry.call("get_all_recipes") as Array
	assert_true(all_recipes.size() >= 3, "Default registry should contain at least 3 recipes")

	var forward: Resource = registry.call("find_recipe", &"firebolt", &"frost_shard") as Resource
	var reversed_pair: Resource = (
		registry.call("find_recipe", &"frost_shard", &"firebolt") as Resource
	)
	assert_not_null(forward, "Forward pair lookup should find Steam Burst recipe")
	assert_not_null(reversed_pair, "Reversed pair lookup should find Steam Burst recipe")
	if forward != null and reversed_pair != null:
		var fwd_spell: SpellResource = forward.get("result_spell") as SpellResource
		var rev_spell: SpellResource = reversed_pair.get("result_spell") as SpellResource
		assert_eq(fwd_spell.id, &"steam_burst", "Expected steam_burst result spell")
		assert_eq(rev_spell.id, fwd_spell.id, "Order-independent lookup must return same result")

	var missing: Resource = registry.call("find_recipe", &"firebolt", &"firebolt") as Resource
	assert_null(missing, "Identical pair lookup must return null")
	return true


func test_fusion_validation_and_atomic_execution() -> bool:
	var registry_script: GDScript = _load_script(FUSION_REGISTRY_SCRIPT_PATH)
	assert_not_null(registry_script, "FusionRegistry script must exist")
	if registry_script == null:
		return true

	var registry: RefCounted = registry_script.call("create_with_defaults") as RefCounted
	var book := SpellBook.create_with_defaults(true)

	# Insufficient currency must fail atomically
	var low_check: Dictionary = registry.call("can_fuse", &"firebolt", &"frost_shard", book, 20)
	assert_false(bool(low_check.get("ok", true)), "can_fuse must fail when currency is too low")

	var low_exec: Dictionary = registry.call(
		"execute_fusion", &"firebolt", &"frost_shard", book, 20
	)
	assert_false(
		bool(low_exec.get("ok", true)), "execute_fusion must fail when currency is too low"
	)
	assert_eq(int(low_exec.get("new_balance", -1)), 20, "Balance must remain unchanged on failure")
	assert_false(book.is_unlocked(&"steam_burst"), "Fused spell must remain locked on failure")

	# Locked ingredient must fail atomically
	var locked_exec: Dictionary = registry.call(
		"execute_fusion", &"firebolt", &"storm_lance", book, 500
	)
	assert_false(
		bool(locked_exec.get("ok", true)),
		"execute_fusion must fail when an ingredient is locked",
	)

	# Valid fusion with reversed order succeeds atomically
	var ok_exec: Dictionary = registry.call("execute_fusion", &"frost_shard", &"firebolt", book, 60)
	assert_true(bool(ok_exec.get("ok", false)), "execute_fusion should succeed with valid state")
	assert_eq(int(ok_exec.get("currency_spent", -1)), 50, "Expected 50 currency spent")
	assert_eq(int(ok_exec.get("new_balance", -1)), 10, "Expected 10 remaining balance")
	assert_true(book.is_unlocked(&"steam_burst"), "steam_burst should be unlocked in SpellBook")

	# Duplicate fusion must be blocked
	var dup_exec: Dictionary = registry.call(
		"execute_fusion", &"firebolt", &"frost_shard", book, 100
	)
	assert_false(
		bool(dup_exec.get("ok", true)),
		"execute_fusion must block duplicate fusion of already unlocked spell",
	)
	assert_eq(int(dup_exec.get("new_balance", -1)), 100, "Duplicate fusion must not spend currency")
	return true


func test_fused_spell_can_be_equipped_and_persisted() -> bool:
	var registry_script: GDScript = _load_script(FUSION_REGISTRY_SCRIPT_PATH)
	assert_not_null(registry_script, "FusionRegistry script must exist")
	if registry_script == null:
		return true

	var registry: RefCounted = registry_script.call("create_with_defaults") as RefCounted
	var book := SpellBook.create_with_defaults(true)
	var exec_res: Dictionary = registry.call(
		"execute_fusion", &"firebolt", &"frost_shard", book, 100
	)
	assert_true(bool(exec_res.get("ok", false)), "Fusion should succeed before equip check")

	assert_true(
		book.equip_spell_to_slot(0, &"steam_burst"),
		"Unlocked fused spell should be equippable in slot 0",
	)
	var equipped: SpellResource = book.get_equipped_spell(0)
	assert_not_null(equipped, "Equipped slot 0 should return fused SpellResource")
	if equipped != null:
		assert_eq(equipped.id, &"steam_burst", "Slot 0 should hold steam_burst")
		assert_true(equipped.is_fused, "Equipped spell should have is_fused == true")

	# Simulate save/reload restoration into a fresh SpellBook
	var unlocked_strs: Array[String] = []
	for sid: StringName in book.get_unlocked_ids():
		unlocked_strs.append(String(sid))
	var save_dict: Dictionary = {
		"version": 1,
		"currency": 50,
		"unlocked_spell_ids": unlocked_strs,
		"equipped_spell_ids": ["steam_burst", "frost_shard"],
	}
	var reloaded_book := SpellBook.create_with_defaults(false)
	registry.call("register_spells_into_book", reloaded_book)
	reloaded_book.apply_save_dictionary(save_dict)
	assert_true(
		reloaded_book.is_unlocked(&"steam_burst"),
		"Reloaded SpellBook should retain unlocked fused spell",
	)
	var reloaded_slot_0: SpellResource = reloaded_book.get_equipped_spell(0)
	assert_not_null(reloaded_slot_0, "Reloaded slot 0 should not be null")
	if reloaded_slot_0 != null:
		assert_eq(reloaded_slot_0.id, &"steam_burst", "Reloaded slot 0 should be steam_burst")
	return true


func test_spell_fusion_panel_ui_flow_and_signals() -> bool:
	assert_true(
		ResourceLoader.exists(FUSION_PANEL_SCENE_PATH),
		"spell_fusion_panel.tscn must exist",
	)
	if not ResourceLoader.exists(FUSION_PANEL_SCENE_PATH):
		return true

	var registry_script: GDScript = _load_script(FUSION_REGISTRY_SCRIPT_PATH)
	assert_not_null(registry_script, "FusionRegistry script must exist")
	if registry_script == null:
		return true

	var packed: PackedScene = load(FUSION_PANEL_SCENE_PATH) as PackedScene
	assert_not_null(packed, "Should load SpellFusionPanel PackedScene")
	if packed == null:
		return true

	var panel: Control = packed.instantiate() as Control
	assert_not_null(panel, "SpellFusionPanel root must be Control")
	if panel == null:
		return true

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(panel)
	await tree.process_frame

	var registry: RefCounted = registry_script.call("create_with_defaults") as RefCounted
	var book := SpellBook.create_with_defaults(true)
	panel.call("setup", registry, book, 60)

	var bus: Node = tree.root.get_node_or_null("GameEvents")
	var captured: Dictionary = {"currency_calls": 0, "last_balance": -1, "fused_calls": 0}
	var on_currency := func(new_bal: int, _delta: int) -> void:
		captured["currency_calls"] = int(captured["currency_calls"]) + 1
		captured["last_balance"] = new_bal
	var on_fused := func(_spell: SpellResource, _spent: int) -> void:
		captured["fused_calls"] = int(captured["fused_calls"]) + 1
	if bus != null:
		Signal(bus, &"currency_changed").connect(on_currency)
		Signal(bus, &"spell_fused").connect(on_fused)

	panel.call("select_ingredients", &"frost_shard", &"firebolt")
	var result: Dictionary = panel.call("attempt_fusion") as Dictionary
	assert_true(bool(result.get("ok", false)), "Panel attempt_fusion should succeed")
	assert_eq(int(panel.get("currency_balance")), 10, "Panel balance should update to 10")
	assert_eq(int(captured["currency_calls"]), 1, "GameEvents.currency_changed should emit once")
	assert_eq(int(captured["last_balance"]), 10, "GameEvents.currency_changed balance should be 10")
	assert_eq(int(captured["fused_calls"]), 1, "GameEvents.spell_fused should emit once")

	var equipped_ok: bool = bool(panel.call("equip_fused_spell", 1, &"steam_burst"))
	assert_true(equipped_ok, "Panel equip_fused_spell should equip steam_burst into slot 1")
	var slot_1_spell: SpellResource = book.get_equipped_spell(1)
	assert_not_null(slot_1_spell, "Slot 1 should hold equipped fused spell")
	if slot_1_spell != null:
		assert_eq(slot_1_spell.id, &"steam_burst", "Slot 1 should be steam_burst")

	# Subsequent attempt must fail cleanly
	var second_attempt: Dictionary = panel.call("attempt_fusion") as Dictionary
	assert_false(
		bool(second_attempt.get("ok", true)),
		"Second fusion attempt for already unlocked spell must fail",
	)
	assert_false(
		String(panel.call("get_status_message")).is_empty(),
		"Status message must explain why fusion was blocked",
	)

	if bus != null:
		if Signal(bus, &"currency_changed").is_connected(on_currency):
			Signal(bus, &"currency_changed").disconnect(on_currency)
		if Signal(bus, &"spell_fused").is_connected(on_fused):
			Signal(bus, &"spell_fused").disconnect(on_fused)

	panel.queue_free()
	await tree.process_frame
	return true
