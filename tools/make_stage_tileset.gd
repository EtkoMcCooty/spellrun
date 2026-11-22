extends SceneTree

## Headless tool script generating res://features/stages/stage_tileset.tres
## and populating TerrainLayer cells in stage_1.tscn and stage_2.tscn.
## Run: godot --headless --path . --script res://tools/make_stage_tileset.gd

const SHEET_PATH: String = "res://assets/tiles/stage_tilesheet.png"
const TILESET_PATH: String = "res://features/stages/stage_tileset.tres"
const STAGE_1_PATH: String = "res://features/stages/stage_1.tscn"
const STAGE_2_PATH: String = "res://features/stages/stage_2.tscn"


func _initialize() -> void:
	var tex: Texture2D = load(SHEET_PATH) as Texture2D
	if tex == null:
		push_error("Missing tilesheet texture at %s" % SHEET_PATH)
		quit(1)
		return

	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(64, 64)
	tile_set.add_physics_layer()
	tile_set.set_physics_layer_collision_layer(0, 1)
	tile_set.set_physics_layer_collision_mask(0, 1)

	var atlas := TileSetAtlasSource.new()
	atlas.texture = tex
	atlas.texture_region_size = Vector2i(64, 64)
	tile_set.add_source(atlas, 0)

	var half := 32.0
	var box_poly := PackedVector2Array(
		[
			Vector2(-half, -half),
			Vector2(half, -half),
			Vector2(half, half),
			Vector2(-half, half),
		]
	)
	for col: int in range(4):
		var coords := Vector2i(col, 0)
		atlas.create_tile(coords)
		var data: TileData = atlas.get_tile_data(coords, 0)
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, box_poly)

	var save_err: Error = ResourceSaver.save(tile_set, TILESET_PATH)
	if save_err != OK:
		push_error("Failed to save TileSet (err=%d)" % save_err)
		quit(1)
		return

	var persisted_tileset: TileSet = load(TILESET_PATH) as TileSet
	if persisted_tileset == null:
		persisted_tileset = tile_set
	_paint_stage_scene(
		STAGE_1_PATH, persisted_tileset, Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)
	)
	_paint_stage_scene(
		STAGE_2_PATH, persisted_tileset, Vector2i(3, 0), Vector2i(1, 0), Vector2i(3, 0)
	)
	print("Generated stage_tileset.tres and painted stage_1.tscn & stage_2.tscn")
	quit(0)


func _paint_stage_scene(
	scene_path: String,
	tile_set: TileSet,
	ground_top: Vector2i,
	ground_fill: Vector2i,
	platform_tile: Vector2i,
) -> void:
	if not ResourceLoader.exists(scene_path):
		return
	var packed: PackedScene = load(scene_path) as PackedScene
	if packed == null:
		return
	var root: Node = packed.instantiate()
	var layer: TileMapLayer = root.get_node_or_null("TerrainLayer") as TileMapLayer
	if layer != null:
		layer.tile_set = tile_set
		layer.clear()
		# Ground floor across x = -2..24 (y = 8 is y=512..576)
		for x: int in range(-2, 25):
			layer.set_cell(Vector2i(x, 8), 0, ground_top)
			layer.set_cell(Vector2i(x, 9), 0, ground_fill)
		# Left & right boundary walls
		for y: int in range(0, 8):
			layer.set_cell(Vector2i(-2, y), 0, ground_fill)
			layer.set_cell(Vector2i(24, y), 0, ground_fill)
		# Sidescrolling platforms (64px per tier, safely within 117px max jump apex)
		for px: int in range(4, 8):
			layer.set_cell(Vector2i(px, 7), 0, platform_tile)
		for px2: int in range(11, 15):
			layer.set_cell(Vector2i(px2, 6), 0, platform_tile)
		for px3: int in range(17, 21):
			layer.set_cell(Vector2i(px3, 7), 0, platform_tile)
	var updated := PackedScene.new()
	updated.pack(root)
	ResourceSaver.save(updated, scene_path)
	root.free()
