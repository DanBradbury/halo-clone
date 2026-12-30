extends SceneTree
## Writes the notices every build must carry: godot --headless --path . --script res://packaging/licenses.gd -- FILE

func _initialize() -> void:
	var text := "Vector Fall is built with Godot Engine and GodotSteam.\n\nGODOT ENGINE\n\n%s\n\nGODOTSTEAM\n\n%s\n" % [
		Engine.get_license_text(), FileAccess.get_file_as_string("res://addons/godotsteam/license.md")]
	text += "\nSteamworks SDK libraries are copyright Valve Corporation and distributed under the Steamworks SDK Access Agreement.\n"
	text += "\nMULTIKILL ANNOUNCER\n\n"
	text += "Old-school arena FPS announcer voice lines by jkerman\n"
	text += "https://freesound.org/people/jkerman/sounds/718360/\n"
	text += "Creative Commons Attribution 4.0 International (CC BY 4.0)\n"
	text += "https://creativecommons.org/licenses/by/4.0/\n"
	text += "Nine excerpts trimmed, faded, level-adjusted, sped up 12% and converted to mono.\n"
	text += "\nSAIRA TYPEFACE\n\n%s\n" % FileAccess.get_file_as_string("res://look/fonts/OFL.txt")
	text += "\nCOMPONENTS INCLUDED IN GODOT ENGINE\n"
	for component in Engine.get_copyright_info():
		text += "\n%s\n" % component.name
		for part in component.parts:
			for holder in part.copyright: text += "  Copyright %s\n" % holder
			text += "  License: %s\n" % part.license
	var licenses := Engine.get_license_info()
	for title in licenses: text += "\n%s\n\n%s\n" % [title.to_upper(),licenses[title]]
	var file := FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	if not file:
		push_error("Could not write the notices")
		quit(1)
		return
	file.store_string(text)
	file.close()
	quit()
