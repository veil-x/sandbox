@tool
extends EditorScript
# Run once AFTER the server data update: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak5

var edits = []   # [file, find, replacement]

func replace(file, find, new):
	edits.append([file, find, new])

func list_edits():
	edits.clear()
	replace("net.gd", "const PROTOCOL = 8", "const PROTOCOL = 9")
	replace("net.gd", "# player_data.gd\n", "# player_data.gd\nvar trade                      # trade.gd\n")
	replace("net.gd", "\tadd_child(bags)\n",
		"\tadd_child(bags)\n\ttrade = load(\"res://trade.gd\").new()\n\ttrade.name = \"Trade\"\n\tadd_child(trade)\n")
	replace("social.gd", "\tif same and (staff or local):\n",
		"\tif same:\n\t\tlist.append([\"trade\", \"Trade\"])\n\tif same and (staff or local):\n")
	replace("social.gd", "\t\t\"message\":\n\t\t\tclose()\n",
		"\t\t\"trade\":\n\t\t\tclose()\n\t\t\tNet.trade.send(\"request\", {\"name\": target})\n\t\t\"message\":\n\t\t\tclose()\n")

const LOG = "**2026-12-26**\n- Player trading (`trade.gd`): wrench a player in the same world, both add items or gems, Lock, then Confirm. The server checks and swaps. Trading a World Key moves ownership and clears the access list. Trades are logged in the database. Protocol 9.\n"

func read(path):
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")

func _run():
	if not FileAccess.file_exists("res://trade.gd"):
		printerr("trade.gd is missing from the project folder. Nothing was changed.")
		return
	if not read("res://net.gd").contains("player_data.gd"):
		printerr("Run apply_server_data_patch.gd first. Nothing was changed.")
		return
	if read("res://net.gd").contains("trade.gd"):
		printerr("Already updated. Nothing was changed.")
		return
	list_edits()
	var texts = {}
	for edit in edits:
		var file = edit[0]
		if not texts.has(file):
			texts[file] = read("res://" + file)
		if texts[file].count(edit[1]) != 1:
			printerr("%s is different from what was expected near: %s\nNothing was changed."
				% [file, edit[1].strip_edges().get_slice("\n", 0)])
			return
		texts[file] = texts[file].replace(edit[1], edit[2])
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak5")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	for entry in [["MDD.md", "## Changelog\n", "## Changelog\n" + LOG],
			["MDD.md", "**Next:** trading.", "**Trading:** same world only, Lock then Confirm (`trade.gd`)."],
			["MDD.md", "Planned: trading it moves ownership.", "Trading it moves ownership and clears the access list."],
			["SERVER.md", "- Trading is not built yet.\n", ""],
			["PROJECT_INDEX.md", "| `db.gd` |", "| `trade.gd` | `Net.trade`: player trading, server swap and trade window. |\n| `db.gd` |"]]:
		if FileAccess.file_exists("res://" + entry[0]):
			var page = read("res://" + entry[0])
			FileAccess.open("res://" + entry[0], FileAccess.WRITE).store_string(page.replace(entry[1], entry[2]))
	print("Trading update applied. Choose 'Reload from disk' if Godot asks.")
