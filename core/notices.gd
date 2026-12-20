## The licence notices every build must carry: Godot's own, its third-party components', and the font and dictionary licences (no nodes).
## Shown in Attribution and written to COPYRIGHT.txt by tools/notices.gd.
class_name Notices

## All notices as one text: this app's own notice (Edition.NOTICE) and licence, then the engine licence, each third-party component, each licence text, then the font and dictionary notices.
static func text() -> String:
	var out := PackedStringArray([Edition.NOTICE])
	if Edition.LICENSE_FILE != "":
		out.append("\n" + FileAccess.get_file_as_string(Edition.LICENSE_FILE))
	out.append("\n== Godot Engine\n" + Engine.get_license_text())
	for component: Dictionary in Engine.get_copyright_info():
		out.append("\n== " + component["name"])
		for part: Dictionary in component["parts"]:
			out.append("\n".join(part["copyright"]) + "\nLicense: " + part["license"])
	var licenses := Engine.get_license_info()
	for license: String in licenses:
		out.append("\n== " + license + "\n" + licenses[license])
	out.append("\n== Source Sans 3 (Regular, Medium, Semibold)\n" + FileAccess.get_file_as_string("res://fonts/OFL.txt"))
	out.append("\n== English dictionary (SCOWL)\n" + FileAccess.get_file_as_string("res://data/LICENSE-words.txt"))
	return "\n".join(out)
