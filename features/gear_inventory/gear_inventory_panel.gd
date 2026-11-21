class_name GearInventoryPanel
extends Control

## Responsive landscape gear loadout and live MageStats delta preview UI.

signal slot_selected(slot: int)
signal candidate_selected(gear_id: StringName, deltas: Dictionary)
signal loadout_changed(slot: int, item: GearItemResource, stats: MageStats)

const MIN_EDGE_MARGIN: int = 24
const ITEMS_COL_PATH: String = "SafeMargin/MainLayout/ContentColumns/ItemsColumn/"
const SLOT_LABELS: Dictionary[int, String] = {
	int(GearItemResource.GearSlot.WEAPON): "Wand / Staff",
	int(GearItemResource.GearSlot.ROBE): "Robe",
	int(GearItemResource.GearSlot.HAT): "Hat",
}

var inventory: GearInventory = null
var selected_slot: int = int(GearItemResource.GearSlot.WEAPON)
var selected_candidate_id: StringName = &""

var _bound_viewport: Viewport = null
var _button_tweens: Dictionary[int, Tween] = {}
var _candidate_bindings: Array[Dictionary] = []
var _weapon_slot_cb: Callable = select_slot.bind(int(GearItemResource.GearSlot.WEAPON))
var _robe_slot_cb: Callable = select_slot.bind(int(GearItemResource.GearSlot.ROBE))
var _hat_slot_cb: Callable = select_slot.bind(int(GearItemResource.GearSlot.HAT))

@onready var safe_margin: MarginContainer = get_node("SafeMargin") as MarginContainer
@onready var gear_icon_rect: TextureRect = (
	get_node("SafeMargin/MainLayout/HeaderRow/GearIconRect") as TextureRect
)
@onready var weapon_slot_button: Button = (
	get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/WeaponSlotButton") as Button
)
@onready var robe_slot_button: Button = (
	get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/RobeSlotButton") as Button
)
@onready var hat_slot_button: Button = (
	get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/HatSlotButton") as Button
)
@onready var unequip_slot_button: Button = (
	get_node("SafeMargin/MainLayout/ContentColumns/SlotsColumn/UnequipSlotButton") as Button
)
@onready var slot_header_label: Label = get_node(ITEMS_COL_PATH + "SlotHeaderLabel") as Label
@onready var item_list_container: VBoxContainer = (
	get_node(ITEMS_COL_PATH + "ItemListScroll/ItemListContainer") as VBoxContainer
)
@onready
var equip_selected_button: Button = get_node(ITEMS_COL_PATH + "EquipSelectedButton") as Button
@onready var health_stat_label: Label = (
	get_node("SafeMargin/MainLayout/ContentColumns/StatsColumn/HealthStatLabel") as Label
)
@onready var spell_power_stat_label: Label = (
	get_node("SafeMargin/MainLayout/ContentColumns/StatsColumn/SpellPowerStatLabel") as Label
)
@onready var defence_stat_label: Label = (
	get_node("SafeMargin/MainLayout/ContentColumns/StatsColumn/DefenceStatLabel") as Label
)
@onready var cast_speed_stat_label: Label = (
	get_node("SafeMargin/MainLayout/ContentColumns/StatsColumn/CastSpeedStatLabel") as Label
)
@onready var delta_preview_label: Label = (
	get_node("SafeMargin/MainLayout/ContentColumns/StatsColumn/DeltaPreviewLabel") as Label
)


static func format_stat_deltas(deltas: Dictionary[StringName, float]) -> String:
	var hp_raw: float = deltas.get(&"max_health", 0.0)
	var sp_raw: float = deltas.get(&"spell_power", 0.0)
	var def_raw: float = deltas.get(&"defence", 0.0)
	var spd_raw: float = deltas.get(&"cast_speed_multiplier", 0.0)

	var hp: float = _clean_delta(hp_raw)
	var sp: float = _clean_delta(sp_raw)
	var def: float = _clean_delta(def_raw)
	var spd: float = _clean_delta(spd_raw)

	var hp_txt: String = "%+d" % int(roundf(hp))
	var sp_txt: String = "%+.1f" % sp
	var def_txt: String = "%+.1f" % def
	var spd_txt: String = "%+.2fx" % spd
	return "HP %s | SP %s | DEF %s | SPD %s" % [hp_txt, sp_txt, def_txt, spd_txt]


static func _clean_delta(value: float) -> float:
	if not is_finite(value) or is_zero_approx(value):
		return 0.0
	return value


func _enter_tree() -> void:
	if is_node_ready():
		_connect_controls()
		_sync_display_safe_area()
		refresh_ui()


func _ready() -> void:
	_ensure_inventory()
	_sync_default_candidate_for_slot(selected_slot)
	_connect_controls()
	_sync_display_safe_area()
	refresh_ui()
	if is_instance_valid(weapon_slot_button) and weapon_slot_button.is_visible_in_tree():
		weapon_slot_button.grab_focus()


func _exit_tree() -> void:
	_disconnect_controls()
	_cleanup_button_tweens()


func select_slot(slot: int) -> void:
	if not GearItemResource.is_valid_slot(slot):
		return
	selected_slot = slot
	_pop_button(_button_for_slot(slot))
	_sync_default_candidate_for_slot(slot)
	refresh_ui()
	slot_selected.emit(slot)


func select_candidate(gear_id: StringName) -> void:
	var inv: GearInventory = _ensure_inventory()
	if gear_id != &"" and not inv.has_item(gear_id):
		return
	if gear_id != &"":
		var item: GearItemResource = inv.get_item(gear_id)
		if item != null and int(item.slot) != selected_slot:
			selected_slot = int(item.slot)
	selected_candidate_id = gear_id
	var deltas: Dictionary[StringName, float] = (
		inv.compute_stat_deltas_for_item(gear_id) if gear_id != &"" else {}
	)
	refresh_ui()
	candidate_selected.emit(gear_id, deltas)


func equip_item(gear_id: StringName) -> bool:
	var inv: GearInventory = _ensure_inventory()
	if not inv.equip_item(gear_id):
		return false
	var equipped: GearItemResource = inv.get_item(gear_id)
	if equipped == null:
		return false
	selected_slot = int(equipped.slot)
	selected_candidate_id = gear_id
	var stats: MageStats = inv.get_current_stats()
	refresh_ui()
	_emit_loadout_update(selected_slot, equipped, stats)
	return true


func equip_selected_candidate() -> bool:
	if selected_candidate_id == &"":
		return false
	var ok: bool = equip_item(selected_candidate_id)
	if ok:
		_pop_button(equip_selected_button)
	return ok


func unequip_active_slot() -> bool:
	var ok: bool = unequip_slot(selected_slot)
	if ok:
		_pop_button(unequip_slot_button)
	return ok


func unequip_slot(slot: int) -> bool:
	var inv: GearInventory = _ensure_inventory()
	if not inv.unequip_slot(slot):
		return false
	if slot == selected_slot:
		_sync_default_candidate_for_slot(slot)
	var stats: MageStats = inv.get_current_stats()
	refresh_ui()
	_emit_loadout_update(slot, null, stats)
	return true


func unlock_item(gear_id: StringName) -> bool:
	var inv: GearInventory = _ensure_inventory()
	if not inv.unlock_item(gear_id):
		return false
	refresh_ui()
	return true


func set_inventory(next_inventory: GearInventory) -> void:
	inventory = next_inventory
	_ensure_inventory()
	_sync_default_candidate_for_slot(selected_slot)
	refresh_ui()


func refresh_ui() -> void:
	var inv: GearInventory = _ensure_inventory()
	if not is_node_ready():
		return

	_update_slot_button_labels(inv)
	_rebuild_candidate_list(inv)
	_update_stats_and_delta_preview(inv)
	_update_icon_preview(inv)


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


func _ensure_inventory() -> GearInventory:
	if inventory == null:
		inventory = GearInventory.create_with_defaults(true)
	return inventory


func _sync_default_candidate_for_slot(slot: int) -> void:
	var inv: GearInventory = _ensure_inventory()
	var equipped: GearItemResource = inv.get_equipped_item(slot)
	if equipped != null:
		selected_candidate_id = equipped.id
		return
	var owned: Array[GearItemResource] = inv.get_owned_items_for_slot(slot)
	selected_candidate_id = owned[0].id if not owned.is_empty() else &""


func _update_slot_button_labels(inv: GearInventory) -> void:
	var entries: Array[Array] = [
		[weapon_slot_button, int(GearItemResource.GearSlot.WEAPON)],
		[robe_slot_button, int(GearItemResource.GearSlot.ROBE)],
		[hat_slot_button, int(GearItemResource.GearSlot.HAT)],
	]
	for entry: Array in entries:
		var btn: Button = entry[0] as Button
		var slot: int = entry[1] as int
		if not is_instance_valid(btn):
			continue
		var prefix: String = "> " if slot == selected_slot else ""
		var equipped: GearItemResource = inv.get_equipped_item(slot)
		var eq_name: String = equipped.display_name if equipped != null else "Empty"
		btn.text = "%s%s: %s" % [prefix, SLOT_LABELS.get(slot, "Slot"), eq_name]


func _rebuild_candidate_list(inv: GearInventory) -> void:
	if is_instance_valid(slot_header_label):
		slot_header_label.text = "%s (Owned)" % SLOT_LABELS.get(selected_slot, "Gear")
	var vp: Viewport = get_viewport()
	var focus_owner: Control = vp.gui_get_focus_owner() if vp != null else null
	var had_candidate_focus: bool = (
		focus_owner != null
		and is_instance_valid(item_list_container)
		and item_list_container.is_ancestor_of(focus_owner)
	)
	_clear_candidate_buttons()
	if not is_instance_valid(item_list_container):
		return

	var equipped: GearItemResource = inv.get_equipped_item(selected_slot)
	var equipped_id: StringName = equipped.id if equipped != null else &""
	var items: Array[GearItemResource] = inv.get_owned_items_for_slot(selected_slot)
	var focused_btn: Button = null
	for item: GearItemResource in items:
		var btn: Button = _make_candidate_button(item, equipped_id)
		item_list_container.add_child(btn)
		var cb: Callable = _on_candidate_button_pressed.bind(item.id)
		btn.pressed.connect(cb)
		_candidate_bindings.append({"button": btn, "callable": cb})
		if item.id == selected_candidate_id:
			focused_btn = btn

	if had_candidate_focus and is_instance_valid(focused_btn) and focused_btn.is_visible_in_tree():
		focused_btn.grab_focus()

	if is_instance_valid(equip_selected_button):
		var can_equip: bool = (
			selected_candidate_id != &""
			and inv.is_owned(selected_candidate_id)
			and selected_candidate_id != equipped_id
		)
		equip_selected_button.disabled = not can_equip
	if is_instance_valid(unequip_slot_button):
		unequip_slot_button.disabled = equipped == null


func _make_candidate_button(item: GearItemResource, equipped_id: StringName) -> Button:
	var btn := Button.new()
	btn.name = "ItemBtn_%s" % String(item.id)
	btn.custom_minimum_size = Vector2(48.0, 48.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var tags: Array[String] = []
	if item.id == equipped_id:
		tags.append("Equipped")
	if item.id == selected_candidate_id:
		tags.append("Selected")
	var suffix: String = " [%s]" % ", ".join(tags) if not tags.is_empty() else ""
	btn.text = "%s%s" % [item.display_name, suffix]
	return btn


func _clear_candidate_buttons() -> void:
	for binding: Dictionary in _candidate_bindings:
		var btn: Button = binding.get("button", null) as Button
		var cb: Callable = binding.get("callable", Callable()) as Callable
		if is_instance_valid(btn):
			if btn.pressed.is_connected(cb):
				btn.pressed.disconnect(cb)
			if btn.get_parent() == item_list_container:
				item_list_container.remove_child(btn)
			btn.queue_free()
	_candidate_bindings.clear()


func _update_stats_and_delta_preview(inv: GearInventory) -> void:
	var stats: MageStats = inv.get_current_stats()
	if is_instance_valid(health_stat_label):
		health_stat_label.text = "Health: %d" % stats.max_health
	if is_instance_valid(spell_power_stat_label):
		spell_power_stat_label.text = "Spell Power: %.1f" % stats.spell_power
	if is_instance_valid(defence_stat_label):
		defence_stat_label.text = "Defence: %.1f" % stats.defence
	if is_instance_valid(cast_speed_stat_label):
		cast_speed_stat_label.text = "Cast Speed: %.2fx" % stats.cast_speed_multiplier
	if is_instance_valid(delta_preview_label):
		if selected_candidate_id == &"":
			delta_preview_label.text = "Preview Delta: Select an item"
		else:
			var deltas: Dictionary[StringName, float] = inv.compute_stat_deltas_for_item(
				selected_candidate_id
			)
			delta_preview_label.text = "Delta: %s" % format_stat_deltas(deltas)


func _update_icon_preview(inv: GearInventory) -> void:
	if not is_instance_valid(gear_icon_rect):
		return
	var target_id: StringName = selected_candidate_id
	if target_id == &"":
		var equipped: GearItemResource = inv.get_equipped_item(selected_slot)
		target_id = equipped.id if equipped != null else &""
	var frame_idx: int = GearInventory.get_icon_frame(target_id)
	if frame_idx < 0:
		gear_icon_rect.visible = false
		return
	gear_icon_rect.visible = true
	var atlas: AtlasTexture = gear_icon_rect.texture as AtlasTexture
	if atlas != null:
		atlas.region = Rect2(
			float(frame_idx * GearInventory.ICON_SIZE_PX),
			0.0,
			float(GearInventory.ICON_SIZE_PX),
			float(GearInventory.ICON_SIZE_PX),
		)


func _sync_display_safe_area() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size := Vector2i(vp.get_visible_rect().size)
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


func _emit_loadout_update(slot: int, item: GearItemResource, stats: MageStats) -> void:
	var safe_item: GearItemResource = item.clone_deep() if item != null else null
	var safe_stats: MageStats = stats.clone_deep() if stats != null else MageStats.new()
	loadout_changed.emit(slot, safe_item, safe_stats)

	var bus: Node = _get_event_bus()
	if bus == null:
		return
	if bus.has_signal(&"gear_equipped"):
		Signal(bus, &"gear_equipped").emit(slot, safe_item)
	if bus.has_signal(&"stats_recalculated"):
		Signal(bus, &"stats_recalculated").emit(safe_stats)
	if bus.has_signal(&"save_requested"):
		Signal(bus, &"save_requested").emit()


func _control_bindings() -> Array[Array]:
	var bindings: Array[Array] = []
	if is_instance_valid(weapon_slot_button):
		bindings.append([weapon_slot_button.pressed, _weapon_slot_cb])
	if is_instance_valid(robe_slot_button):
		bindings.append([robe_slot_button.pressed, _robe_slot_cb])
	if is_instance_valid(hat_slot_button):
		bindings.append([hat_slot_button.pressed, _hat_slot_cb])
	if is_instance_valid(unequip_slot_button):
		bindings.append([unequip_slot_button.pressed, unequip_active_slot])
	if is_instance_valid(equip_selected_button):
		bindings.append([equip_selected_button.pressed, equip_selected_candidate])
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
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	if bus.has_signal(&"save_loaded"):
		var save_sig := Signal(bus, &"save_loaded")
		if not save_sig.is_connected(_on_save_loaded):
			save_sig.connect(_on_save_loaded)
	if bus.has_signal(&"stage_completed"):
		var stage_sig := Signal(bus, &"stage_completed")
		if not stage_sig.is_connected(_on_stage_completed):
			stage_sig.connect(_on_stage_completed)


func _disconnect_controls() -> void:
	for binding: Array in _control_bindings():
		var sig: Signal = binding[0]
		var cb: Callable = binding[1]
		if sig.is_connected(cb):
			sig.disconnect(cb)
	_clear_candidate_buttons()
	var vp: Viewport = _bound_viewport if is_instance_valid(_bound_viewport) else get_viewport()
	if vp != null and vp.size_changed.is_connected(_sync_display_safe_area):
		vp.size_changed.disconnect(_sync_display_safe_area)
	_bound_viewport = null
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	if bus.has_signal(&"save_loaded"):
		var save_sig := Signal(bus, &"save_loaded")
		if save_sig.is_connected(_on_save_loaded):
			save_sig.disconnect(_on_save_loaded)
	if bus.has_signal(&"stage_completed"):
		var stage_sig := Signal(bus, &"stage_completed")
		if stage_sig.is_connected(_on_stage_completed):
			stage_sig.disconnect(_on_stage_completed)


func _get_event_bus() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameEvents")


func _button_for_slot(slot: int) -> Button:
	match slot:
		int(GearItemResource.GearSlot.WEAPON):
			return weapon_slot_button
		int(GearItemResource.GearSlot.ROBE):
			return robe_slot_button
		int(GearItemResource.GearSlot.HAT):
			return hat_slot_button
	return null


func _pop_button(btn: Control) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	var btn_id: int = btn.get_instance_id()
	var prev_tw: Tween = _button_tweens.get(btn_id, null)
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
	btn.offset_transform_enabled = true
	btn.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	btn.offset_transform_scale = Vector2(1.08, 0.92)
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


func _on_candidate_button_pressed(gear_id: StringName) -> void:
	select_candidate(gear_id)


func _on_save_loaded(profile: Dictionary) -> void:
	var inv: GearInventory = _ensure_inventory()
	inv.apply_save_dictionary(profile)
	_sync_default_candidate_for_slot(selected_slot)
	refresh_ui()
	var bus: Node = _get_event_bus()
	if bus != null and bus.has_signal(&"stats_recalculated"):
		Signal(bus, &"stats_recalculated").emit(inv.get_current_stats())


func _on_stage_completed(stage_id: int, rewards: Dictionary) -> void:
	if stage_id < 1:
		return
	var raw_gear_ids: Variant = rewards.get("gear_ids", [])
	if not (raw_gear_ids is Array):
		return
	var inv: GearInventory = _ensure_inventory()
	var unlocked_any: bool = false
	for entry: Variant in raw_gear_ids as Array:
		if not (entry is String or entry is StringName):
			continue
		var text: String = String(entry).strip_edges()
		if not text.is_empty() and inv.unlock_item(StringName(text)):
			unlocked_any = true
	if unlocked_any:
		refresh_ui()
