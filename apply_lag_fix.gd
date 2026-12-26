@tool
extends EditorScript
# Run once: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak6

var edits = []   # [file, find, replacement, how many times it appears]

func replace(file, find, new, times = 1):
	edits.append([file, find, new, times])

func list_edits():
	edits.clear()
	replace("player_data.gd", "var pulls = {}       # peer id -> where staff or an owner pulled them\n",
		"var pulls = {}       # peer id -> where staff or an owner pulled them\nvar loaded = \"\"      # the record as read, to skip pointless writes\nvar sent = {}        # peer id -> what that game was last told\n")
	replace("player_data.gd", "\tif fresh:\n", "\tloaded = \"\" if fresh else JSON.stringify(record())\n\tif fresh:\n")
	replace("player_data.gd", "func close(account):\n\tNet.db.store_value(\"player:\" + account, record())\n",
		"func close(account):\n\tvar now = JSON.stringify(record())\n\tif now != loaded:      # write only real changes\n\t\tNet.db.store_value(\"player:\" + account, record())\n\t\tloaded = now\n")
	replace("player_data.gd", "func sync(id):\n\topen(account_of(id))\n\tgot.rpc_id(id, \"sync\", record())\n",
		"func sync(id, force = false):\n\topen(account_of(id))\n\tvar now = JSON.stringify(record())\n\tif force or sent.get(id, \"\") != now:      # send only real changes\n\t\tsent[id] = now\n\t\tgot.rpc_id(id, \"sync\", record())\n")
	replace("player_data.gd", "\t\t\tsync(id)\n\t\t\treturn false\n", "\t\t\tsync(id, true)\n\t\t\treturn false\n", 2)
	replace("player_data.gd", "\tif kind != \"hotbar\":\n\t\tsync(id)\n", "\tif kind != \"hotbar\":\n\t\tsync(id, true)\n")
	replace("player_data.gd", "[last_bite, hooked, landed, moves, pulls]", "[last_bite, hooked, landed, moves, pulls, sent]")
	# faster database writes
	replace("db.gd", "\t\treturn \"Could not open \" + sql.path\n",
		"\t\treturn \"Could not open \" + sql.path\n\tsql.query(\"PRAGMA journal_mode=WAL\")\n\tsql.query(\"PRAGMA synchronous=NORMAL\")\n")

func read(path):
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")

func _run():
	if read("res://player_data.gd").contains("var sent = {}"):
		printerr("Already updated. Nothing was changed.")
		return
	list_edits()
	var texts = {}
	for edit in edits:
		var file = edit[0]
		if not texts.has(file):
			texts[file] = read("res://" + file)
		if texts[file].count(edit[1]) != edit[3]:
			printerr("%s is different from what was expected near: %s\nNothing was changed."
				% [file, edit[1].strip_edges().get_slice("\n", 0)])
			return
		texts[file] = texts[file].replace(edit[1], edit[2])
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak6")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	if FileAccess.file_exists("res://SERVER.md"):
		var page = read("res://SERVER.md").replace("then copy the backup over `novaria.db`.",
			"delete `novaria.db-wal` and `novaria.db-shm` if present, then copy the backup over `novaria.db`.")
		FileAccess.open("res://SERVER.md", FileAccess.WRITE).store_string(page)
	print("Lag fix applied. Choose 'Reload from disk' if Godot asks.")
