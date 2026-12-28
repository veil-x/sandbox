@tool
extends EditorScript
# Copy player.gd, wear.gd and sprites/char into the project first. Then open this file and File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak9

var edits = []   # [file, find, replacement]

func replace(file, find, new):
	edits.append([file, find, new])

func list_edits():
	edits.clear()
	replace("items.gd", "\"starforged_rod\": \"hand\", \"test_wings\": \"back\"}",
		"\"starforged_rod\": \"hand\", \"test_wings\": \"back\",\n\t\"brown_hair\": \"hair\", \"gold_hair\": \"hair\", \"straw_hat\": \"head\", \"red_cap\": \"head\", \"eye_mask\": \"mask\",\n\t\"white_shirt\": \"body\", \"teal_shirt\": \"body\", \"blue_jacket\": \"jacket\", \"black_pants\": \"pants\", \"red_shoes\": \"shoes\",\n\t\"gold_necklace\": \"necklace\", \"angel_wings\": \"back\", \"cat_pet\": \"pet\"}")
	replace("items.gd", "# Slots: head, mask, body, pants, shoes, hand, necklace, back, pet\n",
		"# Slots: hair, head, mask, body, jacket, pants, shoes, hand, necklace, back, pet\n")
	replace("items.gd", "const WINGS = [\"test_wings\"]", r"""const WINGS = ["test_wings", "angel_wings"]""")
	replace("items.gd", "# Simple drawn pictures, used until you add a PNG with the same name\n", r"""# TEMPORARY wearables: item -> color of the stand-in art
const LOOKS = {"brown_hair": "7a4a22", "gold_hair": "f2c94c", "straw_hat": "d9b45a", "red_cap": "d8433f",
	"eye_mask": "3b2f5c", "white_shirt": "eeeeee", "teal_shirt": "26aaa5", "blue_jacket": "2f6fd0", "black_pants": "3a3a46",
	"red_shoes": "c93a3a", "gold_necklace": "ffd23f", "angel_wings": "f4f8ff", "cat_pet": "f09a45"}
# Icon shapes per slot, as [x, y, width, height]
const SHAPES = {
	"hair": [[8, 7, 16, 7], [6, 11, 6, 15], [20, 11, 5, 9]],
	"head": [[9, 16, 14, 10], [4, 25, 24, 4]],
	"mask": [[5, 12, 22, 8]],
	"body": [[9, 8, 14, 20], [4, 8, 5, 9], [23, 8, 5, 9]],
	"jacket": [[7, 8, 7, 20], [18, 8, 7, 20], [3, 8, 4, 16], [25, 8, 4, 16]],
	"pants": [[9, 6, 14, 7], [9, 13, 6, 15], [17, 13, 6, 15]],
	"shoes": [[3, 18, 11, 8], [18, 18, 11, 8]],
	"necklace": [[9, 8, 2, 10], [21, 8, 2, 10], [11, 17, 10, 2], [14, 19, 4, 6]],
	"back": [[2, 6, 4, 18], [6, 8, 4, 17], [10, 11, 4, 13], [26, 6, 4, 18], [22, 8, 4, 17], [18, 11, 4, 13]],
	"pet": [[6, 13, 20, 15], [7, 7, 6, 6], [19, 7, 6, 6]],
}

static func wear_icon(id):
	var image = Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for r in SHAPES[WEARABLE[id]]:
		image.fill_rect(Rect2i(r[0], r[1], r[2], r[3]), Color(LOOKS[id]))
	if WEARABLE[id] in ["mask", "pet"]:     # eyes
		for x in [10, 19]:
			image.fill_rect(Rect2i(x, 15 if WEARABLE[id] == "mask" else 17, 3, 3), Color("101018"))
	return ImageTexture.create_from_image(image)

# Simple drawn pictures, used until you add a PNG with the same name
""")
	replace("items.gd", "static func stand_in(id):\n",
		"static func stand_in(id):\n\tif LOOKS.has(id):\n\t\treturn wear_icon(id)\n")
	# give the test items (offline, and new online accounts)
	replace("world.gd", "const TEST_KIT = 4", "const TEST_KIT = 5")
	replace("world.gd", "Items.RODS.keys() + [", "Items.RODS.keys() + Items.LOOKS.keys() + [")
	# the server remembers what each player wears
	replace("player_data.gd", "# server\nvar known = {}",
		"# server\nvar looks = {}       # account -> what they wear, sent to other players\nvar known = {}")
	replace("player_data.gd", "\tSave.locked = saved.get(\"locked\", [])\n",
		"\tSave.locked = saved.get(\"locked\", [])\n\tlooks[account] = Save.equipped.duplicate()\n")
	replace("player_data.gd", "func close(account):\n",
		"func close(account):\n\tlooks[account] = Save.equipped.duplicate()\n")
	# other players see it
	replace("net.gd", "const PROTOCOL = 10", "const PROTOCOL = 11")
	replace("net.gd", "const WorldGen = preload(\"res://world_gen.gd\")\n",
		"const WorldGen = preload(\"res://world_gen.gd\")\nconst Wear = preload(\"res://wear.gd\")\n")
	replace("net.gd", "\"shown\": bool(state.get(\"shown\", true))}",
		"\"shown\": bool(state.get(\"shown\", true)),\n\t\t\"wear\": bags.looks.get(sessions[id].name.to_lower(), {}) if social.disguise_of(id).is_empty() else {}}")
	replace("net.gd", "\tavatar.add_child(body)\n",
		"\tavatar.add_child(body)\n\tvar wear = Wear.new()\n\twear.name = \"wear\"\n\twear.outfit = {}\n\tbody.add_child(wear)\n")
	replace("net.gd", "\t\t\tavatar.get_node(\"tag\").setup(info.name, info.title)\n",
		"\t\t\tavatar.get_node(\"tag\").setup(info.name, info.title)\n\t\t\tavatar.get_node(\"body/wear\").outfit = info.get(\"wear\", {})\n")
	replace("net.gd", "res://sprites/character_sheet.png", "res://sprites/char/base_body.png")
	replace("net.gd", "body.hframes = 9", "body.hframes = 12")
	replace("net.gd", "body.position.y = 16.0 - body.texture.get_height() * 0.25", "body.position.y = -6.0")
	replace("net.gd", "clampi(int(state.get(\"frame\", 0)), 0, 8)", "clampi(int(state.get(\"frame\", 0)), 0, 11)")
	replace("net.gd", "\"frame\": 0 if player.showing_fishing else sprite.frame,", "\"frame\": sprite.frame,")

const LOG = "**2026-12-28**\n- New 12-frame character (`sprites/char/`) with layered equipment: added Hair and Jacket slots and temporary test wearables. Hammer-swing and fall poses. Other players see your outfit. Protocol 11.\n"
const DOCS = [["## Changelog\n", "## Changelog\n" + LOG],
	["Head Accessory, Mask, Body,", "Hair, Head Accessory, Mask, Body, Jacket,"]]

func read(path):
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")

func _run():
	if not read("res://wear.gd").contains("const HEAD_Y") or not read("res://player.gd").contains("BODY_SHEET") \
			or not FileAccess.file_exists("res://sprites/char/base_body.png"):
		printerr("Copy player.gd, wear.gd and sprites/char into the project first. Nothing was changed.")
		return
	if read("res://items.gd").contains("const LOOKS"):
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
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak9")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	if FileAccess.file_exists("res://MDD.md"):
		var doc = read("res://MDD.md")
		for entry in DOCS:
			doc = doc.replace(entry[0], entry[1])
		FileAccess.open("res://MDD.md", FileAccess.WRITE).store_string(doc)
	print("Character update applied. Choose 'Reload from disk' if Godot asks.")
