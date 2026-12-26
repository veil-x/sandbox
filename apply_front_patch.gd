@tool
extends EditorScript
# Run once: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak3

const NEW_FILES = ["front.gd", "front_menu.gd"]
const LOG = "**2026-12-26**\n- Front end: login and register page, active worlds with player counts, news from server_data/news.txt, new main screen (`front.gd`, `main_menu.gd`). Protocol 7.\n"

var edits = []   # [file, find, replacement]

func replace(file, find, new):
	edits.append([file, find, new])

func list_edits():
	edits.clear()
	replace("net.gd", "const PROTOCOL = 6", "const PROTOCOL = 7")
	replace("net.gd", "# social.gd\n", "# social.gd\nvar front                      # front.gd\nvar registering = false        # this sign in makes a new account\n")
	replace("net.gd", "\tadd_child(social)\n", "\tadd_child(social)\n\tfront = load(\"res://front.gd\").new()\n\tfront.name = \"Front\"\n\tadd_child(front)\n")
	replace("net.gd", "open_button.visible = on_menu", "open_button.visible = false     # the login page replaced this")
	replace("net.gd", "\t\twindow.visible = true\n\t\treturn\n", "\t\tfront.offline = false\n\t\treturn\n")
	replace("net.gd", "password_box.text, code_box.text.strip_edges())", "password_box.text, code_box.text.strip_edges(), registering)")
	replace("net.gd", "func login(version: int, account: String, password: String, code: String):", "func login(version: int, account: String, password: String, code: String, register: bool):")
	replace("net.gd", "\telif db.has_account(account):\n", "\telif register and db.has_account(account):\n\t\tproblem = \"That name is already registered\"\n\telif not register and not db.has_account(account):\n\t\tproblem = \"No account with that name. Register first\"\n\telif db.has_account(account):\n")
	replace("save.gd", "\t\"fps_limit\": 0,", "\t\"account\": \"\", \"server\": \"127.0.0.1\",           # remembered for the login page\n\t\"fps_limit\": 0,")

func read(path):
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")

func _run():
	for file in NEW_FILES:
		if not FileAccess.file_exists("res://" + file):
			printerr(file + " is missing from the project folder. Nothing was changed.")
			return
	if read("res://net.gd").contains("front.gd"):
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
	# the new main screen replaces the old one, which is kept as main_menu.gd.bak3
	texts["main_menu.gd"] = read("res://front_menu.gd")
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak3")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	DirAccess.remove_absolute("res://front_menu.gd")
	if FileAccess.file_exists("res://MDD.md"):
		var doc = read("res://MDD.md")
		if doc.contains("## Changelog\n"):
			FileAccess.open("res://MDD.md", FileAccess.WRITE).store_string(
				doc.replace("## Changelog\n", "## Changelog\n" + LOG))
	print("Front end update applied. Choose 'Reload from disk' if Godot asks.")
