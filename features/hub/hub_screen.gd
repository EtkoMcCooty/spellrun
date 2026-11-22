class_name HubScreen
extends Control

## Landscape Sanctuary Hub hosting stage selection, gear loadout, and spell fusion.

const MIN_EDGE_MARGIN: int = 24
const BODY_PATH: String = "SafeMargin/MainLayout/BodyStack/"
const STAGES_PANEL_PATH: String = BODY_PATH + "StagesPanel/"

var _last_profile: Dictionary = {}
var _bound_viewport: Viewport = null

@onready var safe_margin: MarginContainer = get_node("SafeMargin") as MarginContainer
@onready
var currency_label: Label = get_node("SafeMargin/MainLayout/HeaderRow/CurrencyLabel") as Label
@onready var stages_tab_button: Button = (
	get_node("SafeMargin/MainLayout/HeaderRow/NavTabs/StagesTabButton") as Button
)
@onready var gear_tab_button: Button = (
	get_node("SafeMargin/MainLayout/HeaderRow/NavTabs/GearTabButton") as Button
)
@onready var fusion_tab_button: Button = (
	get_node("SafeMargin/MainLayout/HeaderRow/NavTabs/FusionTabButton") as Button
)
@onready var stages_panel: Control = get_node(BODY_PATH + "StagesPanel") as Control
@onready
var stage_1_button: Button = get_node(STAGES_PANEL_PATH + "StagesColumn/Stage1Button") as Button
@onready
var stage_2_button: Button = get_node(STAGES_PANEL_PATH + "StagesColumn/Stage2Button") as Button
@onready
var summary_label: Label = get_node(STAGES_PANEL_PATH + "SummaryColumn/SummaryLabel") as Label
@onready var gear_panel: GearInventoryPanel = (
	get_node(BODY_PATH + "GearInventoryPanel") as GearInventoryPanel
)
@onready
var fusion_panel: SpellFusionPanel = get_node(BODY_PATH + "SpellFusionPanel") as SpellFusionPanel


func _ready() -> void:
	_connect_controls()
	_connect_events()
	_sync_display_safe_area()
	show_tab(&"stages")
	if _last_profile.is_empty():
		hydrate_from_profile(SaveProfile.create_starter().to_dictionary())
	else:
		hydrate_from_profile(_last_profile)


func _exit_tree() -> void:
	_disconnect_controls()
	_disconnect_events()


func hydrate_from_profile(profile_dict: Dictionary) -> void:
	_last_profile = profile_dict.duplicate(true)
	if not is_node_ready():
		return

	if is_instance_valid(gear_panel):
		var inv: GearInventory = GearInventory.create_with_defaults(false)
		inv.apply_save_dictionary(_last_profile)
		gear_panel.set_inventory(inv)

	if is_instance_valid(fusion_panel):
		fusion_panel.apply_save_dictionary(_last_profile)

	_refresh_header_and_stages()


func show_tab(tab_name: StringName) -> void:
	if not is_node_ready():
		return
	var show_stages: bool = tab_name == &"stages"
	var show_gear: bool = tab_name == &"gear"
	var show_fusion: bool = tab_name == &"fusion"
	if is_instance_valid(stages_panel):
		stages_panel.visible = show_stages
	if is_instance_valid(gear_panel):
		gear_panel.visible = show_gear
		if show_gear:
			gear_panel.refresh_ui()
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
	if container == null:
		return
	if viewport_size.x <= 0 or viewport_size.y <= 0:
		_set_margins(container, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN)
		return

	var scaled_safe: Rect2i = safe_rect
	if window_size.x > 0 and window_size.y > 0 and safe_rect.size.x > 0 and safe_rect.size.y > 0:
		var scale_x: float = float(viewport_size.x) / float(window_size.x)
		var scale_y: float = float(viewport_size.y) / float(window_size.y)
		var vp_pos := Vector2i(
			int(ceilf(float(safe_rect.position.x) * scale_x)),
			int(ceilf(float(safe_rect.position.y) * scale_y)),
		)
		var vp_end := Vector2i(
			int(floorf(float(safe_rect.end.x) * scale_x)),
			int(floorf(float(safe_rect.end.y) * scale_y)),
		)
		scaled_safe = Rect2i(
			vp_pos,
			Vector2i(maxi(vp_end.x - vp_pos.x, 0), maxi(vp_end.y - vp_pos.y, 0)),
		)

	var vp_bounds := Rect2i(Vector2i.ZERO, viewport_size)
	var clipped: Rect2i = vp_bounds.intersection(scaled_safe)
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		_set_margins(container, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN)
		return

	var left_pad: int = mini(
		maxi(clipped.position.x, MIN_EDGE_MARGIN), maxi(viewport_size.x - 1, 0)
	)
	var top_pad: int = mini(maxi(clipped.position.y, MIN_EDGE_MARGIN), maxi(viewport_size.y - 1, 0))
	var right_pad: int = mini(
		maxi(viewport_size.x - clipped.end.x, MIN_EDGE_MARGIN),
		maxi(viewport_size.x - left_pad - 1, 0),
	)
	var bottom_pad: int = mini(
		maxi(viewport_size.y - clipped.end.y, MIN_EDGE_MARGIN),
		maxi(viewport_size.y - top_pad - 1, 0),
	)
	_set_margins(container, left_pad, top_pad, right_pad, bottom_pad)


func _refresh_header_and_stages() -> void:
	var currency: int = maxi(int(_last_profile.get("currency", 0)), 0)
	if is_instance_valid(currency_label):
		currency_label.text = "Currency: %d" % currency

	var unlocked_stage: int = maxi(int(_last_profile.get("highest_unlocked_stage", 1)), 1)
	if is_instance_valid(stage_1_button):
		stage_1_button.disabled = false
		stage_1_button.text = "Stage 1: Mossbound Ruins (Enter)"
	if is_instance_valid(stage_2_button):
		var stage_2_open: bool = unlocked_stage >= 2
		stage_2_button.disabled = not stage_2_open
		stage_2_button.text = (
			"Stage 2: Obsidian Spire (Enter)"
			if stage_2_open
			else "Stage 2: Obsidian Spire (Locked — Clear Stage 1)"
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
	if is_instance_valid(fusion_panel) and fusion_panel.spell_book != null:
		for slot_idx: int in range(SpellResource.MAX_ACTIVE_SLOTS):
			var sp: SpellResource = fusion_panel.spell_book.get_equipped_spell(slot_idx)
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
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0 or vp_size.x <= 0 or vp_size.y <= 0:
		apply_safe_area_margins(vp_size, Rect2i(Vector2i.ZERO, vp_size))
		return
	var win_pos: Vector2i = DisplayServer.window_get_position()
	var win_rect := Rect2i(win_pos, win_size)
	var raw_safe: Rect2i = DisplayServer.get_display_safe_area()
	var local_clipped: Rect2i = win_rect.intersection(raw_safe)
	if local_clipped.size.x <= 0 or local_clipped.size.y <= 0:
		apply_safe_area_margins(vp_size, Rect2i(Vector2i.ZERO, vp_size))
		return
	var local_safe := Rect2i(local_clipped.position - win_pos, local_clipped.size)
	apply_safe_area_margins(vp_size, local_safe, win_size)


func _set_margins(
	container: MarginContainer, left_px: int, top_px: int, right_px: int, bottom_px: int
) -> void:
	container.add_theme_constant_override("margin_left", left_px)
	container.add_theme_constant_override("margin_top", top_px)
	container.add_theme_constant_override("margin_right", right_px)
	container.add_theme_constant_override("margin_bottom", bottom_px)


func _control_bindings() -> Array[Array]:
	var bindings: Array[Array] = []
	if is_instance_valid(stages_tab_button):
		bindings.append([stages_tab_button.pressed, show_tab.bind(&"stages")])
	if is_instance_valid(gear_tab_button):
		bindings.append([gear_tab_button.pressed, show_tab.bind(&"gear")])
	if is_instance_valid(fusion_tab_button):
		bindings.append([fusion_tab_button.pressed, show_tab.bind(&"fusion")])
	if is_instance_valid(stage_1_button):
		bindings.append([stage_1_button.pressed, _on_stage_pressed.bind(1)])
	if is_instance_valid(stage_2_button):
		bindings.append([stage_2_button.pressed, _on_stage_pressed.bind(2)])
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
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"stage_requested"):
		Signal(bus, &"stage_requested").emit(stage_id)


func _on_save_loaded(profile: Dictionary) -> void:
	hydrate_from_profile(profile)


func _on_currency_changed(new_balance: int, _delta: int) -> void:
	_last_profile["currency"] = maxi(new_balance, 0)
	if is_instance_valid(fusion_panel):
		fusion_panel.set_currency_balance(maxi(new_balance, 0))
	_refresh_header_and_stages()


func _on_gear_equipped(_slot: int, _item: GearItemResource) -> void:
	_refresh_header_and_stages()


func _on_spell_equipped(_slot_index: int, _spell: SpellResource) -> void:
	_refresh_header_and_stages()


func _on_stage_completed(stage_id: int, _rewards: Dictionary) -> void:
	var prev_stage: int = maxi(int(_last_profile.get("highest_unlocked_stage", 1)), 1)
	_last_profile["highest_unlocked_stage"] = maxi(prev_stage, stage_id + 1)
	_refresh_header_and_stages()
