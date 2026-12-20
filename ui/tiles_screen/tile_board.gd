## One board for play and History. A saved grid can contain JSON numbers.
extends RefCounted

static func ink(level: int) -> StringName:
	return &"mark_text" if level >= 4 and level < 10 else &"deep"

static func draw(item: CanvasItem, board: Rect2, grid: Array) -> void:
	var pad := board.size.x * 0.021
	var cell := (board.size.x - (Tiles.SIDE + 1) * pad) / Tiles.SIDE
	var radius := 0.16 * cell
	Style.panel(item, board, Style.color(&"tile_board"), radius + pad)
	for i in grid.size():
		var pos := board.position + Vector2.ONE * pad + Vector2(i % Tiles.SIDE, i / Tiles.SIDE) * (cell + pad)
		var r := Rect2(pos, Vector2.ONE * cell)
		var v := int(grid[i])
		if v == 0:
			Style.box(item, r, Style.color(&"tile_empty"), radius)
			continue
		var level := clampi(roundi(log(v) / log(2.0)) - 1, 0, 16)
		var paint := Style.color("tile%d" % level)
		var light_ink := ink(level) == &"mark_text"
		var goal := v >= Tiles.GOAL
		# A shallow base and a soft edge lift the darker pieces off the tray.
		Style.box(item, r, paint.darkened(0.25), radius)
		r.size.y -= cell * 0.04
		var rim := Style.color(&"tile_rim") if goal else paint.lightened(0.42 if light_ink else 0.25)
		Style.box(item, r, paint, radius, rim, cell * (0.035 if goal else 0.012))
		Style.title(item, r.get_center(), str(v), cell * 0.5, Style.color(ink(level)), cell * 0.84)
