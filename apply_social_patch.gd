@tool
extends EditorScript
# Run once: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak

var edits = []   # [file, find, replacement]

func replace(file, find, new):
	edits.append([file, find, new])

func list_edits():
	edits.clear()
	# ---- chat ----
	replace("net.gd", "const PROTOCOL = 3", "const PROTOCOL = 4")
	replace("net.gd", "var mode = \"off\"", "var chat                       # chat.gd\nvar mode = \"off\"")
	replace("net.gd", "\tadd_child(actions)\n",
		"\tadd_child(actions)\n\tchat = load(\"res://chat.gd\").new()\n\tchat.name = \"Chat\"\n\tadd_child(chat)\n")
	replace("net.gd", "\"join_code\": \"\"}", "\"join_code\": \"\", \"admins\": \"\"}")
	replace("hud.gd", "or (staff != null and staff.typing())",
		"or (staff != null and staff.typing()) or Net.chat.typing()")
	replace("touch_controls.gd", "hud.menu_open() or ", "hud.menu_open() or Net.chat.is_open() or ")

	# ---- menu in two columns ----
	replace("hud.gd", "Rect2(-218, 52, 210, 0)", "Rect2(-288, 52, 280, 0)")
	replace("hud.gd", "list.add_child(make_label(Save.world_name.to_upper(), 18))",
		"list.add_child(make_label(Save.world_name.to_upper(), 18))\n\tvar grid = GridContainer.new()\n\tgrid.columns = 2\n\tlist.add_child(grid)")
	replace("hud.gd", "list.add_child(make_button(entry[0] if entry[1] else entry[0] + \" (soon)\", entry[1]))",
		"var item = make_button(entry[0], entry[1])\n\t\titem.size_flags_horizontal = Control.SIZE_EXPAND_FILL\n\t\tgrid.add_child(item)")

	# ---- windows that were taller than the screen ----
	replace("hud.gd", "Vector2(380, 260)", "Vector2(380, 170)")     # skills
	replace("hud.gd", "Vector2(460, 240)", "Vector2(460, 200)")     # recipes
	replace("hud.gd", "Vector2(380, 240)", "Vector2(380, 210)")     # shop
	replace("hud.gd", "Vector2(96, 96)", "Vector2(56, 56)")         # catch popup
	replace("hud.gd", "for line in lines:\n\t\tvar label = make_label(line, 16)",
		"list.add_theme_constant_override(\"separation\", 2)\n\tfor line in lines:\n\t\tvar label = make_label(line, 13)")

	# ---- main screen ----
	replace("main_menu.gd", "make_label(\"NOVARIA\", 40)", "make_label(\"NOVARIA\", 26)")
	replace("main_menu.gd", "scroll.custom_minimum_size.y = 180", "scroll.custom_minimum_size.y = 100")
	replace("main_menu.gd", "page.add_theme_constant_override(\"separation\", 10)",
		"page.add_theme_constant_override(\"separation\", 6)")
	replace("main_menu.gd", "\tfor entry in Items.SHOP:\n",
		"\tvar view = ScrollContainer.new()\n\tview.custom_minimum_size = Vector2(360, 220)\n\tview.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED\n\tlist.add_child(view)\n\tvar rows = VBoxContainer.new()\n\trows.size_flags_horizontal = Control.SIZE_EXPAND_FILL\n\tview.add_child(rows)\n\tfor entry in Items.SHOP:\n")
	replace("main_menu.gd", "\t\tlist.add_child(button)\n", "\t\trows.add_child(button)\n")

	# ---- World Lock window scrolls ----
	replace("online.gd", "\tvar list = hud.open_window(\"World Lock\")\n",
		"\tvar view = ScrollContainer.new()\n\tview.custom_minimum_size = Vector2(300, 220)\n\tview.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED\n\thud.open_window(\"World Lock\").add_child(view)\n\tvar list = VBoxContainer.new()\n\tlist.size_flags_horizontal = Control.SIZE_EXPAND_FILL\n\tview.add_child(list)\n")

const LOG = "**2026-12-26**\n- Online chat: world chat, global broadcast (1000 gems, 10 s cooldown), private messages, system messages, admin announcements and ping (`chat.gd`).\n- Fixed menus and windows that did not fit the screen.\n- New worlds contain every natural base block; less stone, bigger lava pools, apple and autumn trees.\n"

func _run():
	for file in ["chat.gd", "world_gen.gd"]:
		if not FileAccess.file_exists("res://" + file):
			printerr(file + " is missing from the project folder. Nothing was changed.")
			return
	if FileAccess.get_file_as_string("res://net.gd").contains("chat.gd"):
		printerr("Already updated. Nothing was changed.")
		return
	list_edits()
	var texts = {}
	for edit in edits:
		var file = edit[0]
		if not texts.has(file):
			texts[file] = FileAccess.get_file_as_string("res://" + file).replace("\r\n", "\n")
		if texts[file].count(edit[1]) != 1:
			printerr("%s is different from what was expected near: %s\nNothing was changed."
				% [file, edit[1].strip_edges().get_slice("\n", 0)])
			return
		texts[file] = texts[file].replace(edit[1], edit[2])
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	if FileAccess.file_exists("res://MDD.md"):
		var doc = FileAccess.get_file_as_string("res://MDD.md").replace("\r\n", "\n")
		if doc.contains("## Changelog\n"):
			FileAccess.open("res://MDD.md", FileAccess.WRITE).store_string(
				doc.replace("## Changelog\n", "## Changelog\n" + LOG))
	print("Chat and UI update applied. Choose 'Reload from disk' if Godot asks.")
