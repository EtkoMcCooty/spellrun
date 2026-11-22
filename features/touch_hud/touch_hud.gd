class_name TouchHUD
extends CanvasLayer

## Landscape mobile HUD mounting Godot 4.7 VirtualJoystick and right-hand action buttons.

signal virtual_axis_changed(axis: float)
signal jump_requested
signal dodge_requested

const MIN_EDGE_MARGIN: int = 16

var _bound_player: Node = null
var _bound_caster: SpellCaster = null
var _bound_viewport: Viewport = null
var _button_tweens: Dictionary[int, Tween] = {}
var _spell1_cb: Callable = _on_spell_pressed.bind(0)
var _spell2_cb: Callable = _on_spell_pressed.bind(1)

@onready var safe_area_root: MarginContainer = $SafeAreaRoot
@onready var move_joystick: VirtualJoystick = $SafeAreaRoot/HUDLayout/MoveJoystick
@onready var jump_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/JumpButton
@onready var dodge_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/DodgeButton
@onready var spell1_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/Spell1Button
@onready var spell2_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/Spell2Button


func _enter_tree() -> void:
	if is_node_ready():
		_connect_controls()
		_sync_display_safe_area()


func _ready() -> void:
	_connect_controls()
	_sync_display_safe_area()
	refresh_spell_buttons()


func _process(_delta: float) -> void:
	if is_instance_valid(_bound_caster):
		refresh_spell_buttons()


func _exit_tree() -> void:
	virtual_axis_changed.emit(0.0)
	_unbind_player()
	_bound_caster = null
	_disconnect_controls()
	_cleanup_button_tweens()


func bind_spell_caster(caster: SpellCaster) -> void:
	_bound_caster = caster
	refresh_spell_buttons()


func refresh_spell_buttons() -> void:
	var book: SpellBook = _bound_caster.spell_book if is_instance_valid(_bound_caster) else null
	_update_spell_button(spell1_button, book, 0, "Spell 1")
	_update_spell_button(spell2_button, book, 1, "Spell 2")


func _update_spell_button(
	btn: Button, book: SpellBook, slot_index: int, fallback_label: String
) -> void:
	if not is_instance_valid(btn):
		return
	if book == null:
		btn.text = fallback_label
		btn.disabled = false
		return
	var spell: SpellResource = book.get_equipped_spell(slot_index)
	var base_name: String = spell.display_name if spell != null else fallback_label
	var cd: float = book.get_remaining_cooldown(slot_index)
	if cd > 0.05:
		btn.text = "%s\n%.1fs" % [base_name, cd]
		btn.modulate = Color(0.75, 0.78, 0.85, 0.85)
	else:
		btn.text = base_name
		btn.modulate = Color.WHITE


func bind_player(player: Node) -> void:
	if _bound_player == player and is_instance_valid(player):
		return
	_unbind_player()
	if not is_instance_valid(player):
		return
	_bound_player = player
	if player.has_method(&"set_virtual_axis"):
		var axis_cb := Callable(player, &"set_virtual_axis")
		if not virtual_axis_changed.is_connected(axis_cb):
			virtual_axis_changed.connect(axis_cb)
	if player.has_method(&"request_jump"):
		var jump_cb := Callable(player, &"request_jump")
		if not jump_requested.is_connected(jump_cb):
			jump_requested.connect(jump_cb)
	if player.has_method(&"request_dodge"):
		var dodge_cb := Callable(player, &"request_dodge")
		if not dodge_requested.is_connected(dodge_cb):
			dodge_requested.connect(dodge_cb)


func set_virtual_axis(axis: float) -> void:
	virtual_axis_changed.emit(axis)


func apply_safe_area_margins(
	viewport_size: Vector2i, safe_rect: Rect2i, window_size: Vector2i = Vector2i.ZERO
) -> void:
	var container: MarginContainer = _get_safe_area_root()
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


func _unbind_player() -> void:
	if is_instance_valid(_bound_player):
		virtual_axis_changed.emit(0.0)
		var axis_cb := Callable(_bound_player, &"set_virtual_axis")
		if virtual_axis_changed.is_connected(axis_cb):
			virtual_axis_changed.disconnect(axis_cb)
		var jump_cb := Callable(_bound_player, &"request_jump")
		if jump_requested.is_connected(jump_cb):
			jump_requested.disconnect(jump_cb)
		var dodge_cb := Callable(_bound_player, &"request_dodge")
		if dodge_requested.is_connected(dodge_cb):
			dodge_requested.disconnect(dodge_cb)
	_bound_player = null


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


func _get_safe_area_root() -> MarginContainer:
	if is_instance_valid(safe_area_root):
		return safe_area_root
	return get_node_or_null("SafeAreaRoot") as MarginContainer


func _control_bindings() -> Array[Array]:
	var bindings: Array[Array] = []
	if is_instance_valid(jump_button):
		bindings.append([jump_button.pressed, _on_jump_pressed])
	if is_instance_valid(dodge_button):
		bindings.append([dodge_button.pressed, _on_dodge_pressed])
	if is_instance_valid(spell1_button):
		bindings.append([spell1_button.pressed, _spell1_cb])
	if is_instance_valid(spell2_button):
		bindings.append([spell2_button.pressed, _spell2_cb])
	if is_instance_valid(move_joystick):
		bindings.append([move_joystick.released, _on_joystick_released])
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


func _pop_button(btn: Control) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	var btn_id: int = btn.get_instance_id()
	var prev_tw: Tween = _button_tweens.get(btn_id, null)
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
	btn.offset_transform_enabled = true
	btn.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	btn.offset_transform_scale = Vector2(1.12, 0.90)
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
		var obj: Object = instance_from_id(btn_id)
		if obj is Control and is_instance_valid(obj):
			(obj as Control).offset_transform_scale = Vector2.ONE
	_button_tweens.clear()


func _on_joystick_released(_input_vector: Vector2) -> void:
	set_virtual_axis(0.0)


func _on_jump_pressed() -> void:
	_pop_button(jump_button)
	jump_requested.emit()


func _on_dodge_pressed() -> void:
	_pop_button(dodge_button)
	dodge_requested.emit()


func _on_spell_pressed(slot_index: int) -> void:
	var btn: Control = spell1_button if slot_index == 0 else spell2_button
	_pop_button(btn)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus != null and bus.has_signal(&"spell_cast_requested"):
		Signal(bus, &"spell_cast_requested").emit(slot_index)
