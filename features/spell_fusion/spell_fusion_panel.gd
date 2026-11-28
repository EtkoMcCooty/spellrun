class_name SpellFusionPanel
extends Control

## Landscape Spell Fusion Workshop UI for previewing, unlocking, and equipping fused spells.

signal fusion_completed(result_spell: SpellResource, new_balance: int)
signal fusion_rejected(reason: String)
signal equipped_spell_changed(slot_index: int, spell: SpellResource)

const MIN_EDGE_MARGIN: int = 24
const PREVIEW_COL_PATH: String = "SafeMargin/MainLayout/ContentColumns/PreviewCard/PreviewColumn/"
const RECIPES_COL_PATH: String = "SafeMargin/MainLayout/ContentColumns/RecipesColumn/"

var registry: FusionRegistry = null
var spell_book: SpellBook = null
var currency_balance: int = 0
var selected_spell_a: StringName = &""
var selected_spell_b: StringName = &""
var last_fused_spell_id: StringName = &""

var _is_embedded: bool = false
var _status_message: String = ""
var _bound_viewport: Viewport = null
var _recipe_bindings: Array[Dictionary] = []
var _button_tweens: Dictionary[int, Tween] = {}

@onready var safe_margin: MarginContainer = get_node("SafeMargin") as MarginContainer
@onready var header_card: Control = get_node_or_null("SafeMargin/MainLayout/HeaderCard") as Control
@onready var currency_label: Label = (
	get_node("SafeMargin/MainLayout/HeaderCard/HeaderRow/CurrencyBadge/CurrencyLabel") as Label
)
@onready var recipe_list_container: VBoxContainer = (
	get_node(RECIPES_COL_PATH + "RecipeScroll/RecipeListContainer") as VBoxContainer
)
@onready
var discovery_hint_label: Label = get_node_or_null(RECIPES_COL_PATH + "DiscoveryHintLabel") as Label
@onready var ingredients_label: Label = get_node(PREVIEW_COL_PATH + "IngredientsLabel") as Label
@onready var result_name_label: Label = get_node(PREVIEW_COL_PATH + "ResultNameLabel") as Label
@onready var result_stats_label: Label = get_node(PREVIEW_COL_PATH + "ResultStatsLabel") as Label
@onready var status_label: Label = get_node(PREVIEW_COL_PATH + "StatusLabel") as Label
@onready var fuse_button: Button = get_node(PREVIEW_COL_PATH + "FuseButton") as Button
@onready
var equip_slot0_button: Button = get_node(PREVIEW_COL_PATH + "EquipRow/EquipSlot0Button") as Button
@onready
var equip_slot1_button: Button = get_node(PREVIEW_COL_PATH + "EquipRow/EquipSlot1Button") as Button


func _ready() -> void:
	if is_instance_valid(header_card):
		header_card.visible = not _is_embedded
	_apply_safe_area_margins()
	_connect_viewport_resize()
	_connect_static_buttons()
	_refresh_ui()


func set_embedded_mode(embedded: bool) -> void:
	_is_embedded = embedded
	if is_instance_valid(header_card):
		header_card.visible = not embedded
	_apply_safe_area_margins()


func _exit_tree() -> void:
	_disconnect_viewport_resize()
	_disconnect_static_buttons()
	_clear_recipe_buttons()
	_cleanup_button_tweens()


func setup(p_registry: FusionRegistry, p_book: SpellBook, p_currency: int) -> void:
	registry = p_registry if p_registry != null else FusionRegistry.create_with_defaults()
	spell_book = p_book if p_book != null else SpellBook.create_with_defaults(true)
	registry.register_spells_into_book(spell_book)
	currency_balance = maxi(p_currency, 0)
	_status_message = ""
	_refresh_ui()


func set_currency_balance(p_currency: int) -> void:
	currency_balance = maxi(p_currency, 0)
	_refresh_preview()
	_refresh_currency_label()


func select_ingredients(spell_a: StringName, spell_b: StringName) -> void:
	selected_spell_a = spell_a
	selected_spell_b = spell_b
	_status_message = ""
	if registry != null:
		var recipe: FusionRecipe = registry.find_recipe(spell_a, spell_b)
		if recipe != null and recipe.result_spell != null:
			last_fused_spell_id = recipe.result_spell.id
	_refresh_preview()


func get_status_message() -> String:
	return _status_message


func attempt_fusion() -> Dictionary:
	if registry == null or spell_book == null:
		_status_message = "Fusion workshop is not initialised."
		_refresh_preview()
		fusion_rejected.emit(_status_message)
		return {"ok": false, "reason": _status_message, "new_balance": currency_balance}

	var outcome: Dictionary = registry.execute_fusion(
		selected_spell_a, selected_spell_b, spell_book, currency_balance
	)
	_status_message = String(outcome.get("reason", ""))
	if not bool(outcome.get("ok", false)):
		_refresh_preview()
		fusion_rejected.emit(_status_message)
		return outcome

	currency_balance = int(outcome.get("new_balance", currency_balance))
	var spent: int = int(outcome.get("currency_spent", 0))
	var fused_spell: SpellResource = outcome.get("result_spell") as SpellResource
	if fused_spell != null:
		last_fused_spell_id = fused_spell.id

	_emit_fusion_events(fused_spell, spent)
	_play_pop_feedback(fuse_button)
	_refresh_ui()
	fusion_completed.emit(fused_spell, currency_balance)
	return outcome


func equip_fused_spell(slot_index: int, spell_id: StringName = &"") -> bool:
	if spell_book == null:
		return false
	var target_id: StringName = spell_id if spell_id != &"" else last_fused_spell_id
	if target_id == &"":
		return false
	if not spell_book.equip_spell_to_slot(slot_index, target_id):
		return false
	var equipped: SpellResource = spell_book.get_equipped_spell(slot_index)
	_refresh_equip_buttons()
	equipped_spell_changed.emit(slot_index, equipped)
	_emit_spell_equipped_events(slot_index, equipped)
	return true


func apply_save_dictionary(profile_dict: Dictionary) -> void:
	var normalised: SaveProfile = SaveProfile.from_dictionary(profile_dict)
	var clean_dict: Dictionary = normalised.to_dictionary()
	if registry == null:
		registry = FusionRegistry.create_with_defaults()
	if spell_book == null:
		spell_book = SpellBook.create_with_defaults(false)
	registry.register_spells_into_book(spell_book)
	spell_book.apply_save_dictionary(clean_dict)
	currency_balance = normalised.currency
	_status_message = ""
	_refresh_ui()


func _emit_spell_equipped_events(slot_index: int, spell: SpellResource) -> void:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus == null:
		return
	if bus.has_signal(&"spell_equipped") and spell != null:
		Signal(bus, &"spell_equipped").emit(slot_index, spell.clone_deep())
	if bus.has_signal(&"save_requested"):
		Signal(bus, &"save_requested").emit()


func _emit_fusion_events(fused_spell: SpellResource, spent: int) -> void:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus == null:
		return
	if bus.has_signal(&"currency_changed"):
		Signal(bus, &"currency_changed").emit(currency_balance, -spent)
	if bus.has_signal(&"spell_fused") and fused_spell != null:
		Signal(bus, &"spell_fused").emit(fused_spell.clone_deep(), spent)
	if bus.has_signal(&"save_requested"):
		Signal(bus, &"save_requested").emit()


func _refresh_ui() -> void:
	_refresh_currency_label()
	_rebuild_recipe_list()
	_refresh_preview()


func _refresh_currency_label() -> void:
	if is_instance_valid(currency_label):
		currency_label.text = "Currency: %d" % currency_balance


func _is_recipe_visible(recipe: FusionRecipe) -> bool:
	if recipe == null or recipe.result_spell == null:
		return false
	if spell_book == null:
		return true
	if spell_book.is_unlocked(recipe.result_spell.id):
		return true
	return (
		spell_book.is_unlocked(recipe.ingredient_a) and spell_book.is_unlocked(recipe.ingredient_b)
	)


func _rebuild_recipe_list() -> void:
	_clear_recipe_buttons()
	if not is_instance_valid(recipe_list_container) or registry == null:
		return
	var visible_recipes: Array[FusionRecipe] = []
	var hidden_count: int = 0
	var selected_still_visible: bool = false
	for recipe: FusionRecipe in registry.get_all_recipes():
		if recipe == null or recipe.result_spell == null:
			continue
		if not _is_recipe_visible(recipe):
			hidden_count += 1
			continue
		visible_recipes.append(recipe)
		if recipe.matches(selected_spell_a, selected_spell_b):
			selected_still_visible = true

	if not selected_still_visible:
		if visible_recipes.is_empty():
			selected_spell_a = &""
			selected_spell_b = &""
			last_fused_spell_id = &""
		else:
			var first_recipe: FusionRecipe = visible_recipes[0]
			selected_spell_a = first_recipe.ingredient_a
			selected_spell_b = first_recipe.ingredient_b
			last_fused_spell_id = first_recipe.result_spell.id

	for recipe: FusionRecipe in visible_recipes:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(48.0, 48.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if recipe.matches(selected_spell_a, selected_spell_b):
			btn.theme_type_variation = &"TabButtonActive"
		var unlocked_mark: String = ""
		if spell_book != null and spell_book.is_unlocked(recipe.result_spell.id):
			unlocked_mark = "  •  Unlocked"
		btn.text = (
			"%s (%d)%s"
			% [
				recipe.result_spell.display_name,
				recipe.currency_cost,
				unlocked_mark,
			]
		)
		var cb: Callable = _on_recipe_button_pressed.bind(recipe.ingredient_a, recipe.ingredient_b)
		btn.pressed.connect(cb)
		recipe_list_container.add_child(btn)
		_recipe_bindings.append({"button": btn, "callable": cb})

	if is_instance_valid(discovery_hint_label):
		discovery_hint_label.visible = hidden_count > 0
		if hidden_count > 0:
			discovery_hint_label.text = (
				"Clear Stage 1 & Stage 2 to discover %d more recipe(s)." % hidden_count
			)


func _clear_recipe_buttons() -> void:
	for entry: Dictionary in _recipe_bindings:
		var btn: Button = entry.get("button") as Button
		var cb: Callable = entry.get("callable", Callable())
		if is_instance_valid(btn):
			if cb.is_valid() and btn.pressed.is_connected(cb):
				btn.pressed.disconnect(cb)
			btn.queue_free()
	_recipe_bindings.clear()


func _refresh_preview() -> void:
	if is_instance_valid(ingredients_label):
		if selected_spell_a == &"" or selected_spell_b == &"":
			ingredients_label.text = "Ingredients: Select a fusion recipe"
		else:
			ingredients_label.text = (
				"Ingredients: %s + %s"
				% [
					_spell_name(selected_spell_a),
					_spell_name(selected_spell_b),
				]
			)

	if registry == null or spell_book == null:
		_set_empty_preview()
		return

	var check: Dictionary = registry.can_fuse(
		selected_spell_a, selected_spell_b, spell_book, currency_balance
	)
	var recipe: FusionRecipe = check.get("recipe") as FusionRecipe
	if recipe == null or recipe.result_spell == null:
		_set_empty_preview()
	else:
		var res_spell: SpellResource = recipe.result_spell
		if is_instance_valid(result_name_label):
			result_name_label.text = (
				"%s (%s)" % [res_spell.display_name, String(res_spell.element).capitalize()]
			)
		if is_instance_valid(result_stats_label):
			result_stats_label.text = (
				"Dmg: %.0f | CD: %.2fs | %s | Cost: %d"
				% [
					res_spell.base_damage,
					res_spell.cooldown_sec,
					String(res_spell.delivery_type).to_upper(),
					recipe.currency_cost,
				]
			)

	if is_instance_valid(status_label):
		var display_msg: String = (
			_status_message if not _status_message.is_empty() else String(check.get("reason", ""))
		)
		status_label.text = display_msg

	if is_instance_valid(fuse_button):
		fuse_button.disabled = not bool(check.get("ok", false))
	_refresh_equip_buttons()


func _set_empty_preview() -> void:
	if is_instance_valid(result_name_label):
		result_name_label.text = "No Recipe Selected"
	if is_instance_valid(result_stats_label):
		result_stats_label.text = "Select two compatible spells to preview stats and cost."
	if is_instance_valid(status_label):
		status_label.text = _status_message
	if is_instance_valid(fuse_button):
		fuse_button.disabled = true
	_refresh_equip_buttons()


func _refresh_equip_buttons() -> void:
	var can_equip: bool = (
		spell_book != null
		and last_fused_spell_id != &""
		and spell_book.is_unlocked(last_fused_spell_id)
	)
	if is_instance_valid(equip_slot0_button):
		equip_slot0_button.disabled = not can_equip
	if is_instance_valid(equip_slot1_button):
		equip_slot1_button.disabled = not can_equip


func _spell_name(spell_id: StringName) -> String:
	if spell_book != null:
		var found: SpellResource = spell_book.get_spell(spell_id)
		if found != null:
			return found.display_name
	return String(spell_id).capitalize()


func _on_recipe_button_pressed(spell_a: StringName, spell_b: StringName) -> void:
	select_ingredients(spell_a, spell_b)
	_rebuild_recipe_list()


func _on_fuse_pressed() -> void:
	attempt_fusion()


func _on_equip_slot0_pressed() -> void:
	equip_fused_spell(0)


func _on_equip_slot1_pressed() -> void:
	equip_fused_spell(1)


func _connect_static_buttons() -> void:
	if is_instance_valid(fuse_button) and not fuse_button.pressed.is_connected(_on_fuse_pressed):
		fuse_button.pressed.connect(_on_fuse_pressed)
	if (
		is_instance_valid(equip_slot0_button)
		and not equip_slot0_button.pressed.is_connected(_on_equip_slot0_pressed)
	):
		equip_slot0_button.pressed.connect(_on_equip_slot0_pressed)
	if (
		is_instance_valid(equip_slot1_button)
		and not equip_slot1_button.pressed.is_connected(_on_equip_slot1_pressed)
	):
		equip_slot1_button.pressed.connect(_on_equip_slot1_pressed)


func _disconnect_static_buttons() -> void:
	if is_instance_valid(fuse_button) and fuse_button.pressed.is_connected(_on_fuse_pressed):
		fuse_button.pressed.disconnect(_on_fuse_pressed)
	if (
		is_instance_valid(equip_slot0_button)
		and equip_slot0_button.pressed.is_connected(_on_equip_slot0_pressed)
	):
		equip_slot0_button.pressed.disconnect(_on_equip_slot0_pressed)
	if (
		is_instance_valid(equip_slot1_button)
		and equip_slot1_button.pressed.is_connected(_on_equip_slot1_pressed)
	):
		equip_slot1_button.pressed.disconnect(_on_equip_slot1_pressed)


func _play_pop_feedback(target: Control) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	var btn_id: int = target.get_instance_id()
	var prev_tw: Tween = _button_tweens.get(btn_id, null)
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
	target.offset_transform_enabled = true
	target.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	target.offset_transform_scale = Vector2(1.08, 0.92)
	var tween: Tween = target.create_tween()
	tween.set_ignore_time_scale(true)
	(
		tween
		. tween_property(target, "offset_transform_scale", Vector2.ONE, 0.12)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	tween.finished.connect(func() -> void: _button_tweens.erase(btn_id), CONNECT_ONE_SHOT)
	_button_tweens[btn_id] = tween


func _cleanup_button_tweens() -> void:
	for btn_id: int in _button_tweens:
		var tw: Tween = _button_tweens[btn_id]
		if tw != null and tw.is_valid():
			tw.kill()
		if is_instance_id_valid(btn_id):
			var obj: Object = instance_from_id(btn_id)
			if obj is Control and is_instance_valid(obj):
				(obj as Control).offset_transform_scale = Vector2.ONE
	_button_tweens.clear()


func _apply_safe_area_margins() -> void:
	if _is_embedded and is_instance_valid(safe_margin):
		SafeAreaHelpers.set_margins(safe_margin, MIN_EDGE_MARGIN, 4, MIN_EDGE_MARGIN, 4)
		return
	SafeAreaHelpers.sync_from_display(safe_margin, self, MIN_EDGE_MARGIN, true)


func _connect_viewport_resize() -> void:
	_bound_viewport = get_viewport()
	if (
		is_instance_valid(_bound_viewport)
		and not _bound_viewport.size_changed.is_connected(_apply_safe_area_margins)
	):
		_bound_viewport.size_changed.connect(_apply_safe_area_margins)


func _disconnect_viewport_resize() -> void:
	if (
		is_instance_valid(_bound_viewport)
		and _bound_viewport.size_changed.is_connected(_apply_safe_area_margins)
	):
		_bound_viewport.size_changed.disconnect(_apply_safe_area_margins)
	_bound_viewport = null
