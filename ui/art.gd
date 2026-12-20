## Icons in a 100-unit square.
extends RefCounted

const ACCENTS := [&"lilac_fill", &"guess_fill", &"hive_fill", &"tile3", &"hive_fill"]
const INKS := [&"entry", &"guess", &"hive", &"entry", &"hive"]

static func mark(item: CanvasItem, center: Vector2, side: float) -> void:
	var unit := side * 0.46
	for i in 4:
		var at := center + Vector2((i % 2) - 0.5, (i >> 1) - 0.5) * side * 0.54
		Style.box(item, Rect2(at - Vector2.ONE * unit / 2, Vector2.ONE * unit), Style.color(ACCENTS[i]), unit * (0.5 if i == 1 else 0.25))

static func icon(item: CanvasItem, index: int, center: Vector2, side: float) -> void:
	item.draw_set_transform(center, -0.10 if index != 2 else 0.0, Vector2.ONE * side / 100)
	var paint := Style.color(ACCENTS[index])
	var ink := Style.color(&"deep")
	match index:
		0:
			for i in 9:
				var pos := Vector2(i % 3 - 1, i / 3 - 1) * 29
				_tile(item, pos, 25, paint if i in [0, 4, 7] else paint.lightened(0.66), ["3","","","","7","","","5",""][i])
		1:
			for i in 3:
				var pos := Vector2((i - 1) * 29, -12 if i == 1 else 4)
				_tile(item, pos, 27, paint if i != 0 else Style.color(&"hive_fill"), "WIN"[i])
			for i in 3:
				item.draw_circle(Vector2((i - 1) * 12, 32), 3.5, paint, true, -1, true)
		2:
			for i in 6:
				var pos := Vector2.from_angle(i * PI / 3) * 29
				hexagon(item, pos, 15, paint.lightened(0.36) if i % 2 else paint)
			hexagon(item, Vector2.ZERO, 15, ink)
			Style.title(item, Vector2.ZERO, "H", 17, paint)
		3:
			for i in 4:
				var pos := Vector2(-22 + 43 * (i % 2), -21 + 43 * (i / 2))
				_tile(item, pos, 39, Style.color("tile%d" % i), str(2 << i))
		4:
			for y in 5:
				for x in 5:
					if (y < 2 and x > 2) or (y > 2 and x < 2):
						continue
					_tile(item, Vector2(x - 2, y - 2) * 17, 15, paint, "")
	item.draw_set_transform(Vector2.ZERO)

static func _tile(item: CanvasItem, at: Vector2, side: float, paint: Color, label: String) -> void:
	var r := Rect2(at - Vector2.ONE * side / 2, Vector2.ONE * side)
	Style.box(item, r, paint, side * 0.22)
	if label != "":
		Style.title(item, at, label, side * 0.66, Style.color(&"deep"), side * 0.86)

static func hexagon(item: CanvasItem, at: Vector2, radius: float, paint: Color) -> void:
	var points := PackedVector2Array()
	for i in 6:
		var axis := Vector2.from_angle(i * PI / 3 - PI / 2)
		for step in range(-2, 3):
			points.append(at + radius * (axis * 0.82 + axis.rotated(step * PI / 12) * 0.18))
	item.draw_colored_polygon(points, paint)
	points.append(points[0])
	item.draw_polyline(points, paint, 1, true)
