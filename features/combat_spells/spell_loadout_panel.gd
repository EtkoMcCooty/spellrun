class_name SpellLoadoutPanel
extends Control

## Landscape Spellbook & Active Loadout UI for browsing and equipping active spells.

signal spell_selected(spell_id: StringName)
signal loadout_changed(slot_index: int, spell: SpellResource)

const MIN_EDGE_MARGIN: int = 24
const SPELL_LIST_COL_PATH: String = "SafeMargin/MainLayout/ContentColumns/SpellListColumn/"
const DETAIL_COL_PATH: String = "SafeMargin/MainLayout/ContentColumns/DetailCard/DetailColumn/"

var spell_book: SpellBook = null
var selected_spell_id: StringName = &""

var _is_embedded: bool = false
var _status_message: String = ""
var _bound_viewport: Viewport = null
var _spell_bindings: Array[Dictionary] = []
var _button_tweens: Dictionary[int, Tween] = {}
var _is_emitting_equip: bool = false

@onready var safe_margin: MarginContainer = get_node("SafeMargin") as MarginContainer
@onready var header_card: Control = get_node_or_null("SafeMargin/MainLayout/HeaderCard") as Control
@onready var unlocked_count_label: Label = (
	get_node(SPELL_LIST_COL_PATH + "SpellListHeaderRow/UnlockedCountLabel") as Label
)
@onready
var slot0_button: Button = get_node(DETAIL_COL_PATH + "ActiveSlotsRow/Slot0Button") as Button
@onready
var slot1_button: Button = get_node(DETAIL_COL_PATH + "ActiveSlotsRow/Slot1Button") as Button
@onready var spell_list_container: VBoxContainer = (
	get_node(SPELL_LIST_COL_PATH + "SpellListScroll/SpellListContainer") as VBoxContainer
)
@onready var detail_name_label: Label = get_node(DETAIL_COL_PATH + "DetailNameLabel") as Label
@onready var detail_meta_label: Label = get_node(DETAIL_COL_PATH + "DetailMetaLabel") as Label
@onready var detail_stats_label: Label = get_node(DETAIL_COL_PATH + "DetailStatsLabel") as Label
@onready var status_label: Label = get_node(DETAIL_COL_PATH + "StatusLabel") as Label
@onready
var equip_slot0_button: Button = get_node(DETAIL_COL_PATH + "EquipRow/EquipSlot0Button") as Button
@onready
var equip_slot1_button: Button = get_node(DETAIL_COL_PATH + "EquipRow/EquipSlot1Button") as Button


func _enter_tree() -> void:
	if is_node_ready():
		_connect_controls()
		_connect_events()
		_sync_display_safe_area()
		refresh_ui()


func _ready() -> void:
	_ensure_spell_book()
	_sync_default_selected_spell()
	_connect_controls()
	_connect_events()
	if is_instance_valid(header_card):
		header_card.visible = not _is_embedded
	_sync_display_safe_area()
	refresh_ui()


func set_embedded_mode(embedded: bool) -> void:
	_is_embedded = embedded
	if is_instance_valid(header_card):
		header_card.visible = not embedded
	_sync_display_safe_area()


func _exit_tree() -> void:
	_disconnect_controls()
	_disconnect_events()
	_clear_spell_buttons()
	_cleanup_button_tweens()


func setup(p_book: SpellBook = null) -> void:
	if p_book != null:
		spell_book = p_book
		spell_book.register_fused_defaults()
	else:
		spell_book = SpellBook.create_with_defaults(true)
		spell_book.register_fused_defaults()
	_status_message = ""
	_sync_default_selected_spell()
	refresh_ui()


func apply_save_dictionary(profile_dict: Dictionary) -> void:
	var normalised: SaveProfile = SaveProfile.from_dictionary(profile_dict)
	var book := SpellBook.create_with_defaults(false)
	book.register_fused_defaults()
	book.apply_save_dictionary(normalised.to_dictionary())
	spell_book = book
	_status_message = ""
	_sync_default_selected_spell()
	refresh_ui()


func select_spell(spell_id: StringName) -> void:
	var book: SpellBook = _ensure_spell_book()
	if spell_id != &"" and (not book.has_spell(spell_id) or not book.is_unlocked(spell_id)):
		return
	selected_spell_id = spell_id
	_status_message = ""
	refresh_ui()
	spell_selected.emit(spell_id)


func equip_spell_to_slot(slot_index: int, spell_id: StringName = &"") -> bool:
	if slot_index < 0 or slot_index >= SpellResource.MAX_ACTIVE_SLOTS:
		_status_message = "Invalid spell slot selected."
		refresh_ui()
		return false

	var book: SpellBook = _ensure_spell_book()
	var target_id: StringName = spell_id if spell_id != &"" else selected_spell_id
	if target_id == &"" or not book.has_spell(target_id):
		_status_message = "Select a spell before equipping."
		refresh_ui()
		return false

	if not book.is_unlocked(target_id):
		_status_message = "Unlock this spell in Spell Fusion before equipping it."
		refresh_ui()
		return false

	if not book.equip_spell_to_slot(slot_index, target_id):
		_status_message = "Could not equip spell to Slot %d." % (slot_index + 1)
		refresh_ui()
		return false

	selected_spell_id = target_id
	var equipped: SpellResource = book.get_equipped_spell(slot_index)
	var eq_name: String = equipped.display_name if equipped != null else String(target_id)
	_status_message = "Equipped %s to Slot %d." % [eq_name, slot_index + 1]
	refresh_ui()
	_pop_button(_button_for_slot(slot_index))

	var safe_spell: SpellResource = equipped.clone_deep() if equipped != null else null
	loadout_changed.emit(slot_index, safe_spell)
	_emit_spell_equipped_events(slot_index, safe_spell)
	return true


func get_status_message() -> String:
	return _status_message


func refresh_ui() -> void:
	var book: SpellBook = _ensure_spell_book()
	if not is_node_ready():
		return
	_refresh_header_and_active_slots(book)
	_rebuild_spell_list(book)
	_refresh_detail_panel(book)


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


func _ensure_spell_book() -> SpellBook:
	if spell_book == null:
		spell_book = SpellBook.create_with_defaults(true)
		spell_book.register_fused_defaults()
	return spell_book


func _sync_default_selected_spell() -> void:
	var book: SpellBook = _ensure_spell_book()
	if (
		selected_spell_id != &""
		and book.has_spell(selected_spell_id)
		and book.is_unlocked(selected_spell_id)
	):
		return
	var first_eq: SpellResource = book.get_equipped_spell(0)
	if first_eq != null and book.is_unlocked(first_eq.id):
		selected_spell_id = first_eq.id
		return
	var unlocked_ids: Array[StringName] = book.get_unlocked_ids()
	selected_spell_id = unlocked_ids[0] if not unlocked_ids.is_empty() else &""


func _refresh_header_and_active_slots(book: SpellBook) -> void:
	var all_spells: Array[SpellResource] = book.get_all_catalogue_spells()
	var unlocked_count: int = book.get_unlocked_ids().size()
	if is_instance_valid(unlocked_count_label):
		unlocked_count_label.text = "Unlocked: %d / %d" % [unlocked_count, all_spells.size()]

	var s0: SpellResource = book.get_equipped_spell(0)
	var s1: SpellResource = book.get_equipped_spell(1)
	if is_instance_valid(slot0_button):
		slot0_button.text = "Slot 1: %s" % (s0.display_name if s0 != null else "Empty")
	if is_instance_valid(slot1_button):
		slot1_button.text = "Slot 2: %s" % (s1.display_name if s1 != null else "Empty")


func _rebuild_spell_list(book: SpellBook) -> void:
	var vp: Viewport = get_viewport()
	var focus_owner: Control = vp.gui_get_focus_owner() if vp != null else null
	var had_list_focus: bool = (
		focus_owner != null
		and is_instance_valid(spell_list_container)
		and spell_list_container.is_ancestor_of(focus_owner)
	)
	_clear_spell_buttons()
	if not is_instance_valid(spell_list_container):
		return

	var eq0: SpellResource = book.get_equipped_spell(0)
	var eq1: SpellResource = book.get_equipped_spell(1)
	var eq0_id: StringName = eq0.id if eq0 != null else &""
	var eq1_id: StringName = eq1.id if eq1 != null else &""

	var focused_btn: Button = null
	for spell_id: StringName in book.get_unlocked_ids():
		var spell: SpellResource = book.get_spell(spell_id)
		if spell == null:
			continue
		var btn: Button = _make_spell_button(spell, true, eq0_id, eq1_id)
		spell_list_container.add_child(btn)
		var cb: Callable = _on_spell_button_pressed.bind(spell.id)
		btn.pressed.connect(cb)
		_spell_bindings.append({"button": btn, "callable": cb})
		if spell.id == selected_spell_id:
			focused_btn = btn

	if had_list_focus and is_instance_valid(focused_btn) and focused_btn.is_visible_in_tree():
		focused_btn.grab_focus()


func _make_spell_button(
	spell: SpellResource,
	_is_unlocked: bool,
	eq0_id: StringName,
	eq1_id: StringName,
) -> Button:
	var btn := Button.new()
	btn.name = "SpellBtn_%s" % String(spell.id)
	btn.custom_minimum_size = Vector2(48.0, 48.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var tags: Array[String] = []
	if spell.id == eq0_id:
		tags.append("Slot 1")
	elif spell.id == eq1_id:
		tags.append("Slot 2")
	if spell.is_fused:
		tags.append("Fused")

	if spell.id == selected_spell_id:
		btn.theme_type_variation = &"TabButtonActive"
	var suffix: String = "  •  %s" % ", ".join(tags) if not tags.is_empty() else ""
	btn.text = "%s%s" % [spell.display_name, suffix]
	return btn


func _clear_spell_buttons() -> void:
	for entry: Dictionary in _spell_bindings:
		var btn: Button = entry.get("button", null) as Button
		var cb: Callable = entry.get("callable", Callable()) as Callable
		if is_instance_valid(btn):
			if cb.is_valid() and btn.pressed.is_connected(cb):
				btn.pressed.disconnect(cb)
			if btn.get_parent() == spell_list_container:
				spell_list_container.remove_child(btn)
			btn.queue_free()
	_spell_bindings.clear()


func _refresh_detail_panel(book: SpellBook) -> void:
	var spell: SpellResource = (
		book.get_spell(selected_spell_id) if selected_spell_id != &"" else null
	)
	if spell == null:
		if is_instance_valid(detail_name_label):
			detail_name_label.text = "No Spell Selected"
		if is_instance_valid(detail_meta_label):
			detail_meta_label.text = ""
		if is_instance_valid(detail_stats_label):
			detail_stats_label.text = "Select a spell to inspect its stats and equip it."
		if is_instance_valid(status_label):
			status_label.text = _status_message
		if is_instance_valid(equip_slot0_button):
			equip_slot0_button.disabled = true
		if is_instance_valid(equip_slot1_button):
			equip_slot1_button.disabled = true
		return

	var unlocked: bool = book.is_unlocked(spell.id)
	var origin: String = "Fused Spell" if spell.is_fused else "Base Spell"
	var state_text: String = "Unlocked" if unlocked else "Locked"
	if is_instance_valid(detail_name_label):
		detail_name_label.text = spell.display_name
	if is_instance_valid(detail_meta_label):
		detail_meta_label.text = (
			"%s | %s | %s" % [String(spell.element).capitalize(), origin, state_text]
		)
	if is_instance_valid(detail_stats_label):
		detail_stats_label.text = (
			"Damage: %.0f | Cooldown: %.2fs | Delivery: %s"
			% [spell.base_damage, spell.cooldown_sec, String(spell.delivery_type).to_upper()]
		)
	if is_instance_valid(status_label):
		if not _status_message.is_empty():
			status_label.text = _status_message
		elif not unlocked:
			status_label.text = "Unlock this spell in Spell Fusion to equip it."
		else:
			status_label.text = ""

	var eq0: SpellResource = book.get_equipped_spell(0)
	var eq1: SpellResource = book.get_equipped_spell(1)
	if is_instance_valid(equip_slot0_button):
		equip_slot0_button.disabled = not unlocked or (eq0 != null and eq0.id == spell.id)
	if is_instance_valid(equip_slot1_button):
		equip_slot1_button.disabled = not unlocked or (eq1 != null and eq1.id == spell.id)


func _sync_display_safe_area() -> void:
	var container: MarginContainer = (
		safe_margin if is_instance_valid(safe_margin) else get_node_or_null("SafeMargin")
		as MarginContainer
	)
	if _is_embedded and is_instance_valid(container):
		SafeAreaHelpers.set_margins(container, MIN_EDGE_MARGIN, 4, MIN_EDGE_MARGIN, 4)
		return
	SafeAreaHelpers.sync_from_display(container, self, MIN_EDGE_MARGIN, true)


func _emit_spell_equipped_events(slot_index: int, spell: SpellResource) -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	_is_emitting_equip = true
	if bus.has_signal(&"spell_equipped") and spell != null:
		Signal(bus, &"spell_equipped").emit(slot_index, spell.clone_deep())
	if bus.has_signal(&"save_requested"):
		Signal(bus, &"save_requested").emit()
	_is_emitting_equip = false


func _control_bindings() -> Array[Array]:
	var bindings: Array[Array] = []
	if is_instance_valid(slot0_button):
		bindings.append([slot0_button.pressed, _on_active_slot_pressed.bind(0)])
	if is_instance_valid(slot1_button):
		bindings.append([slot1_button.pressed, _on_active_slot_pressed.bind(1)])
	if is_instance_valid(equip_slot0_button):
		bindings.append([equip_slot0_button.pressed, _on_equip_slot0_pressed])
	if is_instance_valid(equip_slot1_button):
		bindings.append([equip_slot1_button.pressed, _on_equip_slot1_pressed])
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


func _event_bindings() -> Array[Array]:
	return [
		[&"save_loaded", _on_save_loaded],
		[&"spell_fused", _on_spell_fused],
		[&"spell_equipped", _on_external_spell_equipped],
	]


func _connect_events() -> void:
	var bus: Node = _get_event_bus()
	if bus == null:
		return
	for pair: Array in _event_bindings():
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
	for pair: Array in _event_bindings():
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


func _button_for_slot(slot_index: int) -> Button:
	if slot_index == 0:
		return slot0_button
	if slot_index == 1:
		return slot1_button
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


func _on_spell_button_pressed(spell_id: StringName) -> void:
	select_spell(spell_id)


func _on_active_slot_pressed(slot_index: int) -> void:
	var book: SpellBook = _ensure_spell_book()
	var eq: SpellResource = book.get_equipped_spell(slot_index)
	if eq != null:
		select_spell(eq.id)


func _on_equip_slot0_pressed() -> void:
	equip_spell_to_slot(0)


func _on_equip_slot1_pressed() -> void:
	equip_spell_to_slot(1)


func _on_save_loaded(profile: Dictionary) -> void:
	apply_save_dictionary(profile)


func _on_spell_fused(result_spell: SpellResource, _currency_spent: int) -> void:
	if result_spell == null or not result_spell.is_valid():
		return
	var book: SpellBook = _ensure_spell_book()
	book.register_spell(result_spell)
	book.unlock_spell(result_spell.id)
	refresh_ui()


func _on_external_spell_equipped(slot_index: int, spell: SpellResource) -> void:
	if _is_emitting_equip or spell == null or not spell.is_valid():
		return
	var book: SpellBook = _ensure_spell_book()
	book.register_spell(spell)
	book.unlock_spell(spell.id)
	book.equip_spell_to_slot(slot_index, spell.id)
	refresh_ui()
