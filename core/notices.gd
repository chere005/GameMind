## The licence notices every build must carry: Godot's own, its third-party components', and the bundled fonts' (no nodes).
## Shown on the Licences screen and written to COPYRIGHT.txt by tools/notices.gd.
class_name Notices

## All notices as one text: this app's own notice (Edition.NOTICE) and licence, then the engine licence, each third-party component, each licence text, then fonts/<part>.ttf's.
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
	for part in ["body", "title"]:  # the bundled fonts (fonts/<part>.ttf) and their licences
		out.append("\n== Font: fonts/" + part + ".ttf\n" + FileAccess.get_file_as_string("res://fonts/LICENSE-%s.txt" % part))
	return "\n".join(out)
