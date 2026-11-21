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


func _load_hud_scene() -> PackedScene:
	return load("res://features/touch_hud/touch_hud.tscn") as PackedScene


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
	if player == null:
		arena.queue_free()
		await tree.process_frame
		return true

	assert_not_null(
		player.get_node_or_null("CollisionShape2D"),
		"PlayerMage includes CollisionShape2D child",
	)
	var pivot: Node2D = player.get_node_or_null("VisualPivot") as Node2D
	assert_not_null(pivot, "PlayerMage includes VisualPivot Node2D for squash/stretch")
	if pivot != null:
		assert_eq(
			pivot.position,
			Vector2(0.0, 24.0),
			"VisualPivot anchors at mage feet (0, 24)",
		)
	var sprite: Sprite2D = player.get_node_or_null("VisualPivot/Sprite2D") as Sprite2D
	assert_not_null(sprite, "PlayerMage includes VisualPivot/Sprite2D")
	if sprite != null:
		assert_eq(
			sprite.position,
			Vector2(0.0, -24.0),
			"Sprite2D offsets (0, -24) under feet-anchored VisualPivot",
		)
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
	assert_not_null(player, "PlayerMage instantiated for movement test")
	if player == null:
		arena.queue_free()
		await tree.process_frame
		return true

	var grounded: bool = await _wait_for_floor(tree, player, 60)
	assert_true(grounded, "PlayerMage falls under gravity and lands on StaticBody2D floor")

	var pivot: Node2D = player.get_node("VisualPivot") as Node2D
	var sprite: Sprite2D = player.get_node("VisualPivot/Sprite2D") as Sprite2D
	assert_eq(player.scale, Vector2.ONE, "CharacterBody2D root scale remains Vector2.ONE")
	assert_ne(pivot.scale, Vector2.ONE, "Landing applies squash/stretch pop to VisualPivot")

	# Run right via virtual axis
	player.set_virtual_axis(1.0)
	await _step_physics_frames(tree, 10)
	assert_true(player.velocity.x > 0.0, "Running right accelerates positive velocity.x")
	assert_eq(player.facing_direction, 1, "Running right sets facing_direction = 1")
	assert_eq(player.current_state, PlayerMage.State.RUN, "Running enters State.RUN")
	assert_false(sprite.flip_h, "Facing right keeps Sprite2D unflipped")
	assert_eq(sprite.frame, 1, "Running selects Run frame (1)")

	# Run left via virtual axis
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

	# Keyboard / action path via Input.action_press and Input.action_release
	Input.action_press(&"move_right")
	await _step_physics_frames(tree, 6)
	Input.action_release(&"move_right")
	assert_true(player.velocity.x > 0.0, "Input action move_right steers PlayerMage right")
	assert_eq(player.facing_direction, 1, "Input action move_right faces right")
	await _step_physics_frames(tree, 30)
	assert_approx(player.velocity.x, 0.0, 0.01, "Releasing move_right returns velocity to rest")

	# Jump while grounded vs same-tick duplicate & mid-air apex fall transition
	assert_true(player.request_jump(), "request_jump succeeds when grounded")
	assert_false(
		player.request_jump(),
		"Same-tick duplicate request_jump before move_and_slide is rejected",
	)
	assert_true(player.velocity.y < 0.0, "Jump applies upward velocity.y")
	await _step_physics_frames(tree, 2)
	assert_eq(player.current_state, PlayerMage.State.JUMP, "Ascending selects State.JUMP")
	assert_eq(sprite.frame, 2, "Jumping selects Jump frame (2)")
	assert_false(player.request_jump(), "Double-jump mid-air is rejected")

	var reached_fall: bool = false
	for _i: int in range(60):
		await tree.physics_frame
		if not player.is_on_floor() and player.velocity.y >= 0.0:
			reached_fall = player.current_state == PlayerMage.State.FALL
			if reached_fall:
				break
	assert_true(reached_fall, "Descending mid-air transitions into State.FALL")

	arena.queue_free()
	await tree.process_frame
	return true


func test_player_dodge_dash_cooldown_and_stats_sync() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ctx: Dictionary = _create_floor_arena(tree)
	var arena: Node2D = ctx["arena"] as Node2D
	var player: PlayerMage = ctx["player"] as PlayerMage
	assert_not_null(player, "PlayerMage instantiated for dodge/stats test")
	if player == null:
		arena.queue_free()
		await tree.process_frame
		return true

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
		high_stats.max_health = 999
		high_stats.spell_power = 999.0
		assert_eq(
			player.current_stats.max_health,
			160,
			"PlayerMage syncs and isolates updated max_health via clone_deep",
		)
		assert_approx(
			player.current_stats.spell_power,
			30.0,
			0.001,
			"PlayerMage isolates synced spell_power from caller mutation",
		)
		player.current_health = 160

		var low_stats := MageStats.new()
		low_stats.max_health = 80
		Signal(bus, &"stats_recalculated").emit(low_stats)
		assert_eq(player.current_health, 80, "PlayerMage clamps current_health to new max_health")

		var corrupt_stats := MageStats.new()
		corrupt_stats.max_health = -10
		corrupt_stats.spell_power = NAN
		corrupt_stats.defence = -5.0
		corrupt_stats.cast_speed_multiplier = INF
		Signal(bus, &"stats_recalculated").emit(corrupt_stats)
		assert_eq(player.current_stats.max_health, 1, "Corrupt negative max_health clamps to 1")
		assert_approx(
			player.current_stats.spell_power,
			0.0,
			0.001,
			"NaN spell_power sanitises to 0.0",
		)
		assert_approx(
			player.current_stats.defence,
			0.0,
			0.001,
			"Negative defence clamps to 0.0",
		)
		assert_approx(
			player.current_stats.cast_speed_multiplier,
			1.0,
			0.001,
			"Infinite cast_speed_multiplier sanitises to 1.0",
		)
		assert_eq(player.current_health, 1, "current_health clamps to sanitised max_health")

	arena.queue_free()
	await tree.process_frame
	return true


func test_player_input_and_delta_safety_guards() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var ctx: Dictionary = _create_floor_arena(tree)
	var arena: Node2D = ctx["arena"] as Node2D
	var player: PlayerMage = ctx["player"] as PlayerMage
	assert_not_null(player, "PlayerMage instantiated for safety guard test")
	if player == null:
		arena.queue_free()
		await tree.process_frame
		return true

	await _wait_for_floor(tree, player, 60)

	# Virtual axis clamping and non-finite rejection
	player.set_virtual_axis(3.0)
	await _step_physics_frames(tree, 30)
	assert_true(
		player.velocity.x <= player.move_speed + 0.01,
		"Out-of-range virtual axis 3.0 clamps to 1.0 so speed stays capped",
	)
	player.set_virtual_axis(NAN)
	player.set_virtual_axis(INF)
	player.set_virtual_axis(-INF)
	await _step_physics_frames(tree, 2)
	assert_true(is_finite(player.velocity.x), "Non-finite virtual axes keep velocity.x finite")
	assert_true(is_finite(player.position.x), "Non-finite virtual axes keep position.x finite")

	# Non-positive / non-finite step_movement delta is a strict no-op
	player.set_virtual_axis(0.0)
	var before_pos: Vector2 = player.position
	var before_vel: Vector2 = player.velocity
	player.step_movement(0.0)
	player.step_movement(-0.016)
	player.step_movement(NAN)
	player.step_movement(INF)
	assert_eq(player.position, before_pos, "Invalid delta step_movement leaves position intact")
	assert_eq(player.velocity, before_vel, "Invalid delta step_movement leaves velocity intact")

	# Zero and NaN knockback forces do not cancel active dodge or corrupt velocity
	assert_true(player.request_dodge(), "Dodge begins cleanly prior to zero/NaN knockback checks")
	var dodge_vel: Vector2 = player.velocity
	player.apply_knockback(player.global_position + Vector2(100.0, 0.0), 0.0)
	player.apply_knockback(player.global_position + Vector2(100.0, 0.0), NAN)
	assert_eq(
		player.current_state,
		PlayerMage.State.DODGE,
		"Zero and NaN knockback preserve State.DODGE",
	)
	assert_eq(player.velocity, dodge_vel, "Zero and NaN knockback leave dodge velocity intact")

	arena.queue_free()
	await tree.process_frame
	return true


func test_touch_hud_responsive_layout_and_safe_area_scaling() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var hud_scene: PackedScene = _load_hud_scene()
	assert_not_null(hud_scene, "touch_hud.tscn loads cleanly")
	if hud_scene == null:
		return true

	# Verify responsive containment across 16:9, ultrawide, and 4:3 landscape viewports
	var sizes: Array[Vector2i] = [
		Vector2i(1280, 720),
		Vector2i(1536, 720),
		Vector2i(1280, 960),
	]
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
		assert_true(
			screen_rect.encloses(safe_root.get_global_rect()),
			"SafeAreaRoot fits inside %s" % vp_size,
		)
		for node: Node in safe_root.find_children("*", "Control", true, false):
			var ctrl: Control = node as Control
			if ctrl.is_visible_in_tree():
				assert_true(
					screen_rect.encloses(ctrl.get_global_rect()),
					"HUD control %s fits inside %s" % [ctrl.name, vp_size],
				)
		vp.queue_free()
		await tree.process_frame

	# Verify safe-area inset fallbacks, Android display scaling, and asymmetric cutouts
	var live_hud: TouchHUD = hud_scene.instantiate() as TouchHUD
	tree.root.add_child(live_hud)
	await tree.process_frame
	var margin_root: MarginContainer = live_hud.get_node("SafeAreaRoot") as MarginContainer

	live_hud.apply_safe_area_margins(Vector2i(1280, 720), Rect2i(48, 24, 1184, 672))
	assert_eq(margin_root.get_theme_constant("margin_left"), 48, "safe-area left margin applied")
	assert_eq(margin_root.get_theme_constant("margin_right"), 48, "safe-area right margin applied")
	assert_eq(margin_root.get_theme_constant("margin_top"), 24, "safe-area top margin applied")
	assert_eq(
		margin_root.get_theme_constant("margin_bottom"), 24, "safe-area bottom margin applied"
	)

	live_hud.apply_safe_area_margins(Vector2i.ZERO, Rect2i(0, 0, 1280, 720))
	assert_eq(margin_root.get_theme_constant("margin_left"), 16, "ZERO viewport uses fallback")
	assert_eq(margin_root.get_theme_constant("margin_right"), 16, "ZERO viewport fallback right")

	live_hud.apply_safe_area_margins(Vector2i(1280, 720), Rect2i(2000, 0, 200, 720))
	assert_eq(margin_root.get_theme_constant("margin_left"), 16, "Disjoint safe_rect uses fallback")
	assert_eq(
		margin_root.get_theme_constant("margin_right"), 16, "Disjoint safe_rect fallback right"
	)

	(
		live_hud
		. apply_safe_area_margins(
			Vector2i(1600, 720),
			Rect2i(120, 0, 2160, 1080),
			Vector2i(2400, 1080),
		)
	)
	assert_eq(margin_root.get_theme_constant("margin_left"), 80, "Window->VP scales left inset")
	assert_eq(margin_root.get_theme_constant("margin_right"), 80, "Window->VP scales right inset")
	assert_eq(margin_root.get_theme_constant("margin_top"), 16, "Window->VP respects min top")

	live_hud.apply_safe_area_margins(Vector2i(1280, 720), Rect2i(80, 0, 1200, 720))
	assert_eq(margin_root.get_theme_constant("margin_left"), 80, "Asymmetric notch left margin")
	assert_eq(margin_root.get_theme_constant("margin_right"), 16, "Asymmetric notch right fallback")

	live_hud.queue_free()
	await tree.process_frame
	return true


func test_touch_hud_player_binding_and_signal_lifecycle() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var hud_scene: PackedScene = _load_hud_scene()
	assert_not_null(hud_scene, "touch_hud.tscn loads for lifecycle test")
	if hud_scene == null:
		return true

	var ctx: Dictionary = _create_floor_arena(tree)
	var arena: Node2D = ctx["arena"] as Node2D
	var player: PlayerMage = ctx["player"] as PlayerMage
	var player_scene: PackedScene = ctx["scene"] as PackedScene
	var second_player: PlayerMage = (
		player_scene.instantiate() as PlayerMage if player_scene != null else null
	)
	assert_not_null(player, "Primary PlayerMage instantiated for HUD binding test")
	assert_not_null(second_player, "Secondary PlayerMage instantiated for rebind test")
	if player == null or second_player == null:
		arena.queue_free()
		await tree.process_frame
		return true

	second_player.position = Vector2(200.0, 140.0)
	arena.add_child(second_player)
	await _wait_for_floor(tree, player, 60)
	await _wait_for_floor(tree, second_player, 60)

	var vp: Viewport = arena.get_viewport()
	var base_vp_size_conns: int = vp.size_changed.get_connections().size()

	var live_hud: TouchHUD = hud_scene.instantiate() as TouchHUD
	arena.add_child(live_hud)
	await tree.process_frame

	var joystick: VirtualJoystick = (
		live_hud.get_node_or_null("SafeAreaRoot/HUDLayout/MoveJoystick") as VirtualJoystick
	)
	assert_not_null(joystick, "MoveJoystick uses Godot 4.7 native VirtualJoystick")
	var jump_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/JumpButton") as Button
	)
	var dodge_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/DodgeButton") as Button
	)
	var spell1_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/Spell1Button") as Button
	)
	var spell2_btn: Button = (
		live_hud.get_node("SafeAreaRoot/HUDLayout/ActionButtons/Spell2Button") as Button
	)

	live_hud.bind_player(player)
	live_hud.set_virtual_axis(-1.0)
	await _step_physics_frames(tree, 2)
	assert_eq(player.facing_direction, -1, "HUD virtual axis steers bound PlayerMage")

	# MoveJoystick.released resets virtual axis cleanly to 0.0
	var axis_updates: Array[float] = []
	var on_axis := func(axis: float) -> void: axis_updates.append(axis)
	live_hud.virtual_axis_changed.connect(on_axis)
	joystick.released.emit(Vector2.ZERO)
	await _step_physics_frames(tree, 30)
	if live_hud.virtual_axis_changed.is_connected(on_axis):
		live_hud.virtual_axis_changed.disconnect(on_axis)
	assert_true(
		not axis_updates.is_empty() and is_equal_approx(axis_updates[-1], 0.0),
		"MoveJoystick.released emits virtual_axis_changed(0.0)",
	)
	assert_approx(player.velocity.x, 0.0, 0.01, "MoveJoystick.released brings mage to rest")

	# Re-binding resets prior player's virtual axis and attaches new player cleanly
	live_hud.set_virtual_axis(1.0)
	await _step_physics_frames(tree, 4)
	live_hud.bind_player(second_player)
	await _step_physics_frames(tree, 30)
	assert_approx(player.velocity.x, 0.0, 0.01, "Rebinding resets prior player's virtual axis to 0")

	jump_btn.pressed.emit()
	assert_true(
		second_player.velocity.y < 0.0, "JumpButton triggers bound PlayerMage.request_jump()"
	)

	dodge_btn.pressed.emit()
	assert_eq(
		second_player.current_state,
		PlayerMage.State.DODGE,
		"DodgeButton triggers bound PlayerMage.request_dodge()",
	)

	var bus: Node = tree.root.get_node_or_null("GameEvents")
	var cast_slots: Array[int] = []
	var on_cast := func(slot_index: int) -> void: cast_slots.append(slot_index)
	if bus != null:
		Signal(bus, &"spell_cast_requested").connect(on_cast)
	spell1_btn.pressed.emit()
	spell2_btn.pressed.emit()
	assert_eq(cast_slots, [0, 1], "Spell buttons emit spell_cast_requested for slots 0 and 1")

	# Verify _exit_tree disconnects all 5 control signals and viewport size_changed cleanly
	arena.remove_child(live_hud)
	await tree.process_frame
	assert_eq(jump_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects JumpButton")
	assert_eq(dodge_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects DodgeButton")
	assert_eq(spell1_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects Spell1Button")
	assert_eq(spell2_btn.pressed.get_connections().size(), 0, "_exit_tree disconnects Spell2Button")
	assert_eq(joystick.released.get_connections().size(), 0, "_exit_tree disconnects MoveJoystick")
	assert_eq(
		vp.size_changed.get_connections().size(),
		base_vp_size_conns,
		"_exit_tree disconnects viewport.size_changed",
	)

	# Reparenting TouchHUD back into tree re-wires all buttons via _enter_tree cleanly
	arena.add_child(live_hud)
	await tree.process_frame
	cast_slots.clear()
	spell1_btn.pressed.emit()
	spell2_btn.pressed.emit()
	assert_eq(cast_slots, [0, 1], "Reparented TouchHUD restores Spell button bindings")
	if bus != null and Signal(bus, &"spell_cast_requested").is_connected(on_cast):
		Signal(bus, &"spell_cast_requested").disconnect(on_cast)

	assert_eq(
		jump_btn.pressed.get_connections().size(),
		1,
		"Reparented TouchHUD keeps single JumpButton connection",
	)
	var jump_hits: Array[int] = [0]
	var on_jump_req := func() -> void: jump_hits[0] += 1
	live_hud.jump_requested.connect(on_jump_req)
	jump_btn.pressed.emit()
	if live_hud.jump_requested.is_connected(on_jump_req):
		live_hud.jump_requested.disconnect(on_jump_req)
	assert_eq(jump_hits[0], 1, "Reparented TouchHUD emits jump_requested exactly once per press")

	arena.queue_free()
	await tree.process_frame
	return true
