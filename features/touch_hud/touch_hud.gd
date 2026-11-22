class_name TouchHUD
extends CanvasLayer

## Landscape mobile HUD mounting Godot 4.7 VirtualJoystick and right-hand action buttons.

signal virtual_axis_changed(axis: float)
signal jump_requested
signal dodge_requested

const MIN_EDGE_MARGIN: int = 16

var _bound_player: Node = null
var _bound_caster: Node = null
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
	set_process(false)
	refresh_spell_buttons()


func _process(_delta: float) -> void:
	if not is_instance_valid(_bound_caster):
		set_process(false)
		return
	var active_cd: bool = refresh_spell_buttons()
	if not active_cd:
		set_process(false)


func _exit_tree() -> void:
	virtual_axis_changed.emit(0.0)
	_unbind_player()
	_bound_caster = null
	_disconnect_controls()
	_cleanup_button_tweens()


func bind_spell_caster(caster: Node) -> void:
	_bound_caster = caster
	var active_cd: bool = refresh_spell_buttons()
	set_process(active_cd)


func refresh_spell_buttons() -> bool:
	var has_caster: bool = is_instance_valid(_bound_caster)
	var active_0: bool = _update_spell_button(spell1_button, has_caster, 0, "Spell 1")
	var active_1: bool = _update_spell_button(spell2_button, has_caster, 1, "Spell 2")
	return active_0 or active_1


func _update_spell_button(
	btn: Button, has_caster: bool, slot_index: int, fallback_label: String
) -> bool:
	if not is_instance_valid(btn):
		return false
	if not has_caster:
		if btn.text != fallback_label:
			btn.text = fallback_label
		if btn.modulate != Color.WHITE:
			btn.modulate = Color.WHITE
		if btn.disabled:
			btn.disabled = false
		return false
	var spell_name: String = ""
	if _bound_caster.has_method(&"get_equipped_spell_name"):
		spell_name = String(_bound_caster.call(&"get_equipped_spell_name", slot_index))
	var is_empty: bool = spell_name.is_empty()
	var base_name: String = fallback_label if is_empty else spell_name
	var cd: float = 0.0
	if _bound_caster.has_method(&"get_remaining_cooldown"):
		cd = maxf(float(_bound_caster.call(&"get_remaining_cooldown", slot_index)), 0.0)
	var target_text: String = base_name
	var target_mod: Color = Color.WHITE
	var has_cd: bool = cd > 0.05
	if has_cd:
		target_text = "%s\n%.1fs" % [base_name, cd]
		target_mod = Color(0.75, 0.78, 0.85, 0.85)
	if btn.text != target_text:
		btn.text = target_text
	if btn.modulate != target_mod:
		btn.modulate = target_mod
	if btn.disabled != is_empty:
		btn.disabled = is_empty
	return has_cd or cd > 0.0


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
	SafeAreaHelpers.apply_to_margin_container(
		_get_safe_area_root(), MIN_EDGE_MARGIN, viewport_size, safe_rect, window_size
	)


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
	SafeAreaHelpers.sync_from_display(_get_safe_area_root(), self, MIN_EDGE_MARGIN, false)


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
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var bus: Node = (
		tree.root.get_node_or_null("GameEvents") if tree != null and tree.root != null else null
	)
	if bus != null and bus.has_signal(&"spell_cast"):
		var cast_sig := Signal(bus, &"spell_cast")
		if not cast_sig.is_connected(_on_spell_cast):
			cast_sig.connect(_on_spell_cast)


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
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var bus: Node = (
		tree.root.get_node_or_null("GameEvents") if tree != null and tree.root != null else null
	)
	if bus != null and bus.has_signal(&"spell_cast"):
		var cast_sig := Signal(bus, &"spell_cast")
		if cast_sig.is_connected(_on_spell_cast):
			cast_sig.disconnect(_on_spell_cast)


func _on_spell_cast(_spell: SpellResource) -> void:
	if is_instance_valid(_bound_caster):
		var active_cd: bool = refresh_spell_buttons()
		set_process(active_cd)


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
