@tool
extends EditorScript
# Run once: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak

var edits = []   # [file, find, replacement, end, skip_if_file_contains]

func replace(file, find, new, skip = ""):
	edits.append([file, find, new, "", skip])

# Replaces from "start" up to (not including) "end"
func cut(file, start, end, new):
	edits.append([file, start, new, end, ""])

func list_edits():
	edits.clear()
	replace("net.gd", "const PROTOCOL = 2", "const PROTOCOL = 3")
	replace("net.gd", "var mode = \"off\"", "var actions                    # online.gd\nvar mode = \"off\"")
	replace("net.gd", "\tprocess_mode = Node.PROCESS_MODE_ALWAYS\n",
		"\tprocess_mode = Node.PROCESS_MODE_ALWAYS\n\tactions = load(\"res://online.gd\").new()\n\tactions.name = \"Actions\"\n\tadd_child(actions)\n")
	cut("net.gd", "\tvar data = db.load_world(world_name)\n", "\tsessions[id].world = world_name\n",
		"\tvar data = actions.open_world(world_name, sessions[id].name)\n\tif data.is_empty():\n\t\treturn\n")
	replace("net.gd", "\tSave.online_world = data\n", "\tactions.prepare(data)\n\tSave.online_world = data\n")

	replace("world.gd",
		"\tif view_only():\n\t\treturn\n\tvar item = hud.selected_item()\n\tvar cell = ground.local_to_map(point)\n",
		"\tvar item = hud.selected_item()\n\tvar cell = ground.local_to_map(point)\n\tif not Save.online_world.is_empty() and not Items.is_bait(item):\n\t\tNet.actions.use(self, item, point)\n\t\tcooldown = max(cooldown, PUNCH_DELAY)\n\t\treturn\n\tif item == \"world_lock\":\n\t\thud.toast(\"World Locks only work in online worlds\")\n\t\treturn\n")
	replace("world.gd",
		"func punch(point):\n\tif view_only():\n\t\treturn\n\tvar cell = ground.local_to_map(point)\n",
		"func punch(point):\n\tvar cell = ground.local_to_map(point)\n\tif not Save.online_world.is_empty():\n\t\tNet.actions.punch(self, cell)\n\t\treturn\n")
	replace("world.gd",
		"\tif view_only():\n\t\treturn\n\tamount = min(amount, inventory.get(item, 0))\n",
		"\tif item.begins_with(\"world_key_\"):\n\t\thud.toast(\"The World Key can't be dropped\")\n\t\treturn\n\tamount = min(amount, inventory.get(item, 0))\n")
	replace("world.gd", "\tvar dropped = drops.add(cell, item, amount, true)\n",
		"\tif not Save.online_world.is_empty():\n\t\tNet.actions.drop(self, item, cell, amount)\n\t\treturn\n\tvar dropped = drops.add(cell, item, amount, true)\n")

	replace("drops.gd", "\tfor cell in tiles.keys():\n\t\tsettle(cell)\n",
		"\tif Save.online_world.is_empty():     # online: the server moves drops\n\t\tfor cell in tiles.keys():\n\t\t\tsettle(cell)\n")
	replace("drops.gd", "\tvar added = stack.count\n",
		"\tif not Save.online_world.is_empty():\n\t\tNet.actions.pickup(world, stack)\n\t\treturn\n\tvar added = stack.count\n")

	replace("items.gd", "const SHOP = [\n",
		"const SHOP = [\n\t{\"item\": \"world_lock\", \"currency\": \"gem\", \"price\": 2000, \"count\": 1},\n",
		"\"item\": \"world_lock\"")
	replace("items.gd", "\telif is_fish(id):\n",
		"\telif id == \"world_lock\":\n\t\timage.fill_rect(Rect2i(10, 4, 12, 4), Color(\"c9d2dc\"))\n\t\timage.fill_rect(Rect2i(10, 8, 4, 7), Color(\"c9d2dc\"))\n\t\timage.fill_rect(Rect2i(18, 8, 4, 7), Color(\"c9d2dc\"))\n\t\timage.fill_rect(Rect2i(6, 14, 20, 15), Color(\"ffd23f\"))\n\t\timage.fill_rect(Rect2i(14, 18, 4, 7), Color(\"5a3418\"))\n\telif is_fish(id):\n",
		"id == \"world_lock\"")
	replace("items.gd", "\telif is_fish(id):\n",
		"\telif id.begins_with(\"world_key_\"):\n\t\timage.fill_rect(Rect2i(5, 9, 11, 11), Color(\"ffd23f\"))\n\t\timage.fill_rect(Rect2i(8, 12, 5, 5), Color(\"5a3418\"))\n\t\timage.fill_rect(Rect2i(15, 13, 14, 4), Color(\"ffd23f\"))\n\t\timage.fill_rect(Rect2i(23, 17, 3, 5), Color(\"ffd23f\"))\n\telif is_fish(id):\n")
	replace("items.gd", "static func title(id):\n",
		"static func title(id):\n\tif id.begins_with(\"world_key_\"):\n\t\treturn \"World Key: \" + id.trim_prefix(\"world_key_\").to_upper()\n")

	var last = "\"cloud_water\": {\"name\": \"Cloud Water\", \"kind\": \"liquid\", \"rarity\": 0, \"color\": \"#cfe4ff\"}"
	replace("blocks.json", last,
		last + ",\n  \"world_lock\": {\"name\": \"World Lock\", \"kind\": \"decor\", \"rarity\": 0, \"color\": \"#ffd23f\"}")

func _run():
	for file in ["online.gd", "world_state.gd"]:
		if not FileAccess.file_exists("res://" + file):
			printerr(file + " is missing from the project folder. Nothing was changed.")
			return
	if FileAccess.get_file_as_string("res://net.gd").contains("var actions"):
		printerr("Already updated. Nothing was changed.")
		return
	list_edits()
	var texts = {}
	var original = {}
	for edit in edits:
		var file = edit[0]
		if not texts.has(file):
			original[file] = FileAccess.get_file_as_string("res://" + file).replace("\r\n", "\n")
			texts[file] = original[file]
		if edit[4] != "" and original[file].contains(edit[4]):
			continue
		var text = texts[file]
		var found = text.count(edit[1])
		if found != 1 or (edit[3] != "" and text.count(edit[3]) != 1):
			printerr("%s is different from what was expected near: %s\nNothing was changed."
				% [file, edit[1].strip_edges().get_slice("\n", 0)])
			return
		var from = text.find(edit[1])
		var to = from + edit[1].length() if edit[3] == "" else text.find(edit[3])
		texts[file] = text.substr(0, from) + edit[2] + text.substr(to)
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	print("World Lock update applied. Choose 'Reload from disk' if Godot asks.")
