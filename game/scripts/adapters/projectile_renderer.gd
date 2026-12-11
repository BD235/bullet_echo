class_name ProjectileRenderer
extends MultiMeshInstance2D

const MAX_INSTANCES: int = 256


func _ready() -> void:
	texture = load("res://assets/sprites/fx/tracer.svg") as Texture2D
	var qm := QuadMesh.new()
	qm.size = Vector2(22.0, 5.0)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.mesh = qm
	multimesh.instance_count = MAX_INSTANCES
	multimesh.visible_instance_count = 0


func update_from_snapshot(snap: PackedFloat32Array, stride: int, alpha: float) -> void:
	if multimesh == null or stride <= 0:
		return
	var count := mini(snap.size() / stride, MAX_INSTANCES)
	multimesh.visible_instance_count = count
	for i in range(count):
		var b := i * stride
		var px := lerpf(snap[b + 2], snap[b + 0], alpha)
		var py := lerpf(snap[b + 3], snap[b + 1], alpha)
		var ang := snap[b + 4]
		var xf := Transform2D(ang, Vector2(px, py))
		multimesh.set_instance_transform_2d(i, xf)
		multimesh.set_instance_color(i, Color(1.0, 0.88, 0.55, 1.0))
