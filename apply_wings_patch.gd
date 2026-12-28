@tool
extends EditorScript
# Adds Seraph Wings, a Developer-only item. Copy wear.gd and sprites first, then File > Run.

var texts = {}
var failed = []

func _run():
	texts = {}
	failed = []
	for file in ["items.gd", "world.gd", "player_data.gd", "wear.gd"]:
		texts[file] = FileAccess.get_file_as_string("res://" + file).replace("\r\n", "\n")
	if texts["items.gd"].contains("DEV_ONLY"):
		print("Already applied. Nothing was changed")
		return
	if not texts["wear.gd"].contains("func wing_frame") or not FileAccess.file_exists("res://sprites/char/seraph_wings_flap.png"):
		printerr("Copy wear.gd and the sprites into the project first. Nothing was changed")
		return

	replace("items.gd", "\"cat_pet\": \"pet\"}", "\"cat_pet\": \"pet\",\n\t\"seraph_wings\": \"back\"}")
	replace("items.gd", "const WINGS = [\"test_wings\", \"angel_wings\"]",
		"const DEV_ONLY = [\"seraph_wings\"]     # can't be dropped; only a Developer can wear them\nconst WINGS = [\"test_wings\", \"angel_wings\", \"seraph_wings\"]")
	replace("items.gd", "\"diamond_block\": \"Diamond Cube\"}", "\"diamond_block\": \"Diamond Cube\", \"seraph_wings\": \"Seraph Wings\"}")

	replace("world.gd", "\tif item.begins_with(\"world_key_\"):\n\t\thud.toast(\"The World Key can't be dropped\")",
		"\tif Items.DEV_ONLY.has(item):\n\t\thud.toast(\"Developer items can't be dropped\")\n\t\treturn\n\tif item.begins_with(\"world_key_\"):\n\t\thud.toast(\"The World Key can't be dropped\")")

	replace("player_data.gd", "Save.locked = saved.get(\"locked\", [])\n",
		"Save.locked = saved.get(\"locked\", [])\n\tif Net.social.rank_of(account) < Net.social.DEVELOPER:\n\t\tfor slot in Save.equipped.keys():\n\t\t\tif Items.DEV_ONLY.has(Save.equipped[slot]):\n\t\t\t\tSave.equipped.erase(slot)\n")
	replace("player_data.gd", "if amount <= 0 or not Save.remove_item(item, amount):",
		"if amount <= 0 or Items.DEV_ONLY.has(item) or not Save.remove_item(item, amount):")
	replace("player_data.gd", "elif Items.WEARABLE.get(item, \"\") == slot and Save.inventory.get(item, 0) > 0:",
		"elif Items.WEARABLE.get(item, \"\") == slot and Save.inventory.get(item, 0) > 0 \\\n\t\t\t\t\tand (not Items.DEV_ONLY.has(item) or Net.social.rank_of(account_of(id)) >= Net.social.DEVELOPER):")

	if not failed.is_empty():
		printerr("Nothing was changed. These spots were not found: ", failed)
		return
	for file in ["items.gd", "world.gd", "player_data.gd"]:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak10")
		var out = FileAccess.open("res://" + file, FileAccess.WRITE)
		out.store_string(texts[file])
		out.close()
	print("Seraph Wings added. Choose 'Reload from disk' if Godot asks.")

func replace(file, old, new):
	if texts[file].count(old) != 1:
		failed.append(file + ": " + old.left(50))
		return
	texts[file] = texts[file].replace(old, new)
