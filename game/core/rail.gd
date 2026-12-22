class_name Rail
extends RefCounted
## A grindable polyline. Everything grindable in the city is one of these; grinding is analytic, not collision based.

var points: PackedVector3Array
var kind := "rail" ## rail | ledge | neon | wire | curb
var closed := false
var length := 0.0
var cum: PackedFloat32Array

func _init(p: PackedVector3Array, k: String = "rail", loop: bool = false) -> void:
	points = p
	kind = k
	closed = loop
	if closed and points[0].distance_to(points[points.size() - 1]) > 0.01:
		points.append(points[0])
	cum.append(0.0)
	for i in range(1, points.size()):
		length += points[i].distance_to(points[i - 1])
		cum.append(length)

func _seg(d: float) -> int:
	return clampi(cum.bsearch(d, false) - 1, 0, points.size() - 2)

func wrap_dist(d: float) -> float:
	return fposmod(d, length) if closed else d

func sample(d: float) -> Vector3:
	d = wrap_dist(d) if closed else clampf(d, 0.0, length)
	var i := _seg(d)
	var span := maxf(0.0001, cum[i + 1] - cum[i])
	return points[i].lerp(points[i + 1], clampf((d - cum[i]) / span, 0.0, 1.0))

func tangent(d: float) -> Vector3:
	var a := sample(d - 0.35)
	var b := sample(d + 0.35)
	return (b - a).normalized()

## Closest point: {dist: along-rail metres, point: Vector3, gap: metres}
func closest(p: Vector3) -> Dictionary:
	var best := INF
	var out_d := 0.0
	var out_p := points[0]
	for i in range(points.size() - 1):
		var a := points[i]
		var ab := points[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
		var q := a + ab * t
		var g := q.distance_squared_to(p)
		if g < best:
			best = g
			out_p = q
			out_d = cum[i] + ab.length() * t
	return {"dist": out_d, "point": out_p, "gap": sqrt(best)}
