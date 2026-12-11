class_name MapRenderer
extends Node2D

const TILE_PX: int = 64

var ground_layer: TileMapLayer
var decals_layer: TileMapLayer
var shadows_layer: TileMapLayer
var walls_layer: TileMapLayer
var bushes_layer: TileMapLayer

var _tileset: TileSet
var _rows: Array = []
var _width: int = 0
var _height: int = 0


func build_from_map(map_def: Dictionary, seed_val: int) -> void:
	_clear_layers()
	_ensure_tileset()

	_rows = map_def.get("rows", [])
	_height = _rows.size()
	_width = str(_rows[0]).length() if _height > 0 else 0
	if _width == 0 or _height == 0:
		return

	ground_layer = _make_layer(0)
	decals_layer = _make_layer(1)
	shadows_layer = _make_layer(2)
	walls_layer = _make_layer(3)
	bushes_layer = _make_layer(15)
	bushes_layer.modulate = Color(1.0, 1.0, 1.0, 0.85)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	for y in range(_height):
		var row := str(_rows[y])
		for x in range(_width):
			var ch := row.substr(x, 1)
			var cell := Vector2i(x, y)

			# Ground tile
			var g_atlas := _ground_atlas_for_char(ch, rng)
			ground_layer.set_cell(cell, 0, g_atlas)

			# Random subtle floor decals on open floors
			if ch in [".", ",", ":"] and rng.randf() < 0.045:
				var dec := Vector2i(7, 2) if rng.randf() < 0.35 else Vector2i(rng.randi_range(0, 4), 3)
				decals_layer.set_cell(cell, 0, dec)

			# Mission markers
			if ch == "R":
				decals_layer.set_cell(cell, 0, Vector2i(5, 3))
			elif ch == "C":
				decals_layer.set_cell(cell, 0, Vector2i(6, 3))
			elif ch == "X":
				decals_layer.set_cell(cell, 0, Vector2i(7, 3))

			# Walls, doors, low cover, containers, bushes
			match ch:
				"#":
					walls_layer.set_cell(cell, 0, Vector2i(0, 1))
				"M":
					walls_layer.set_cell(cell, 0, Vector2i(1, 1))
				"D":
					walls_layer.set_cell(cell, 0, _door_atlas(x, y, false))
				"d":
					walls_layer.set_cell(cell, 0, _door_atlas(x, y, true))
				"c":
					walls_layer.set_cell(cell, 0, Vector2i(6, 1))
				"s":
					walls_layer.set_cell(cell, 0, Vector2i(7, 1))
				"L":
					walls_layer.set_cell(cell, 0, Vector2i(0, 2))
				"b":
					bushes_layer.set_cell(cell, 0, Vector2i(2 + (rng.randi() & 1), 2))

	# Baked wall drop shadows (top-left lighting -> cast S, E, SE)
	for y in range(_height):
		for x in range(_width):
			if _is_tall_wall(x, y):
				continue
			var n_wall := _is_tall_wall(x, y - 1)
			var w_wall := _is_tall_wall(x - 1, y)
			var nw_wall := _is_tall_wall(x - 1, y - 1)
			var cell := Vector2i(x, y)
			if n_wall and w_wall:
				shadows_layer.set_cell(cell, 0, Vector2i(6, 2))
			elif n_wall:
				shadows_layer.set_cell(cell, 0, Vector2i(4, 2))
			elif w_wall:
				shadows_layer.set_cell(cell, 0, Vector2i(5, 2))
			elif nw_wall:
				shadows_layer.set_cell(cell, 0, Vector2i(6, 2))


func update_door_at_world(world_pos: Vector2, is_open: bool) -> void:
	if walls_layer == null:
		return
	var cx := int(floor(world_pos.x / 32.0))
	var cy := int(floor(world_pos.y / 32.0))
	# Update any door cells in a 3x3 neighborhood (covers 2-cell door groups cleanly)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var nx := cx + dx
			var ny := cy + dy
			if nx >= 0 and ny >= 0 and nx < _width and ny < _height:
				var ch := str(_rows[ny]).substr(nx, 1)
				if ch == "D" or ch == "d":
					walls_layer.set_cell(Vector2i(nx, ny), 0, _door_atlas(nx, ny, is_open))


func mark_container_opened_at_world(world_pos: Vector2) -> void:
	if walls_layer == null:
		return
	var cx := int(floor(world_pos.x / 32.0))
	var cy := int(floor(world_pos.y / 32.0))
	if cx >= 0 and cy >= 0 and cx < _width and cy < _height:
		if str(_rows[cy]).substr(cx, 1) == "L":
			walls_layer.set_cell(Vector2i(cx, cy), 0, Vector2i(1, 2))


func _make_layer(z_ord: int) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.tile_set = _tileset
	layer.scale = Vector2(0.5, 0.5)
	layer.z_index = z_ord
	layer.use_parent_material = true
	add_child(layer)
	return layer


func _clear_layers() -> void:
	for ch in get_children():
		ch.queue_free()


func _ensure_tileset() -> void:
	if _tileset != null:
		return
	var tex := load("res://assets/sprites/tiles/tiles_atlas.svg") as Texture2D
	_tileset = TileSet.new()
	_tileset.tile_size = Vector2i(TILE_PX, TILE_PX)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(TILE_PX, TILE_PX)
	for row in range(4):
		for col in range(8):
			src.create_tile(Vector2i(col, row))
	_tileset.add_source(src, 0)


func _ground_atlas_for_char(ch: String, rng: RandomNumberGenerator) -> Vector2i:
	if ch == "," or ch == "b" or ch == "s":
		return Vector2i(3 + (rng.randi() & 1), 0)
	if ch == ":":
		return Vector2i(5 + (rng.randi() & 1), 0)
	if ch == "=":
		return Vector2i(7, 0)
	return Vector2i(rng.randi_range(0, 2), 0)


func _is_tall_wall(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= _width or y >= _height:
		return false
	var ch := str(_rows[y]).substr(x, 1)
	return ch == "#" or ch == "M"


func _door_atlas(x: int, y: int, is_open: bool) -> Vector2i:
	# Horizontal door if walls are on left/right or neighbor door is horizontal
	var wall_lr := _is_tall_wall(x - 1, y) or _is_tall_wall(x + 1, y)
	var wall_ud := _is_tall_wall(x, y - 1) or _is_tall_wall(x, y + 1)
	var horizontal := wall_lr or not wall_ud
	if horizontal:
		return Vector2i(3, 1) if is_open else Vector2i(2, 1)
	return Vector2i(5, 1) if is_open else Vector2i(4, 1)
