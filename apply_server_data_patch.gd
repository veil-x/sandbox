@tool
extends EditorScript
# Run once: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak4

var edits = []   # [file, find, replacement, end ("" = only the found text), every match]

func replace(file, find, new, every = false):
	edits.append([file, find, new, "", every])

func after(file, find, new):
	replace(file, find, find + new)

# Replaces from "start" up to (not including) "end"
func cut(file, start, end, new):
	edits.append([file, start, new, end, false])

func list_edits():
	edits.clear()
	# ---- save.gd: tell the server what you did ----
	after("save.gd", "var online_world = {}     # filled while you are in a world owned by a server\n",
		"var account = false       # true: your data belongs to the server, not to this device\n")
	replace("save.gd", "# ---------- SHOP ----------\n",
		"func tell(kind, info):\n\tif account and Net.mode == \"client\":\n\t\tNet.bags.send(kind, info)\n\n# ---------- SHOP ----------\n")
	after("save.gd", "\t\tequipped[slot] = id\n\tchanged()\n",
		"\ttell(\"equip\", {\"slot\": slot, \"id\": equipped.get(slot, \"\")})\n")
	after("save.gd", "\tskills[id] = int(skills.get(id, 0)) + 1\n\tchanged()\n",
		"\ttell(\"skill\", {\"id\": id})\n")
	after("save.gd", "\t\tlocked = locks.duplicate()\n\t\tchanged()\n",
		"\t\ttell(\"hotbar\", {\"items\": hotbar, \"locks\": locked})\n")
	after("save.gd", "\tvar item = entry.item\n", "\ttell(\"buy\", {\"item\": entry.item})\n")
	replace("save.gd", "var player_saved = write_file(PLAYER_FILE, {",
		"var player_saved = account or write_file(PLAYER_FILE, {")
	# ---- net.gd ----
	replace("net.gd", "const PROTOCOL = 7", "const PROTOCOL = 8")
	after("net.gd", "var front                      # front.gd\n", "var bags                       # player_data.gd\n")
	after("net.gd", "\tadd_child(front)\n",
		"\tbags = load(\"res://player_data.gd\").new()\n\tbags.name = \"Bags\"\n\tadd_child(bags)\n")
	replace("net.gd", "\"mods\": \"\"}", "\"mods\": \"\", \"test_kit\": true}")
	after("net.gd", "\tvar inside = state.get(\"inside\", false) == true\n",
		"\tif not bags.allow_move(id, at, inside):\n\t\treturn\n")
	# ---- online.gd ----
	replace("online.gd", "\tvar result = state.act(Net.sessions[id].name.to_lower(), data, Net.players[id].at, others,\n\t\tNet.social.powers(Net.sessions[id].name))\n",
		"\tif not Net.bags.prepare_action(id, data):\n\t\treturn\n\tvar result = state.act(Net.sessions[id].name.to_lower(), data, Net.players[id].at, others,\n\t\tNet.social.powers(Net.sessions[id].name))\n\tNet.bags.finish_action(id, result.grant)\n")
	after("online.gd", "\tif not result.grant.is_empty() or result.toast != \"\":\n\t\treward.rpc_id(id, result.grant, result.toast)\n",
		"\tNet.bags.sync(id)\n")
	# ---- pulling a player is allowed movement ----
	replace("social.gd", "order.rpc_id(other, \"move\", Net.players[id].at)",
		"order.rpc_id(other, \"move\", Net.bags.allowed(other, Net.players[id].at))", true)
	# ---- the server takes the broadcast fee ----
	replace("chat.gd", "\t\t\tlast_broadcast[key] = now\n",
		"\t\t\tif not developer and not Net.bags.charge(id, BROADCAST_COST):\n\t\t\t\ttell(id, \"system\", \"\", \"A global broadcast costs %d gems\" % BROADCAST_COST)\n\t\t\t\treturn\n\t\t\tlast_broadcast[key] = now\n")
	replace("chat.gd", "\t\t\tif not developer:\n\t\t\t\tpaid.rpc_id(id)\n", "")
	# ---- fishing: the server rolls, the game plays ----
	after("fishing.gd", "var reel                        # reel.gd, filled in by world.gd\n",
		"var waiting = false             # online: waiting for the server's result\n")
	replace("fishing.gd", "\treel.close()\n", "\treel.close()\n\twaiting = false\n")
	replace("fishing.gd", "if randf() < bite_chance():", "if Save.account or randf() < bite_chance():")
	replace("fishing.gd", "func bite():\n",
		"func bite():\n\tif Save.account:\n\t\ttimer = bite_time()\n\t\tNet.bags.send(\"bite\", {\"cell\": cell, \"bait\": bait})\n\t\treturn\n")
	cut("fishing.gd", "func secure(", "func show_result():",
		"func secure(bonus_gems = 0, best_combo = 1.0, hits = 1):\n\tstate = \"result\"\n\tif Save.account:\n\t\twaiting = true\n\t\tcatch.merge({\"stored\": true, \"xp\": 0, \"bonus\": 0.0, \"value\": 0, \"bonus_gems\": 0}, true)\n\t\tNet.bags.send(\"land\", {\"gems\": bonus_gems, \"combo\": best_combo, \"hits\": hits})\n\t\treturn\n\tsettle(bonus_gems, best_combo, hits)\n\tworld.gain_xp(\"fishing\", catch.xp)\n\tworld.hud.refresh()\n\n# What the catch gives. Also used by the server\nfunc settle(bonus_gems, best_combo, hits):\n\tcatch.stored = Save.add_item(catch.species) > 0     # fish or material\n\tcatch.xp = ceili(Items.SIZES[catch.size].xp * Items.ENV_VALUE[env])\n\tif catch.get(\"material\", false):\n\t\tbonus_gems += ceili(catch.base)     # materials can't be sold, so they come with gems\n\telse:\n\t\tcatch.bonus = play_bonus(best_combo, hits)\n\t\tcatch.value = max(1, Skills.sale_value(catch.base * (1.0 + catch.bonus), env))\n\tcatch.bonus_gems = bonus_gems\n\tSave.add_gems(bonus_gems)\n\n")
	replace("fishing.gd", "\t\tSave.add_gems(catch.value)\n", "\t\tSave.tell(\"sell\", {})\n\t\tSave.add_gems(catch.value)\n")
	replace("reel.gd", "clock >= RESULT_TIME:", "clock >= RESULT_TIME and not fishing.waiting:")
	# ---- staff test commands go through the server ----
	replace("staff.gd", "\tprint(\"STAFF %s: %s\" % [RANKS[rank], text])\n",
		"\tif Save.account:\n\t\tif command in [\"give\", \"gems\", \"level\", \"skills\"]:\n\t\t\tNet.bags.send(\"dev\", {\"command\": command, \"args\": args})\n\t\t\tsay(\"Sent to the server\")\n\t\t\treturn\n\t\tif command in [\"catch\", \"grow\", \"reset\"]:\n\t\t\tsay(\"Offline only\")\n\t\t\treturn\n\tprint(\"STAFF %s: %s\" % [RANKS[rank], text])\n")

const LOG = "**2026-12-26**\n- Server-owned player data: inventory, gems, XP, skills, equipment, hotbar, shop, broadcast fee and fishing rewards (`player_data.gd`). Online accounts start fresh; offline saves stay separate. New accounts get test items (`test_kit` in server.cfg, TEMPORARY).\n- Server movement check: speed, jump height and walking through blocks. Staff are exempt. Protocol 8.\n"

func read(path):
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")

func _run():
	if not FileAccess.file_exists("res://player_data.gd"):
		printerr("player_data.gd is missing from the project folder. Nothing was changed.")
		return
	if read("res://net.gd").contains("player_data.gd"):
		printerr("Already updated. Nothing was changed.")
		return
	list_edits()
	var texts = {}
	for edit in edits:
		var file = edit[0]
		if not texts.has(file):
			texts[file] = read("res://" + file)
		var text = texts[file]
		var found = text.count(edit[1])
		if found == 0 or (found > 1 and not edit[4]) or (edit[3] != "" and text.count(edit[3]) != 1):
			printerr("%s is different from what was expected near: %s\nNothing was changed."
				% [file, edit[1].strip_edges().get_slice("\n", 0)])
			return
		if edit[3] == "":
			texts[file] = text.replace(edit[1], edit[2])
		else:
			var from = text.find(edit[1])
			texts[file] = text.substr(0, from) + edit[2] + text.substr(text.find(edit[3]))
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak4")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	if FileAccess.file_exists("res://MDD.md"):
		var doc = read("res://MDD.md")
		if doc.contains("## Changelog\n"):
			FileAccess.open("res://MDD.md", FileAccess.WRITE).store_string(
				doc.replace("## Changelog\n", "## Changelog\n" + LOG).replace(
				"**Still local:** inventory, gems, XP and shop purchases. The server does not check movement.",
				"**Server-owned:** player data (`player_data.gd`) and a basic movement check. The minigame is played on the device; the server checks its timing and limits its rewards."
				).replace("**Next:** server-owned player data (inventory, gems, XP, shop, fishing rewards).",
				"**Next:** trading."))
	for pair in [["SERVER.md", "- Inventory, gems, XP and shop purchases are still saved on each device.\n- The server does not check movement.",
			"- Trading is not built yet.\n- The movement check is basic: it does not catch hovering."],
			["PROJECT_INDEX.md", "| `db.gd` |", "| `player_data.gd` | `Net.bags`: server-owned player data, shop, fishing rolls and movement check. |\n| `db.gd` |"]]:
		if FileAccess.file_exists("res://" + pair[0]):
			var page = read("res://" + pair[0])
			FileAccess.open("res://" + pair[0], FileAccess.WRITE).store_string(page.replace(pair[1], pair[2]))
	print("Server data update applied. Choose 'Reload from disk' if Godot asks.")
