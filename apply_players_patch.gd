@tool
extends EditorScript
# Run once AFTER the chat update: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak2

var edits = []   # [file, find, replacement]

func replace(file, find, new):
	edits.append([file, find, new])

func list_edits():
	edits.clear()
	replace("net.gd", "const PROTOCOL = 4", "const PROTOCOL = 5")
	replace("net.gd", "# chat.gd\n", "# chat.gd\nvar social                     # social.gd\n")
	replace("net.gd", "\tadd_child(chat)\n", "\tadd_child(chat)\n\tsocial = load(\"res://social.gd\").new()\n\tsocial.name = \"Social\"\n\tadd_child(social)\n")
	replace("net.gd", "\"admins\": \"\"}", "\"admins\": \"\", \"mods\": \"\"}")
	replace("net.gd", "\tif problem == \"\":\n\t\tsessions[id]", "\tif problem == \"\":\n\t\tproblem = social.account_ban(account)\n\tif problem == \"\":\n\t\tsessions[id]")
	replace("net.gd", "\tvar data = actions.open_world(world_name, sessions[id].name)\n", "\tif social.refuse_entry(id, world_name):\n\t\treturn\n\tvar data = actions.open_world(world_name, sessions[id].name)\n")
	replace("net.gd", "p.id != except_id)", "p.id != except_id and not social.is_hidden(p.id))")
	replace("db.gd", "# ---------- BACKUPS ----------", "# ---------- SAVED LISTS (friends, bans, reports) ----------\n\nfunc load_value(key, fallback):\n\tvar found = rows(\"SELECT value FROM meta WHERE key = ?\", [key])\n\treturn fallback if found.is_empty() else JSON.parse_string(found[0].value)\n\nfunc store_value(key, value):\n\trows(\"INSERT OR REPLACE INTO meta VALUES (?, ?)\", [key, JSON.stringify(value)])\n\n# ---------- BACKUPS ----------")
	replace("online.gd", "\"here\": here.values(),", "\"here\": here.keys().filter(func(p): return not Net.social.is_hidden(p)).map(func(p): return here[p]),")
	replace("hud.gd", "or Net.chat.typing()", "or Net.chat.typing() or Net.social.typing()")
	replace("hud.gd", "[\"Leave World\", world.leave_world]]", "[\"Friends\", func(): Net.social.open_friends()], [\"Leave World\", world.leave_world]]")
	replace("touch_controls.gd", "or Net.chat.is_open() ", "or Net.chat.is_open() or Net.social.is_open() ")
	replace("world.gd", "\tif not Save.online_world.is_empty() and not Items.is_bait(item):\n", "\tif item == \"wrench\" and not Save.online_world.is_empty() and Net.social.wrench(point):\n\t\tmouse_held = false\n\t\tcooldown = max(cooldown, 0.5)\n\t\treturn\n\tif not Save.online_world.is_empty() and not Items.is_bait(item):\n")
	replace("staff.gd", "var rank = TEST_RANK\n", "var rank = TEST_RANK\nvar applied_rank = TEST_RANK\n")
	replace("staff.gd", "\t\t\tand event.keycode == KEY_SLASH and TEST_RANK >= MODERATOR:", "\t\t\tand event.keycode == KEY_SLASH and rank >= MODERATOR:")
	replace("staff.gd", "var allowed = TEST_RANK if command == \"rank\" else rank", "var allowed = TEST_RANK if command == \"rank\" and Save.online_world.is_empty() else rank")
	replace("staff.gd", "\"god\": [MODERATOR, \"god\"],", "\"god\": [MODERATOR, \"god\"],\n\t\"invis\": [MODERATOR, \"invis  (online)\"],\n\t\"mod\": [MODERATOR, \"mod  (online mod tools)\"],")
	replace("staff.gd", "\tbox = LineEdit.new()\n", "\tvar extra = HBoxContainer.new()\n\tlist.add_child(extra)\n\tfor id in [\"invis\", \"mod\"]:\n\t\tvar button = make_button(\"Invisible\" if id == \"invis\" else \"Mod Tools\", run.bind(id))\n\t\tbutton.size_flags_horizontal = Control.SIZE_EXPAND_FILL\n\t\textra.add_child(button)\n\tbox = LineEdit.new()\n")
	replace("staff.gd", "# ---------- DEVELOPER ----------", "func do_invis(_args):\n\tif Save.online_world.is_empty():\n\t\tsay(\"Invisibility works online\")\n\t\treturn\n\tNet.social.send(\"invis\")\n\nfunc do_mod(_args):\n\tif Save.online_world.is_empty():\n\t\tsay(\"Mod tools work online\")\n\t\treturn\n\tpanel.visible = false\n\tNet.social.send(\"tools\")\n\n# Offline you keep the test rank. Online only server.cfg counts\nfunc sync_rank():\n\tvar wanted = TEST_RANK if Save.online_world.is_empty() else Net.social.my_rank\n\tif wanted == applied_rank:\n\t\treturn\n\tapplied_rank = wanted\n\trank = wanted\n\topen_button.visible = rank >= MODERATOR\n\tif rank < DEVELOPER:\n\t\tworld.instant_break = false\n\t\tworld.far_reach = false\n\t\tdebug_label.visible = false\n\tif rank < MODERATOR:\n\t\tpanel.visible = false\n\t\tplayer().fly = false\n\t\tplayer().noclip = false\n\t\tplayer().god = false\n\tupdate_toggles()\n\n# ---------- DEVELOPER ----------")
	replace("staff.gd", "func _process(_delta):\n\tif debug_label.visible:", "func _process(_delta):\n\tsync_rank()\n\tif debug_label.visible:")

const LOG = "**2026-12-26**\n- Online players and moderation (`social.gd`): wrench player menu, friends, pull, kick, 1 h world ban, reports, mutes, bans, mod tools, staff log and invisibility. Online ranks come from server.cfg.\n"

func _run():
	for file in ["chat.gd", "social.gd"]:
		if not FileAccess.file_exists("res://" + file):
			printerr(file + " is missing from the project folder. Nothing was changed.")
			return
	if FileAccess.get_file_as_string("res://net.gd").contains("social.gd"):
		printerr("Already updated. Nothing was changed.")
		return
	if not FileAccess.get_file_as_string("res://net.gd").contains("chat.gd"):
		printerr("Run apply_social_patch.gd (chat update) first. Nothing was changed.")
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
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak2")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	if FileAccess.file_exists("res://MDD.md"):
		var doc = FileAccess.get_file_as_string("res://MDD.md").replace("\r\n", "\n")
		if doc.contains("## Changelog\n"):
			FileAccess.open("res://MDD.md", FileAccess.WRITE).store_string(
				doc.replace("## Changelog\n", "## Changelog\n" + LOG))
	print("Players and moderation update applied. Choose 'Reload from disk' if Godot asks.")
