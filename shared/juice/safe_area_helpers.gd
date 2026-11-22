class_name SafeAreaHelpers
extends RefCounted

## Shared landscape safe-area projection helper for HUD and Control containers.


static func apply_to_margin_container(
	container: MarginContainer,
	min_edge_margin: int,
	viewport_size: Vector2i,
	safe_rect: Rect2i,
	window_size: Vector2i = Vector2i.ZERO,
) -> void:
	if not is_instance_valid(container):
		return
	var base_pad: int = maxi(min_edge_margin, 0)
	if viewport_size.x <= 0 or viewport_size.y <= 0:
		set_margins(container, base_pad, base_pad, base_pad, base_pad)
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
		set_margins(container, base_pad, base_pad, base_pad, base_pad)
		return

	var left_pad: int = mini(maxi(clipped.position.x, base_pad), maxi(viewport_size.x - 1, 0))
	var top_pad: int = mini(maxi(clipped.position.y, base_pad), maxi(viewport_size.y - 1, 0))
	var right_pad: int = mini(
		maxi(viewport_size.x - clipped.end.x, base_pad),
		maxi(viewport_size.x - left_pad - 1, 0),
	)
	var bottom_pad: int = mini(
		maxi(viewport_size.y - clipped.end.y, base_pad),
		maxi(viewport_size.y - top_pad - 1, 0),
	)
	set_margins(container, left_pad, top_pad, right_pad, bottom_pad)


static func sync_from_display(
	container: MarginContainer,
	owner_node: Node,
	min_edge_margin: int,
	skip_when_control_child: bool = false,
) -> void:
	if not is_instance_valid(container) or not is_instance_valid(owner_node):
		return
	var vp: Viewport = owner_node.get_viewport()
	if vp == null:
		return
	var vp_size := Vector2i(vp.get_visible_rect().size)
	if skip_when_control_child and owner_node.get_parent() is Control:
		set_margins(container, min_edge_margin, min_edge_margin, min_edge_margin, min_edge_margin)
		return
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0 or vp_size.x <= 0 or vp_size.y <= 0:
		apply_to_margin_container(
			container, min_edge_margin, vp_size, Rect2i(Vector2i.ZERO, vp_size)
		)
		return
	var win_pos: Vector2i = DisplayServer.window_get_position()
	var win_rect := Rect2i(win_pos, win_size)
	var raw_safe: Rect2i = DisplayServer.get_display_safe_area()
	var local_clipped: Rect2i = win_rect.intersection(raw_safe)
	if local_clipped.size.x <= 0 or local_clipped.size.y <= 0:
		apply_to_margin_container(
			container, min_edge_margin, vp_size, Rect2i(Vector2i.ZERO, vp_size)
		)
		return
	var local_safe := Rect2i(local_clipped.position - win_pos, local_clipped.size)
	apply_to_margin_container(container, min_edge_margin, vp_size, local_safe, win_size)


static func set_margins(
	container: MarginContainer, left_px: int, top_px: int, right_px: int, bottom_px: int
) -> void:
	container.add_theme_constant_override("margin_left", left_px)
	container.add_theme_constant_override("margin_top", top_px)
	container.add_theme_constant_override("margin_right", right_px)
	container.add_theme_constant_override("margin_bottom", bottom_px)
