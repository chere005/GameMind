## Makes every platform icon from one mark: icon.svg into export/icons/, or with `-- <folder>` (an edition overlay,
## absolute or relative to the project) that folder's icon.svg into its export/icons/. The iOS icon is opaque RGB (App
## Store Connect refuses any alpha channel).
##   godot --headless --path . -s tools/icons.gd [-- <overlay folder>]
extends SceneTree

var _out := "res://export/icons"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var root := "res://"
	if not args.is_empty():
		var dir := args[0].replace("\\", "/").trim_suffix("/") + "/"
		root = dir if dir.is_absolute_path() else root + dir
	_out = root + "export/icons"
	var svg := FileAccess.get_file_as_string(root + "icon.svg")
	assert(svg != "")
	var square := svg.replace('rx="20"', 'rx="0"')
	var head := svg.substr(0, svg.find("<rect"))
	var magnets := svg.substr(svg.find("<g "), svg.find("</svg>") - svg.find("<g "))
	_write(svg, "desktop", 1024)
	_write(svg, "linux", 256)
	_write(square, "ios", 1024, true)
	_write(square.substr(0, square.find("<g ")) + "</svg>", "android-background", 432)
	var art := '<g transform="translate(18.24 18.24) scale(0.62)">' + magnets + "</g></svg>"
	_write(head + art, "android-foreground", 432)
	for side in [16, 32, 48, 180, 192, 512]:
		_write(svg, "web-%d" % side, side)
	quit()

func _write(svg: String, name: String, side: int, opaque := false) -> void:
	var image := Image.new()
	var result := image.load_svg_from_string(svg, side / 1024.0)
	assert(result == OK)
	if opaque:
		image.convert(Image.FORMAT_RGB8)  # PNG colour type 2: no alpha channel
	result = image.save_png("%s/%s.png" % [_out, name])
	assert(result == OK)
