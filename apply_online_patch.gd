@tool
extends EditorScript
# Run once in the Godot editor: open this file, then File > Run (Ctrl+Shift+X).
# Connects world.gd, save.gd and main_menu.gd to the server. It changes all or nothing,
# and keeps the old files as .bak

# [file, text to find, replacement, text where the replaced part ends ("" = only the found text)]
var edits = []

func replace(file, find, new):
	edits.append([file, find, new, ""])

# Replaces everything from "start" up to (not including) "end"
func cut(file, start, end, new):
	edits.append([file, start, new, end])

func list_edits():
	edits.clear()
	replace("world.gd",
		"const Effects = preload(\"res://effects.gd\")\n",
		"const Effects = preload(\"res://effects.gd\")\nconst WorldGen = preload(\"res://world_gen.gd\")\n")
	cut("world.gd", "func generate_world():", "func water_at(cell):",
		"func generate_world():\n\tload_world(WorldGen.generate())\n\n# Online worlds are look-only until block changes are shared\nfunc view_only():\n\tif Save.online_world.is_empty():\n\t\treturn false\n\thud.toast(\"Online worlds are look-only for now\")\n\treturn true\n\n")
	cut("world.gd", "func make_tree(x):", "# Draws 16 versions of a block",
		"")
	replace("world.gd",
		"func use_selected(point):\n\tif $Player.is_dead or fishing.busy():\n\t\treturn\n",
		"func use_selected(point):\n\tif $Player.is_dead or fishing.busy():\n\t\treturn\n\tif view_only():\n\t\treturn\n")
	replace("world.gd",
		"func punch(point):\n",
		"func punch(point):\n\tif view_only():\n\t\treturn\n")
	replace("world.gd",
		"func drop_item(item, amount):\n\tif $Player.is_dead or fishing.busy():\n\t\treturn\n",
		"func drop_item(item, amount):\n\tif $Player.is_dead or fishing.busy():\n\t\treturn\n\tif view_only():\n\t\treturn\n")
	replace("save.gd",
		"var dirty = false         # true when something is not saved yet\n",
		"var dirty = false         # true when something is not saved yet\nvar online_world = {}     # filled while you are in a world owned by a server\n")
	replace("save.gd",
		"\tworld = null\n\treturn true\n",
		"\tworld = null\n\tonline_world = {}\n\treturn true\n")
	replace("save.gd",
		"func delete_world():\n",
		"func delete_world():\n\tif not online_world.is_empty():\n\t\treturn false\n")
	replace("save.gd",
		"func load_world():\n\treturn read_file(world_file())",
		"func load_world():\n\tif not online_world.is_empty():\n\t\treturn online_world\n\treturn read_file(world_file())")
	replace("save.gd",
		"var world_saved = world == null or write_file(",
		"var world_saved = world == null or not online_world.is_empty() or write_file(")
	replace("main_menu.gd",
		"\tSave.join(world_name)\n",
		"\tif Net.mode == \"client\":     # online: the server sends the world\n\t\tNet.enter_world(world_name)\n\t\treturn\n\tSave.join(world_name)\n")

func _run():
	list_edits()
	var texts = {}
	for edit in edits:
		var file = edit[0]
		if not texts.has(file):
			texts[file] = FileAccess.get_file_as_string("res://" + file).replace("\r\n", "\n")
			if texts[file].contains("online_world") or texts[file].contains("view_only") \
					or texts[file].contains("Net.mode"):
				printerr(file + " looks already updated. Nothing was changed.")
				return
		var text = texts[file]
		if text.count(edit[1]) != 1 or (edit[3] != "" and text.count(edit[3]) != 1):
			printerr("%s is different from what was expected near: %s\nNothing was changed."
				% [file, edit[1].strip_edges().get_slice("\n", 0)])
			return
		var from = text.find(edit[1])
		var to = from + edit[1].length() if edit[3] == "" else text.find(edit[3])
		texts[file] = text.substr(0, from) + edit[2] + text.substr(to)
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	var ignore = FileAccess.get_file_as_string("res://.gitignore")
	if not ignore.contains("server_data"):     # account data must never go to GitHub
		FileAccess.open("res://.gitignore", FileAccess.WRITE).store_string(
			ignore.strip_edges() + "\n\n# Server database and keys\nserver_data/\n")
	print("Online update applied. Choose 'Reload from disk' if Godot asks.")
