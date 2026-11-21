class_name TouchHUD
extends CanvasLayer

## Landscape mobile HUD mounting Godot 4.7 VirtualJoystick and right-hand action buttons.

const MIN_EDGE_MARGIN: int = 16

var _bound_player: PlayerMage = null
var _button_tweens: Dictionary[int, Tween] = {}

@onready var safe_area_root: MarginContainer = $SafeAreaRoot
@onready var move_joystick: VirtualJoystick = $SafeAreaRoot/HUDLayout/MoveJoystick
@onready var jump_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/JumpButton
@onready var dodge_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/DodgeButton
@onready var spell1_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/Spell1Button
@onready var spell2_button: Button = $SafeAreaRoot/HUDLayout/ActionButtons/Spell2Button


func _ready() -> void:
	_connect_controls()
	_sync_display_safe_area()


func _exit_tree() -> void:
	_disconnect_controls()


func bind_player(player: PlayerMage) -> void:
	_bound_player = player


func set_virtual_axis(axis: float) -> void:
	if is_instance_valid(_bound_player):
		_bound_player.set_virtual_axis(axis)


func apply_safe_area_margins(viewport_size: Vector2i, safe_rect: Rect2i) -> void:
	var container: MarginContainer = _get_safe_area_root()
	if container == null:
		return
	if viewport_size.x <= 0 or viewport_size.y <= 0:
		_set_margins(container, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN)
		return
	if safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		_set_margins(container, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN, MIN_EDGE_MARGIN)
		return

	var left_pad: int = maxi(safe_rect.position.x, MIN_EDGE_MARGIN)
	var top_pad: int = maxi(safe_rect.position.y, MIN_EDGE_MARGIN)
	var right_pad: int = maxi(viewport_size.x - safe_rect.end.x, MIN_EDGE_MARGIN)
	var bottom_pad: int = maxi(viewport_size.y - safe_rect.end.y, MIN_EDGE_MARGIN)
	_set_margins(container, left_pad, top_pad, right_pad, bottom_pad)


func _sync_display_safe_area() -> void:
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var vp_size := Vector2i(vp.get_visible_rect().size)
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	apply_safe_area_margins(vp_size, safe_rect)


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


func _connect_controls() -> void:
	if is_instance_valid(jump_button) and not jump_button.pressed.is_connected(_on_jump_pressed):
		jump_button.pressed.connect(_on_jump_pressed)
	if is_instance_valid(dodge_button) and not dodge_button.pressed.is_connected(_on_dodge_pressed):
		dodge_button.pressed.connect(_on_dodge_pressed)
	if is_instance_valid(spell1_button):
		var spell1_cb := _on_spell_pressed.bind(0)
		if not spell1_button.pressed.is_connected(spell1_cb):
			spell1_button.pressed.connect(spell1_cb)
	if is_instance_valid(spell2_button):
		var spell2_cb := _on_spell_pressed.bind(1)
		if not spell2_button.pressed.is_connected(spell2_cb):
			spell2_button.pressed.connect(spell2_cb)
	if is_instance_valid(move_joystick):
		if not move_joystick.released.is_connected(_on_joystick_released):
			move_joystick.released.connect(_on_joystick_released)


func _disconnect_controls() -> void:
	if is_instance_valid(jump_button) and jump_button.pressed.is_connected(_on_jump_pressed):
		jump_button.pressed.disconnect(_on_jump_pressed)
	if is_instance_valid(dodge_button) and dodge_button.pressed.is_connected(_on_dodge_pressed):
		dodge_button.pressed.disconnect(_on_dodge_pressed)
	if (
		is_instance_valid(move_joystick)
		and move_joystick.released.is_connected(_on_joystick_released)
	):
		move_joystick.released.disconnect(_on_joystick_released)


func _pop_button(btn: Control) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	var btn_id: int = btn.get_instance_id()
	var prev_tw: Tween = _button_tweens.get(btn_id, null)
	if prev_tw != null and prev_tw.is_valid():
		prev_tw.kill()
	btn.pivot_offset = btn.size * 0.5
	btn.scale = Vector2(1.12, 0.90)
	var tw: Tween = btn.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	_button_tweens[btn_id] = tw


func _on_joystick_released(_input_vector: Vector2) -> void:
	set_virtual_axis(0.0)


func _on_jump_pressed() -> void:
	_pop_button(jump_button)
	if is_instance_valid(_bound_player):
		_bound_player.request_jump()


func _on_dodge_pressed() -> void:
	_pop_button(dodge_button)
	if is_instance_valid(_bound_player):
		_bound_player.request_dodge()


func _on_spell_pressed(slot_index: int) -> void:
	var btn: Control = spell1_button if slot_index == 0 else spell2_button
	_pop_button(btn)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var bus: Node = tree.root.get_node_or_null("GameEvents")
	if bus != null and bus.has_signal(&"spell_cast_requested"):
		Signal(bus, &"spell_cast_requested").emit(slot_index)
