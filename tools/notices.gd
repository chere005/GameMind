## Prints Godot's own, third-party and full licence notices (required in builds); the text is core/notices.gd's.
## Run at release: Godot --headless --path . -s tools/notices.gd > COPYRIGHT.txt
extends SceneTree

func _initialize() -> void:
	print(Notices.text())
	quit()
