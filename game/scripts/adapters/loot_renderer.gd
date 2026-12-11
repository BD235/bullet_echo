class_name LootRenderer
extends Node2D

const MAX_LOOT: int = 64

var _sprites: Array[Sprite2D] = []


func _ready() -> void:
	var tex := load("res://assets/sprites/loot/loot_atlas.svg") as Texture2D
	for i in range(MAX_LOOT):
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.region_enabled = true
		sp.region_rect = Rect2(0, 0, 64, 64)
		sp.scale = Vector2(0.42, 0.42)
		sp.visible = false
		add_child(sp)
		_sprites.append(sp)


func update_from_snapshot(snap: PackedFloat32Array, stride: int) -> void:
	if stride <= 0:
		return
	var count := mini(snap.size() / stride, MAX_LOOT)
	for i in range(count):
		var b := i * stride
		var kind := int(snap[b + 1])
		var def_idx := int(snap[b + 2])
		var x := snap[b + 3]
		var y := snap[b + 4]

		var cell := 0
		if kind == 0:  # Ammo (0..4)
			cell = clampi(def_idx, 0, 4)
		elif kind == 1:  # Health
			cell = 5
		elif kind == 2:  # Armor
			cell = 6
		elif kind == 4:  # Coin
			cell = 7
		elif kind == 3:  # Weapon
			cell = 8

		var sp := _sprites[i]
		sp.position = Vector2(x, y)
		sp.region_rect = Rect2(cell * 64, 0, 64, 64)
		sp.visible = true

	for i in range(count, MAX_LOOT):
		_sprites[i].visible = false
