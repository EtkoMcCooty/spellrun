class_name HubScreen
extends Control

## Landscape Sanctuary Hub hosting stage selection, gear loadout, spell loadout, and fusion.

signal update_prompt_dismissed
signal manual_update_check_requested

const MIN_EDGE_MARGIN: int = 24
const HEADER_ROW_PATH: String = "SafeMargin/MainLayout/HeaderCard/HeaderRow/"
const BODY_PATH: String = "SafeMargin/MainLayout/BodyStack/"
const STAGES_PANEL_PATH: String = BODY_PATH + "StagesPanel/"

var _last_profile: Dictionary = {}
var _has_initial_profile: bool = false
var _bound_viewport: Viewport = null
var _button_tweens: Dictionary[int, Tween] = {}

@onready var safe_margin: MarginContainer = get_node("SafeMargin") as MarginContainer
@onready
var currency_label: Label = get_node(HEADER_ROW_PATH + "CurrencyBadge/CurrencyLabel") as Label
@onready
var stages_tab_button: Button = get_node(HEADER_ROW_PATH + "NavTabs/StagesTabButton") as Button
@onready var gear_tab_button: Button = get_node(HEADER_ROW_PATH + "NavTabs/GearTabButton") as Button
@onready
var spells_tab_button: Button = get_node(HEADER_ROW_PATH + "NavTabs/SpellsTabButton") as Button
@onready
var fusion_tab_button: Button = get_node(HEADER_ROW_PATH + "NavTabs/FusionTabButton") as Button
@onready var updates_button: Button = get_node_or_null(HEADER_ROW_PATH + "UpdatesButton") as Button
@onready var stages_panel: Control = get_node(BODY_PATH + "StagesPanel") as Control
@onready var stage_1_button: Button = (
	get_node(STAGES_PANEL_PATH + "StagesCard/StagesColumn/Stage1Button") as Button
)
@onready var stage_2_button: Button = (
	get_node(STAGES_PANEL_PATH + "StagesCard/StagesColumn/Stage2Button") as Button
)
@onready var summary_label: Label = (
	get_node(STAGES_PANEL_PATH + "SummaryCard/SummaryColumn/SummaryLabel") as Label
)
@onready var gear_panel: GearInventoryPanel = (
	get_node(BODY_PATH + "GearInventoryPanel") as GearInventoryPanel
)
@onready
var spells_panel: SpellLoadoutPanel = get_node(BODY_PATH + "SpellLoadoutPanel") as SpellLoadoutPanel
@onready
var fusion_panel: SpellFusionPanel = get_node(BODY_PATH + "SpellFusionPanel") as SpellFusionPanel
@onready
var update_dialog: UpdatePromptDialog = get_node_or_null("UpdatePromptDialog") as UpdatePromptDialog


func _ready() -> void:
	_connect_controls()
	_connect_events()
	_sync_display_safe_area()
	if is_instance_valid(gear_panel):
		gear_panel.set_embedded_mode(true)
	if is_instance_valid(spells_panel):
		spells_panel.set_embedded_mode(true)
	if is_instance_valid(fusion_panel):
		fusion_panel.set_embedded_mode(true)
	show_tab(&"stages")
	if not _has_initial_profile:
		hydrate_from_profile(SaveProfile.create_starter().to_dictionary())
	else:
		hydrate_from_profile(_last_profile)


func _exit_tree() -> void:
	_disconnect_controls()
	_disconnect_events()
	_cleanup_button_tweens()


func hydrate_from_profile(profile_dict: Dictionary) -> void:
	var normalised: SaveProfile = SaveProfile.from_dictionary(profile_dict)
	_last_profile = normalised.to_dictionary()
	_has_initial_profile = true
	if not is_node_ready():
		return

	if is_instance_valid(gear_panel):
		gear_panel.apply_save_dictionary(_last_profile)

	if is_instance_valid(spells_panel):
		spells_panel.apply_save_dictionary(_last_profile)

	if is_instance_valid(fusion_panel):
		fusion_panel.apply_save_dictionary(_last_profile)

	_refresh_header_and_stages()


func show_tab(tab_name: StringName) -> void:
	if not is_node_ready():
		return
	var show_stages: bool = tab_name == &"stages"
	var show_gear: bool = tab_name == &"gear"
	var show_spells: bool = tab_name == &"spells"
	var show_fusion: bool = tab_name == &"fusion"
	_update_tab_visual_states(tab_name)
	if is_instance_valid(stages_panel):
		stages_panel.visible = show_stages
	if is_instance_valid(gear_panel):
		gear_panel.visible = show_gear
		if show_gear:
			gear_panel.refresh_ui()
	if is_instance_valid(spells_panel):
		spells_panel.visible = show_spells
		if show_spells:
			spells_panel.refresh_ui()
	if is_instance_valid(fusion_panel):
		fusion_panel.visible = show_fusion
	if show_stages:
		_refresh_header_and_stages()


func apply_safe_area_margins(
	viewport_size: Vector2i, safe_rect: Rect2i, window_size: Vector2i = Vector2i.ZERO
) -> void:
	var container: MarginContainer = (
		safe_margin if is_instance_valid(safe_margin) else get_node_or_null("SafeMargin")
		as MarginContainer
	)
	SafeAreaHelpers.apply_to_margin_container(
		container, MIN_EDGE_MARGIN, viewport_size, safe_rect, window_size
	)


func show_update_prompt(update_info: Dictionary) -> bool:
	if not is_instance_valid(update_dialog):
		return false
	return update_dialog.show_update(update_info)


func show_update_checking() -> void:
	if is_instance_valid(update_dialog):
		update_dialog.show_checking()


func show_update_up_to_date(current_ver: String) -> void:
	if is_instance_valid(update_dialog):
		update_dialog.show_up_to_date(current_ver)


func show_update_error(message: String = "") -> void:
	if is_instance_valid(update_dialog):
		update_dialog.show_check_error(message)


func dismiss_update_prompt() -> void:
	if is_instance_valid(update_dialog):
		update_dialog.dismiss()


func _refresh_header_and_stages() -> void:
	var currency: int = maxi(int(_last_profile.get("currency", 0)), 0)
	if is_instance_valid(currency_label):
		currency_label.text = "Currency: %d" % currency

	var unlocked_stage: int = maxi(int(_last_profile.get("highest_unlocked_stage", 1)), 1)
	if is_instance_valid(stage_1_button):
		stage_1_button.disabled = false
		stage_1_button.text = "Stage 1 — Mossbound Ruins"
	if is_instance_valid(stage_2_button):
		var stage_2_open: bool = unlocked_stage >= 2
		stage_2_button.disabled = not stage_2_open
		stage_2_button.text = (
			"Stage 2 — Obsidian Spire"
			if stage_2_open
			else "Stage 2 — Obsidian Spire (Clear Stage 1)"
		)

	if is_instance_valid(summary_label):
		var stats: MageStats = _compute_current_stats()
		var spell_names: Array[String] = _get_equipped_spell_names()
		var spells_text: String = ", ".join(spell_names) if not spell_names.is_empty() else "None"
		var lines: PackedStringArray = [
			"Health: %d" % stats.max_health,
			"Spell Power: %.1f" % stats.spell_power,
			"Defence: %.1f" % stats.defence,
			"Cast Speed: %.2fx" % stats.cast_speed_multiplier,
			"Active Spells: %s" % spells_text,
			"Highest Stage: %d" % unlocked_stage,
		]
		summary_label.text = "\n".join(lines)


func _compute_current_stats() -> MageStats:
	if is_instance_valid(gear_panel) and gear_panel.inventory != null:
		return gear_panel.inventory.get_current_stats()
	var inv: GearInventory = GearInventory.create_with_defaults(false)
	inv.apply_save_dictionary(_last_profile)
	return inv.get_current_stats()


func _get_equipped_spell_names() -> Array[String]:
	var names: Array[String] = []
	var active_book: SpellBook = null
	if is_instance_valid(spells_panel) and spells_panel.spell_book != null:
		active_book = spells_panel.spell_book
	elif is_instance_valid(fusion_panel) and fusion_panel.spell_book != null:
		active_book = fusion_panel.spell_book
	if active_book != null:
		for slot_idx: int in range(SpellResource.MAX_ACTIVE_SLOTS):
			var sp: SpellResource = active_book.get_equipped_spell(slot_idx)
			if sp != null:
				names.append(sp.display_name)
		return names
	var raw_ids: Variant = _last_profile.get("equipped_spell_ids", [])
	if raw_ids is Array:
		for entry: Variant in raw_ids as Array:
			names.append(String(entry))
	return names


func _sync_display_safe_area() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size := Vector2i(vp.get_visible_rect().size)
	if not (get_parent() is Control) and vp_size.x > 0 and vp_size.y > 0:
		anchor_left = 0.0
		anchor_top = 0.0
		anchor_right = 0.0
		anchor_bottom = 0.0
		position = Vector2.ZERO
		size = Vector2(vp_size)
	var container: MarginContainer = (
		safe_margin if is_instance_valid(safe_margin) else get_node_or_null("SafeMargin")
		as MarginContainer
	)
	SafeAreaHelpers.sync_from_display(container, self, MIN_EDGE_MARGIN, false)


func _control_bindings() -> Array[Array]:
	var bindings: Array[Array] = []
	if is_instance_valid(stages_tab_button):
		bindings.append([stages_tab_button.pressed, show_tab.bind(&"stages")])
	if is_instance_valid(gear_tab_button):
		bindings.append([gear_tab_button.pressed, show_tab.bind(&"gear")])
	if is_instance_valid(spells_tab_button):
		bindings.append([spells_tab_button.pressed, show_tab.bind(&"spells")])
	if is_instance_valid(fusion_tab_button):
		bindings.append([fusion_tab_button.pressed, show_tab.bind(&"fusion")])
	if is_instance_valid(stage_1_button):
		bindings.append([stage_1_button.pressed, _on_stage_pressed.bind(1)])
	if is_instance_valid(stage_2_button):
		bindings.append([stage_2_button.pressed, _on_stage_pressed.bind(2)])
	if is_instance_valid(updates_button):
		bindings.append([updates_button.pressed, _on_updates_button_pressed])
	if is_instance_valid(update_dialog):
		bindings.append([update_dialog.dismissed, _on_update_dialog_closed])
		bindings.append([update_dialog.update_requested, _on_update_dialog_url_opened])
		bindings.append([update_dialog.install_launched, _on_update_dialog_install_launched])
		bindings.append([update_dialog.manual_check_requested, _on_dialog_manual_check_requested])
	return bindings


func _connect_controls() -> void:
	for binding: Array in _control_bindings():
		var sig: Signal = binding[0]
		var cb: Callable = binding[1]
		if not sig.is_connected(cb):
			sig.connect(cb)
	var vp: Viewport = get_viewport()
	if vp != null:
		_bound_viewport = vp
		if not vp.size_changed.is_connected(_sync_display_safe_area):
			vp.size_changed.connect(_sync_display_safe_area)


func _disconnect_controls() -> void:
	for binding: Array in _control_bindings():
		var sig: Signal = binding[0]
		var cb: Callable = binding[1]
		if sig.is_connected(cb):
			sig.disconnect(cb)
	var vp: Viewport = _bound_viewport if is_instance_valid(_bound_viewport) else get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_display_safe_area):
		vp.size_changed.disconnect(_sync_display_safe_area)
	_bound_viewport = null


func _connect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	var pairs: Array[Array] = [
		[&"save_loaded", _on_save_loaded],
		[&"currency_changed", _on_currency_changed],
		[&"gear_equipped", _on_gear_equipped],
		[&"spell_fused", _on_spell_fused],
		[&"spell_equipped", _on_spell_equipped],
		[&"stage_completed", _on_stage_completed],
	]
	for pair: Array in pairs:
		var sig_name: StringName = pair[0] as StringName
		var cb: Callable = pair[1] as Callable
		if bus.has_signal(sig_name):
			var sig := Signal(bus, sig_name)
			if not sig.is_connected(cb):
				sig.connect(cb)


func _disconnect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	var pairs: Array[Array] = [
		[&"save_loaded", _on_save_loaded],
		[&"currency_changed", _on_currency_changed],
		[&"gear_equipped", _on_gear_equipped],
		[&"spell_fused", _on_spell_fused],
		[&"spell_equipped", _on_spell_equipped],
		[&"stage_completed", _on_stage_completed],
	]
	for pair: Array in pairs:
		var sig_name: StringName = pair[0] as StringName
		var cb: Callable = pair[1] as Callable
		if bus.has_signal(sig_name):
			var sig := Signal(bus, sig_name)
			if sig.is_connected(cb):
				sig.disconnect(cb)


func _get_event_bus() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameEvents")


func _on_stage_pressed(stage_id: int) -> void:
	_pop_button(stage_1_button if stage_id == 1 else stage_2_button)
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"stage_requested"):
		Signal(bus, &"stage_requested").emit(stage_id)


func _update_tab_visual_states(active_tab: StringName) -> void:
	var tab_map: Dictionary[StringName, Button] = {
		&"stages": stages_tab_button,
		&"gear": gear_tab_button,
		&"spells": spells_tab_button,
		&"fusion": fusion_tab_button,
	}
	for key: StringName in tab_map:
		var btn: Button = tab_map[key]
		if not is_instance_valid(btn):
			continue
		var is_active: bool = key == active_tab
		btn.theme_type_variation = &"TabButtonActive" if is_active else &"TabButton"
		if is_active:
			_pop_button(btn)


func _pop_button(btn: Control) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	var btn_id: int = btn.get_instance_id()
	var prev_tw: Tween = _button_tweens.get(btn_id, null)
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
	btn.offset_transform_enabled = true
	btn.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	btn.offset_transform_scale = Vector2(1.06, 0.94)
	var tw: Tween = btn.create_tween()
	tw.set_ignore_time_scale(true)
	(
		tw
		. tween_property(btn, "offset_transform_scale", Vector2.ONE, 0.12)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	tw.finished.connect(func() -> void: _button_tweens.erase(btn_id), CONNECT_ONE_SHOT)
	_button_tweens[btn_id] = tw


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


func _on_update_dialog_closed() -> void:
	update_prompt_dismissed.emit()


func _on_update_dialog_url_opened(_url: String) -> void:
	update_prompt_dismissed.emit()


func _on_update_dialog_install_launched(_apk_path: String) -> void:
	update_prompt_dismissed.emit()


func _on_updates_button_pressed() -> void:
	_pop_button(updates_button)
	show_update_checking()
	manual_update_check_requested.emit()


func _on_dialog_manual_check_requested() -> void:
	manual_update_check_requested.emit()


func _on_save_loaded(profile: Dictionary) -> void:
	hydrate_from_profile(profile)


func _on_currency_changed(new_balance: int, _delta: int) -> void:
	_last_profile["currency"] = maxi(new_balance, 0)
	if is_instance_valid(fusion_panel):
		fusion_panel.set_currency_balance(maxi(new_balance, 0))
	_refresh_header_and_stages()


func _on_gear_equipped(slot: int, item: GearItemResource) -> void:
	var eq_map: Dictionary = _last_profile.get("equipped_gear_by_slot", {}) as Dictionary
	if item == null:
		eq_map.erase(slot)
	elif item.is_valid():
		var gear_id: String = String(item.id).strip_edges()
		eq_map[slot] = gear_id
		var owned: Array = _last_profile.get("owned_gear_ids", []) as Array
		if not (gear_id in owned):
			owned.append(gear_id)
	_last_profile["equipped_gear_by_slot"] = eq_map
	_refresh_header_and_stages()


func _on_spell_fused(result_spell: SpellResource, _currency_spent: int) -> void:
	if result_spell != null and result_spell.is_valid():
		var spell_id: String = String(result_spell.id).strip_edges()
		var unlocked: Array = _last_profile.get("unlocked_spell_ids", []) as Array
		if not spell_id.is_empty() and not (spell_id in unlocked):
			unlocked.append(spell_id)
		_last_profile["unlocked_spell_ids"] = unlocked
	_refresh_header_and_stages()


func _on_spell_equipped(slot_index: int, spell: SpellResource) -> void:
	if (
		spell != null
		and spell.is_valid()
		and is_instance_valid(fusion_panel)
		and fusion_panel.spell_book != null
	):
		fusion_panel.spell_book.register_spell(spell)
		fusion_panel.spell_book.unlock_spell(spell.id)
		fusion_panel.spell_book.equip_spell_to_slot(slot_index, spell.id)
	var active_book: SpellBook = null
	if is_instance_valid(spells_panel) and spells_panel.spell_book != null:
		active_book = spells_panel.spell_book
	elif is_instance_valid(fusion_panel) and fusion_panel.spell_book != null:
		active_book = fusion_panel.spell_book
	if active_book != null:
		var equipped_ids: Array[String] = []
		for idx: int in range(SpellResource.MAX_ACTIVE_SLOTS):
			var sp: SpellResource = active_book.get_equipped_spell(idx)
			if sp != null:
				equipped_ids.append(String(sp.id))
		_last_profile["equipped_spell_ids"] = equipped_ids
	_refresh_header_and_stages()


func _on_stage_completed(stage_id: int, rewards: Dictionary) -> void:
	var prev_stage: int = maxi(int(_last_profile.get("highest_unlocked_stage", 1)), 1)
	_last_profile["highest_unlocked_stage"] = maxi(prev_stage, stage_id + 1)
	var raw_spell_ids: Variant = rewards.get("spell_ids", [])
	if raw_spell_ids is Array:
		var unlocked: Array = _last_profile.get("unlocked_spell_ids", []) as Array
		for entry: Variant in raw_spell_ids as Array:
			var sid: String = String(entry).strip_edges()
			if sid.is_empty():
				continue
			if not (sid in unlocked):
				unlocked.append(sid)
			var sid_name := StringName(sid)
			if is_instance_valid(spells_panel) and spells_panel.spell_book != null:
				spells_panel.spell_book.unlock_spell(sid_name)
			if is_instance_valid(fusion_panel) and fusion_panel.spell_book != null:
				fusion_panel.spell_book.unlock_spell(sid_name)
		_last_profile["unlocked_spell_ids"] = unlocked
		if is_instance_valid(spells_panel):
			spells_panel.refresh_ui()
		if is_instance_valid(fusion_panel):
			fusion_panel.refresh_ui()
	_refresh_header_and_stages()
