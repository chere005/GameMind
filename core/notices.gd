## The licence notices every build must carry: Godot's own, its third-party components', and the font and dictionary licences (no nodes).
## Shown in Attribution and written to COPYRIGHT.txt by tools/notices.gd.
class_name Notices

## All notices as one text: this app's own notice (Edition.NOTICE) and licence, then the engine licence, each third-party component, each licence text, then the font and dictionary notices.
static func text() -> String:
	var out := PackedStringArray([Edition.NOTICE])
	if Edition.LICENSE_FILE != "":
		out.append("\n" + FileAccess.get_file_as_string(Edition.LICENSE_FILE))
	out.append("\n== Godot Engine\n" + Engine.get_license_text())
	# Godot 4.6 embeds the compressed certificate bundle. Point recipients to the same source.
	out.append("\n== Mozilla CA certificates (MPL-2.0)\nSource code and data: https://github.com/godotengine/godot/blob/4.6-stable/thirdparty/certs/ca-bundle.crt")
	out.append("\nThis software uses the FreeType Project (https://freetype.org/), copyright © 1996–2025 David Turner, Robert Wilhelm, and Werner Lemberg.")
	if OS.get_name() in ["macOS", "iOS"]:
		out.append("\n== MoltenVK (Apache-2.0)\nhttps://github.com/KhronosGroup/MoltenVK")
		out.append("\n== cereal (bundled with MoltenVK)\n" + FileAccess.get_file_as_string("res://data/LICENSE-cereal.txt"))
	for component: Dictionary in Engine.get_copyright_info():
		out.append("\n== " + component["name"])
		for part: Dictionary in component["parts"]:
			out.append("\n".join(part["copyright"]) + "\nLicense: " + part["license"])
	var licenses := Engine.get_license_info()
	for license: String in licenses:
		out.append("\n== " + license + "\n" + licenses[license])
	out.append("\n== Source Sans 3 (Regular, Medium, Semibold)\n" + FileAccess.get_file_as_string("res://fonts/OFL.txt"))
	out.append("\n== English dictionary (SCOWL)\nGameMind uses a modified word list expanded and filtered from en_US 2020.12.07. The original dictionary notices follow.\n" + FileAccess.get_file_as_string("res://data/LICENSE-words.txt"))
	if OS.get_name() == "Android":
		out.append("\n== Android libraries\n" + FileAccess.get_file_as_string("res://data/LICENSE-android.txt"))
	return "\n".join(out)
