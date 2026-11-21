extends TestSuite


func _create_floor_arena(tree: SceneTree) -> Dictionary:
	var arena := Node2D.new()
	var floor_body := StaticBody2D.new()
	floor_body.position = Vector2(0.0, 200.0)
	var floor_shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(1600.0, 40.0)
	floor_shape.shape = rect
	floor_body.add_child(floor_shape)
	arena.add_child(floor_body)

	var player_scene: PackedScene = load("res://features/player/player_mage.tscn")
	var player: PlayerMage = (
		player_scene.instantiate() as PlayerMage if player_scene != null else null
	)
	if player != null:
		player.position = Vector2(0.0, 140.0)
		arena.add_child(player)
	tree.root.add_child(arena)
	return {"arena": arena, "player": player, "scene": player_scene}


func _wait_for_floor(tree: SceneTree, player: PlayerMage, max_frames: int = 60) -> bool:
	for _i: int in range(max_frames):
		await tree.physics_frame
		if player.is_on_floor():
			return true
	return false


func _step_physics_frames(tree: SceneTree, count: int) -> void:
	for _i: int in range(count):
		await tree.physics_frame


func test_mage_spritesheet_asset_and_player_scene_load() -> bool:
	var tex: Texture2D = load("res://assets/sprites/mage_spritesheet.png")
	assert_not_null(tex, "Blender mage_spritesheet.png loads as Texture2D")
	if tex != null:
		assert_eq(tex.get_width(), 256, "mage_spritesheet width is 256px (4x64)")
		assert_eq(tex.get_height(), 64, "mage_spritesheet height is 64px")

	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ctx: Dictionary = _create_floor_arena(tree)
	var arena: Node2D = ctx["arena"] as Node2D
	var player_scene: PackedScene = ctx["scene"] as PackedScene
	var player: PlayerMage = ctx["player"] as PlayerMage
	assert_not_null(player_scene, "player_mage.tscn loads cleanly")
	assert_not_null(player, "player_mage.tscn root is PlayerMage (CharacterBody2D)")
	if player != null:
		assert_not_null(
			player.get_node_or_null("CollisionShape2D"),
			"PlayerMage includes CollisionShape2D child",
		)
		var pivot: Node2D = player.get_node_or_null("VisualPivot") as Node2D
		assert_not_null(pivot, "PlayerMage includes VisualPivot Node2D for squash/stretch")
		var sprite: Sprite2D = player.get_node_or_null("VisualPivot/Sprite2D") as Sprite2D
		assert_not_null(sprite, "PlayerMage includes VisualPivot/Sprite2D")
		if sprite != null:
			assert_eq(sprite.hframes, 4, "Sprite2D configures 4 horizontal animation frames")
			assert_eq(sprite.vframes, 1, "Sprite2D configures 1 vertical row")
			assert_eq(sprite.texture, tex, "Sprite2D binds Blender mage_spritesheet.png")
		assert_true(
			player.get_node_or_null("ShakeCamera2D") is ShakeCamera2D,
			"PlayerMage mounts ShakeCamera2D child",
		)
	arena.queue_free()
	await tree.process_frame
	return true


func test_player_horizontal_movement_jump_and_landing_on_floor() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ctx: Dictionary = _create_floor_arena(tree)
	var arena: Node2D = ctx["arena"] as Node2D
	var player: PlayerMage = ctx["player"] as PlayerMage

	var grounded: bool = await _wait_for_floor(tree, player, 60)
	assert_true(grounded, "PlayerMage falls under gravity and lands on StaticBody2D floor")

	var pivot: Node2D = player.get_node("VisualPivot") as Node2D
	var sprite: Sprite2D = player.get_node("VisualPivot/Sprite2D") as Sprite2D
	assert_eq(player.scale, Vector2.ONE, "CharacterBody2D root scale remains Vector2.ONE")
	assert_ne(pivot.scale, Vector2.ONE, "Landing applies squash/stretch pop to VisualPivot")

	# Run right
	player.set_virtual_axis(1.0)
	await _step_physics_frames(tree, 10)
	assert_true(player.velocity.x > 0.0, "Running right accelerates positive velocity.x")
	assert_eq(player.facing_direction, 1, "Running right sets facing_direction = 1")
	assert_eq(player.current_state, PlayerMage.State.RUN, "Running enters State.RUN")
	assert_false(sprite.flip_h, "Facing right keeps Sprite2D unflipped")
	assert_eq(sprite.frame, 1, "Running selects Run frame (1)")

	# Run left
	player.set_virtual_axis(-1.0)
	await _step_physics_frames(tree, 16)
	assert_true(player.velocity.x < 0.0, "Running left accelerates negative velocity.x")
	assert_eq(player.facing_direction, -1, "Running left sets facing_direction = -1")
	assert_true(sprite.flip_h, "Facing left flips Sprite2D horizontally")

	# Come to rest
	player.set_virtual_axis(0.0)
	await _step_physics_frames(tree, 30)
	assert_approx(player.velocity.x, 0.0, 0.01, "Friction stops horizontal motion cleanly")
	assert_eq(player.current_state, PlayerMage.State.IDLE, "Resting returns to State.IDLE")
	assert_eq(sprite.frame, 0, "Idle selects Idle frame (0)")

	# Jump while grounded vs rejected mid-air
	assert_true(player.request_jump(), "request_jump succeeds when grounded")
	assert_true(player.velocity.y < 0.0, "Jump applies upward velocity.y")
	await _step_physics_frames(tree, 2)
	assert_eq(player.current_state, PlayerMage.State.JUMP, "Ascending selects State.JUMP")
	assert_eq(sprite.frame, 2, "Jumping selects Jump frame (2)")
	assert_false(player.request_jump(), "Double-jump mid-air is rejected")

	arena.queue_free()
	await tree.process_frame
	return true


func test_player_dodge_dash_cooldown_and_stats_sync() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ctx: Dictionary = _create_floor_arena(tree)
	var arena: Node2D = ctx["arena"] as Node2D
	var player: PlayerMage = ctx["player"] as PlayerMage
	await _wait_for_floor(tree, player, 60)

	player.set_virtual_axis(1.0)
	await _step_physics_frames(tree, 2)
	assert_true(player.request_dodge(), "request_dodge succeeds when cooldown is ready")
	assert_eq(player.current_state, PlayerMage.State.DODGE, "Dodge enters State.DODGE")
	assert_true(
		absf(player.velocity.x) >= player.dodge_speed - 0.1,
		"Dodge applies burst dodge_speed velocity",
	)
	var sprite: Sprite2D = player.get_node("VisualPivot/Sprite2D") as Sprite2D
	assert_eq(sprite.frame, 3, "Dodging selects Dodge frame (3)")
	assert_false(player.request_dodge(), "Second dodge during cooldown is blocked")

	var cooldown_frames: int = (
		int(ceil((player.dodge_duration_sec + player.dodge_cooldown_sec) * 60.0)) + 4
	)
	await _step_physics_frames(tree, cooldown_frames)
	assert_true(player.request_dodge(), "Dodge re-enables after cooldown expires")

	player.set_virtual_axis(0.0)
	player.apply_knockback(player.global_position + Vector2(120.0, 0.0), 260.0, -110.0)
	assert_true(player.velocity.x < 0.0, "Knockback pushes mage away from rightwards source")
	assert_true(player.velocity.y < 0.0, "Knockback applies upward lift")
	assert_ne(player.current_state, PlayerMage.State.DODGE, "Knockback cancels active dodge")

	var bus: Node = tree.root.get_node_or_null("GameEvents")
	assert_not_null(bus, "GameEvents available for stats_recalculated sync")
	if bus != null:
		var high_stats := MageStats.new()
		high_stats.max_health = 160
		high_stats.spell_power = 30.0
		Signal(bus, &"stats_recalculated").emit(high_stats)
		assert_eq(player.current_stats.max_health, 160, "PlayerMage syncs updated max_health")
		player.current_health = 160

		var low_stats := MageStats.new()
		low_stats.max_health = 80
		Signal(bus, &"stats_recalculated").emit(low_stats)
		assert_eq(player.current_health, 80, "PlayerMage clamps current_health to new max_health")

	arena.queue_free()
	await tree.process_frame
	return true


func test_touch_hud_layout_safe_area_and_player_binding() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var hud_scene: PackedScene = load("res://features/touch_hud/touch_hud.tscn")
	assert_not_null(hud_scene, "touch_hud.tscn loads cleanly")
	if hud_scene == null:
		return true

	# Verify responsive containment across two landscape aspect ratios (16:9 and ultrawide).
	var sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1536, 720)]
	for vp_size: Vector2i in sizes:
		var vp := SubViewport.new()
		vp.size = vp_size
		tree.root.add_child(vp)
		var hud: TouchHUD = hud_scene.instantiate() as TouchHUD
		vp.add_child(hud)
		await tree.process_frame
		await tree.process_frame

		var safe_root: MarginContainer = hud.get_node("SafeAreaRoot") as MarginContainer
		var screen_rect := Rect2(Vector2.ZERO, Vector2(vp_size))
		for node: Node in safe_root.find_children("*", "Control", true, false):
			var ctrl: Control = node as Control
			if ctrl.is_visible_in_tree():
				assert_true(
					screen_rect.encloses(ctrl.get_global_rect()),
					"HUD control %s fits inside %s" % [ctrl.name, vp_size],
				)
		vp.queue_free()
		await tree.process_frame

	# Verify safe-area inset margins & button/joystick player binding.
	var ctx: Dictionary = _create_floor_arena(tree)
	var arena: Node2D = ctx["arena"] as Node2D
	var player: PlayerMage = ctx["player"] as PlayerMage
	var live_hud: TouchHUD = hud_scene.instantiate() as TouchHUD
	arena.add_child(live_hud)
	await _wait_for_floor(tree, player, 60)

	var joystick: Node = live_hud.get_node_or_null("SafeAreaRoot/HUDLayout/MoveJoystick")
	assert_true(joystick is VirtualJoystick, "MoveJoystick uses Godot 4.7 native VirtualJoystick")

	live_hud.apply_safe_area_margins(Vector2i(1280, 720), Rect2i(48, 24, 1184, 672))
	var margin_root: MarginContainer = live_hud.get_node("SafeAreaRoot") as MarginContainer
	assert_eq(margin_root.get_theme_constant("margin_left"), 48, "safe-area left margin applied")
	assert_eq(margin_root.get_theme_constant("margin_right"), 48, "safe-area right margin applied")
	assert_eq(margin_root.get_theme_constant("margin_top"), 24, "safe-area top margin applied")
	assert_eq(
		margin_root.get_theme_constant("margin_bottom"), 24, "safe-area bottom margin applied"
	)

	live_hud.bind_player(player)
	live_hud.set_virtual_axis(-1.0)
	await _step_physics_frames(tree, 2)
	assert_eq(player.facing_direction, -1, "HUD virtual axis steers bound PlayerMage")

	var jump_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/JumpButton") as Button
	)
	jump_btn.pressed.emit()
	assert_true(player.velocity.y < 0.0, "JumpButton triggers PlayerMage.request_jump()")

	var dodge_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/DodgeButton") as Button
	)
	dodge_btn.pressed.emit()
	assert_eq(
		player.current_state,
		PlayerMage.State.DODGE,
		"DodgeButton triggers PlayerMage.request_dodge()",
	)

	var bus: Node = tree.root.get_node_or_null("GameEvents")
	var cast_slots: Array[int] = []
	var on_cast := func(slot_index: int) -> void: cast_slots.append(slot_index)
	if bus != null:
		Signal(bus, &"spell_cast_requested").connect(on_cast)
	var spell1_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/Spell1Button") as Button
	)
	var spell2_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/Spell2Button") as Button
	)
	spell1_btn.pressed.emit()
	spell2_btn.pressed.emit()
	if bus != null and Signal(bus, &"spell_cast_requested").is_connected(on_cast):
		Signal(bus, &"spell_cast_requested").disconnect(on_cast)
	assert_eq(cast_slots, [0, 1], "Spell buttons emit spell_cast_requested for slots 0 and 1")

	arena.queue_free()
	await tree.process_frame
	return true
