class_name SimGeometry
extends RefCounted
## Pure geometry helpers used by the board simulation.


static func shape_points(shape: String, h: float) -> PackedVector2Array:
	match shape:
		"square":
			return PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
		"tri_down":
			return PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(0, h)])
		"tri_up":
			return PackedVector2Array([Vector2(-h, h), Vector2(h, h), Vector2(0, -h)])
		"tri_bl":
			return PackedVector2Array([Vector2(-h, -h), Vector2(h, h), Vector2(-h, h)])
		"tri_br":
			return PackedVector2Array([Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	return PackedVector2Array()


static func closest_on_polygon(p: Vector2, pts: PackedVector2Array) -> Vector2:
	var best: Vector2 = pts[0]
	var best_d: float = INF
	var n: int = pts.size()
	for i in range(n):
		var c: Vector2 = Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % n])
		var d: float = p.distance_squared_to(c)
		if d < best_d:
			best_d = d
			best = c
	return best
