## Icons in a 100-unit square.
extends RefCounted

const ACCENTS := {"mini": &"mini_fill", "word_guess": &"guess_fill", "sudoku": &"lilac_fill", "tiles": &"tile3"}
const MARK := [&"lilac_fill", &"guess_fill", &"mini_fill", &"tile3"]
const INKS := {"mini": &"mini", "word_guess": &"guess", "sudoku": &"entry", "tiles": &"entry"}

static func mark(item: CanvasItem, center: Vector2, side: float) -> void:
	var unit := side * 0.46
	for i in 4:
		var at := center + Vector2((i % 2) - 0.5, (i >> 1) - 0.5) * side * 0.54
		Style.box(item, Rect2(at - Vector2.ONE * unit / 2, Vector2.ONE * unit), Style.color(MARK[i]), unit * (0.5 if i == 1 else 0.25))

static func icon(item: CanvasItem, id: String, center: Vector2, side: float) -> void:
	item.draw_set_transform(center, -0.10, Vector2.ONE * side / 100)
	var paint := Style.color(ACCENTS[id])
	match id:
		"sudoku":
			for i in 9:
				var pos := Vector2(i % 3 - 1, i / 3 - 1) * 29
				_tile(item, pos, 25, paint if i in [0, 4, 7] else paint.lightened(0.66), ["3","","","","7","","","5",""][i])
		"word_guess":
			for i in 3:
				var pos := Vector2((i - 1) * 29, -12 if i == 1 else 4)
				_tile(item, pos, 27, paint if i != 0 else Style.color(&"mini_fill"), "WIN"[i])
			for i in 3:
				item.draw_circle(Vector2((i - 1) * 12, 32), 3.5, paint, true, -1, true)
		"tiles":
			for i in 4:
				var pos := Vector2(-22 + 43 * (i % 2), -21 + 43 * (i / 2))
				_tile(item, pos, 39, Style.color("tile%d" % i), str(2 << i))
		"mini":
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
