extends Node
# Friends, the player menu, world kick and ban, reports, mod tools and invisibility.
# A child of Net. The SERVER decides what each person may do; the game only shows it.

const UI = preload("res://ui_style.gd")

enum {PLAYER = 0, MODERATOR = 1, DEVELOPER = 3}
const WORLD_BAN_SECONDS = 3600
const MAX_FRIENDS = 100
const MAX_REPORTS = 100
const MAX_LOG = 300
const ACTION_GAP_MSEC = 250
const REPORT_GAP_MSEC = 30000

# server
var seen = {}          # peer id -> account name, for online and offline notices
var hidden = {}        # account (lowercase) -> true while invisible
var last_action = {}
var last_report = {}
# game
var my_rank = PLAYER
var invisible = false
var go_to = ""         # world to join once the current one has closed
var go_wait = 0.0
var root: Control
var shade: ColorRect
var friends_button: Button
var input: LineEdit    # only while a window has a text box

func _ready():
	make_ui()

# ---------- SERVER: WHO IS WHO ----------

func now():
	return int(Time.get_unix_time_from_system())

# Set in server.cfg:  admins="name1"  mods="name2,name3"
func rank_of(account):
	for entry in [["admins", DEVELOPER], ["mods", MODERATOR]]:
		var names = str(Net.config.get(entry[0], "")).to_lower().replace(" ", "").split(",", false)
		if names.has(account.to_lower()):
			return entry[1]
	return PLAYER

func is_hidden(id):
	return Net.sessions.has(id) and hidden.has(Net.sessions[id].name.to_lower())

func find_peer(account):
	for id in Net.sessions:
		if Net.sessions[id].name.to_lower() == account.to_lower():
			return id
	return 0

func world_of(id):
	return Net.players[id].world if Net.players.has(id) else ""

# Owner or added player of a LOCKED world. Open worlds give nobody these powers
func has_rights(account, world_name):
	if world_name == "" or not Net.actions.worlds.has(world_name):
		return false
	var state = Net.actions.worlds[world_name]
	return not state.lock.is_empty() and state.can_build(account)

func is_owner(account, world_name):
	return Net.actions.worlds.has(world_name) and Net.actions.worlds[world_name].owner_name() == account

# ---------- SERVER: SAVED LISTS ----------

func friend_data(account):
	return Net.db.load_value("friends:" + account.to_lower(), {"friends": [], "requests": []})

func store_friends(account, data):
	Net.db.store_value("friends:" + account.to_lower(), data)

# Seconds left on a timed entry, 0 when it is over
func time_left(list, key):
	return maxi(int(Net.db.load_value(list, {}).get(key, 0)) - now(), 0)

# seconds 0 removes it. Expired entries are cleaned up on the way
func set_timed(list, key, seconds):
	var data = Net.db.load_value(list, {})
	for old in data.keys():
		if int(data[old]) <= now():
			data.erase(old)
	if seconds > 0:
		data[key] = now() + seconds
	else:
		data.erase(key)
	Net.db.store_value(list, data)

func muted_for(account):
	return time_left("mutes", account.to_lower())

# Called by net.gd at sign in
func account_ban(account):
	var left = time_left("bans", account.to_lower())
	return "" if left == 0 else "This account is banned for %d more minutes" % ceili(left / 60.0)

# Called by net.gd before sending a world
func refuse_entry(id, world_name):
	var account = Net.sessions[id].name.to_lower()
	var left = time_left("worldbans", world_name + "/" + account)
	if left == 0 or rank_of(account) >= MODERATOR:
		return false
	order.rpc_id(id, "refused", "You are banned from %s for %d more minutes" % [world_name.to_upper(), ceili(left / 60.0)])
	return true

func note(who, what):
	var log = Net.db.load_value("modlog", [])
	log.append("%s  %s %s" % [Time.get_datetime_string_from_system(false, true), who, what])
	while log.size() > MAX_LOG:
		log.pop_front()
	Net.db.store_value("modlog", log)
	print("MOD %s %s" % [who, what])

# ---------- SERVER: SIGNING IN AND OUT ----------

func tell(id, text):
	Net.chat.tell(id, "system", "", text)

func tell_staff(text):
	for id in Net.sessions:
		if rank_of(Net.sessions[id].name) >= MODERATOR:
			tell(id, text)

func tell_friends(account, text):
	for other in friend_data(account).friends:
		var id = find_peer(other)
		if id != 0:
			tell(id, text)

func watch_sessions():
	for id in seen.keys():
		if not Net.sessions.has(id):
			var account = seen[id]
			seen.erase(id)
			last_action.erase(id)
			if not hidden.has(account.to_lower()):
				tell_friends(account, "Your friend %s went offline" % account)
			hidden.erase(account.to_lower())
	for id in Net.sessions:
		if seen.has(id):
			continue
		var account = Net.sessions[id].name
		seen[id] = account
		order.rpc_id(id, "rank", rank_of(account))
		tell_friends(account, "Your friend %s is online" % account)
		var data = friend_data(account)
		for other in data.friends:
			var peer = find_peer(other)
			if peer != 0 and not is_hidden(peer):
				tell(id, "Your friend %s is online" % Net.sessions[peer].name)
		if not data.requests.is_empty():
			tell(id, "Friend requests waiting: %d. Open Friends to answer" % data.requests.size())

# ---------- SERVER: WHAT MAY THIS PERSON DO ----------

# The buttons "who" gets for "target": [[action, label], ...]
func options(id, target):
	var who = Net.sessions[id].name.to_lower()
	var other = find_peer(target)
	var mine = rank_of(who)
	var theirs = rank_of(target)
	var list = []
	if who == target:
		return list
	var data = friend_data(who)
	if data.friends.has(target):
		list.append(["unfriend", "Remove friend"])
	elif data.requests.has(target):
		list.append(["friend", "Accept friend"])
		list.append(["decline", "Decline"])
	else:
		list.append(["friend", "Add friend"])
	list.append(["message", "Private message"])
	var here = world_of(id)
	var same = other != 0 and here != "" and world_of(other) == here and not is_hidden(other)
	var staff = mine >= MODERATOR and mine > theirs
	var local = same and theirs == PLAYER and has_rights(who, here) and not is_owner(target, here)
	if same and (staff or local):
		list.append_array([["pull", "Pull to me"], ["kick", "Kick to door"], ["worldban", "World ban 1 h"]])
	if staff:
		if other != 0 and not same and world_of(other) != "":
			list.append(["goto", "Go to them"])
		list.append(["unmute", "Unmute"] if muted_for(target) > 0 else ["mute", "Mute 1 h"])
		if other != 0:
			list.append(["boot", "Disconnect"])
		list.append(["unban", "Unban"] if time_left("bans", target) > 0 else ["ban", "Ban 24 h"])
	list.append(["report", "Report"])
	return list

func send_card(id, target):
	var other = find_peer(target)
	var mine = rank_of(Net.sessions[id].name)
	var where = "Offline"
	if other != 0 and (not is_hidden(other) or mine >= MODERATOR):
		var world_name = world_of(other)
		where = "Online" if world_name == "" else "In " + world_name.to_upper()
	order.rpc_id(id, "card", {"name": target, "where": where, "rank": rank_of(target),
		"options": options(id, target)})

func send_friends(id):
	var account = Net.sessions[id].name
	var data = friend_data(account)
	var list = []
	for other in data.friends:
		var peer = find_peer(other)
		var where = "offline"
		if peer != 0 and not is_hidden(peer):
			where = "online" if world_of(peer) == "" else "in " + world_of(peer).to_upper()
		list.append([other, where])
	order.rpc_id(id, "friends", {"friends": list, "requests": data.requests})

func send_tools(id):
	var online = []
	for other in Net.sessions:
		online.append([Net.sessions[other].name, world_of(other)])
	var log = Net.db.load_value("modlog", [])
	order.rpc_id(id, "tools", {"players": online, "reports": Net.db.load_value("reports", []),
		"log": log.slice(maxi(log.size() - 30, 0))})

# ---------- SERVER: ACTIONS ----------

@rpc("any_peer", "call_remote", "reliable")
func act(action: String, target: String, extra: String):
	var id = multiplayer.get_remote_sender_id()
	if Net.mode != "server" or not Net.sessions.has(id):
		return
	var time = Time.get_ticks_msec()
	if time - last_action.get(id, -ACTION_GAP_MSEC) < ACTION_GAP_MSEC:
		return
	last_action[id] = time
	var me = Net.sessions[id].name
	var who = me.to_lower()
	target = Net.chat.clean(target).to_lower().left(16)

	# actions without a target
	if action == "friends":
		send_friends(id)
		return
	if action == "invis":
		if rank_of(who) < MODERATOR:
			tell(id, "Only staff can turn invisible")
			return
		var on = not hidden.has(who)
		if on:
			hidden[who] = true
			tell_friends(me, "Your friend %s went offline" % me)
		else:
			hidden.erase(who)
			tell_friends(me, "Your friend %s is online" % me)
		note(me, "invisible " + ("on" if on else "off"))
		order.rpc_id(id, "hidden", on)
		return
	if action == "tools" or action == "resolve":
		if rank_of(who) < MODERATOR:
			tell(id, "Only staff can use mod tools")
			return
		if action == "resolve":
			var reports = Net.db.load_value("reports", [])
			reports = reports.filter(func(r): return str(int(r.id)) != extra)
			Net.db.store_value("reports", reports)
			note(me, "resolved report " + extra)
		send_tools(id)
		return

	if not Net.db.has_account(target):
		tell(id, "There is no player called " + target)
		return
	if action == "card":
		send_card(id, target)
		return
	if action == "report":
		report(id, target, Net.chat.clean(extra))
		return
	if not options(id, target).any(func(option): return option[0] == action):
		tell(id, "You can't do that to " + target)
		return
	var other = find_peer(target)
	var here = world_of(id)
	match action:
		"friend":
			add_friend(id, target)
		"unfriend", "decline":
			for pair in [[who, target], [target, who]]:
				var data = friend_data(pair[0])
				data.friends.erase(pair[1])
				data.requests.erase(pair[1])
				store_friends(pair[0], data)
			send_friends(id)
		"pull":
			order.rpc_id(other, "move", Net.players[id].at)
			tell(other, me + " pulled you")
			note(me, "pulled %s in %s" % [target, here])
		"kick":
			order.rpc_id(other, "respawn", null)
			tell(other, me + " kicked you to the door")
			note(me, "kicked %s in %s" % [target, here])
		"worldban":
			set_timed("worldbans", here + "/" + target, WORLD_BAN_SECONDS)
			Net.sessions[other].world = ""
			Net.players[other].world = ""
			order.rpc_id(other, "leave", "%s banned you from %s for 1 hour" % [me, here.to_upper()])
			tell(id, "%s is banned from this world for 1 hour" % target)
			note(me, "world banned %s from %s" % [target, here])
		"goto":
			order.rpc_id(id, "go", world_of(other))
		"mute":
			var minutes = clampi(int(extra) if extra.is_valid_int() else 60, 1, 10080)
			set_timed("mutes", target, minutes * 60)
			if other != 0:
				tell(other, "You are muted for %d minutes" % minutes)
			tell(id, "%s muted for %d minutes" % [target, minutes])
			note(me, "muted %s for %d min" % [target, minutes])
		"unmute":
			set_timed("mutes", target, 0)
			tell(id, target + " unmuted")
			note(me, "unmuted " + target)
		"boot":
			disconnect_player(other, me + " disconnected you")
			note(me, "disconnected " + target)
		"ban":
			var hours = clampi(int(extra) if extra.is_valid_int() else 24, 1, 8760)
			set_timed("bans", target, hours * 3600)
			if other != 0:
				disconnect_player(other, "You are banned for %d hours" % hours)
			tell(id, "%s banned for %d hours" % [target, hours])
			note(me, "banned %s for %d h" % [target, hours])
		"unban":
			set_timed("bans", target, 0)
			tell(id, target + " unbanned")
			note(me, "unbanned " + target)

func disconnect_player(id, message):
	order.rpc_id(id, "booted", message)
	get_tree().create_timer(0.5).timeout.connect(func():
		if multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id))

func add_friend(id, target):
	var me = Net.sessions[id].name
	var who = me.to_lower()
	var mine = friend_data(who)
	var theirs = friend_data(target)
	if mine.friends.size() >= MAX_FRIENDS or theirs.friends.size() >= MAX_FRIENDS:
		tell(id, "A friend list is full")
		return
	var other = find_peer(target)
	if mine.requests.has(target):      # they asked first, so this accepts
		mine.requests.erase(target)
		theirs.requests.erase(who)
		mine.friends.append(target)
		theirs.friends.append(who)
		store_friends(who, mine)
		tell(id, "You and %s are now friends" % target)
		if other != 0:
			tell(other, "You and %s are now friends" % me)
	elif theirs.requests.has(who) or theirs.requests.size() >= MAX_FRIENDS:
		tell(id, "Request already sent")
		return
	else:
		theirs.requests.append(who)
		tell(id, "Friend request sent to " + target)
		if other != 0:
			tell(other, "%s wants to be your friend. Open Friends to answer" % me)
	store_friends(target, theirs)

func report(id, target, reason):
	var me = Net.sessions[id].name
	var time = Time.get_ticks_msec()
	if target == me.to_lower() or reason == "":
		return
	if time - last_report.get(me, -REPORT_GAP_MSEC) < REPORT_GAP_MSEC:
		tell(id, "Wait a moment before reporting again")
		return
	last_report[me] = time
	var reports = Net.db.load_value("reports", [])
	var number = 1 if reports.is_empty() else int(reports[-1].id) + 1
	# the server adds what they said recently, so staff have proof
	reports.append({"id": number, "from": me, "about": target, "reason": reason,
		"world": world_of(id), "said": Net.chat.recent.get(target, [])})
	while reports.size() > MAX_REPORTS:
		reports.pop_front()
	Net.db.store_value("reports", reports)
	tell(id, "Report sent. Thank you")
	tell_staff("New report about %s. Type /mod" % target)

# ---------- GAME: ASKING ----------

func send(action, target = "", extra = ""):
	if Net.logged_in and Net.online():
		act.rpc_id(1, action, target, extra)
	else:
		Net.status = "Connect online first"

# Staff commands typed in chat. Returns false if it isn't one
func command(message):
	var parts = message.split(" ", false)
	var word = parts[0].to_lower()
	if word == "/invis":
		send("invis")
	elif word == "/mod":
		send("tools")
	elif word == "/friends":
		send("friends")
	elif parts.size() >= 2 and word in ["/who", "/mute", "/unmute", "/kick", "/pull", "/ban", "/unban", "/goto"]:
		send("card" if word == "/who" else word.substr(1), parts[1], parts[2] if parts.size() > 2 else "")
	else:
		return false
	return true

# The wrench was used here. True if it hit another player
func wrench(point):
	for id in Net.avatars:
		var avatar = Net.avatars[id]
		if is_instance_valid(avatar) and avatar.visible \
				and Rect2(avatar.position - Vector2(14, 24), Vector2(28, 42)).has_point(point):
			send("card", avatar.get_node("tag").text)
			return true
	return false

# ---------- GAME: RECEIVING ----------

@rpc("authority", "call_remote", "reliable")
func order(kind: String, data: Variant):
	var world = Save.world if Net.in_world() else null
	match kind:
		"rank":
			my_rank = data
		"hidden":
			invisible = data
			Net.chat.add_line("system", "You are now invisible" if data else "You are visible again")
		"move":
			if world:
				var player = world.get_node("Player")
				player.position = data
				player.velocity = Vector2.ZERO
				player.get_node("Camera2D").reset_smoothing()
		"respawn":
			if world:
				world.get_node("Player").respawn()
		"leave":
			Net.chat.add_line("announce", data)
			if world:
				world.leave_world()
			show_message("World ban", data)
		"refused":
			Net.wanted_world = ""
			Net.status = data
			Net.chat.add_line("announce", data)
			show_message("World ban", data)
		"booted":
			Net.stop(data)
			show_message("Disconnected", data)
		"go":
			go_to = data
			go_wait = 0.4
			close()
			if world:
				world.leave_world()
		"card":
			show_card(data)
		"friends":
			show_friends(data)
		"tools":
			show_tools(data)

# ---------- WINDOWS ----------

func make_button(text, action):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 32
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button

func make_label(text, size = 14):
	var label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", size)
	return label

func make_ui():
	var layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	# main screen only; in a world, Friends is in the menu
	friends_button = make_button("FRIENDS", func(): send("friends"))
	friends_button.anchor_left = 1.0
	friends_button.anchor_right = 1.0
	friends_button.offset_left = -126
	friends_button.offset_right = -8
	friends_button.offset_top = 94
	friends_button.offset_bottom = 130
	friends_button.visible = false
	root.add_child(friends_button)

func close():
	if shade:
		shade.queue_free()
		shade = null
		input = null

# A window that fits the 640x360 screen. Returns the list to fill
func window(title):
	close()
	if Net.in_world():
		Save.world.hud.close_menu()
		Save.world.hud.close_window()
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel = PanelContainer.new()
	center.add_child(panel)
	var outer = VBoxContainer.new()
	panel.add_child(outer)
	var heading = HBoxContainer.new()
	outer.add_child(heading)
	heading.add_child(make_label(title, 20))
	var x = make_button("X", close)
	x.size_flags_horizontal = Control.SIZE_SHRINK_END
	heading.add_child(x)
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(360, 240)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(view)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(list)
	return list

func show_message(title, text):
	window(title).add_child(make_label(text))

func show_card(data):
	var list = window(data.name.to_upper())
	var role = {MODERATOR: "Moderator  -  ", DEVELOPER: "Developer  -  "}.get(data.rank, "")
	list.add_child(make_label(role + data.where))
	var grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	for option in data.options:
		grid.add_child(make_button(option[1], choose.bind(option[0], data.name)))

func choose(action, target):
	match action:
		"message":
			close()
			Net.chat.open_strip()
			Net.chat.box.text = "/w %s " % target
			Net.chat.box.caret_column = Net.chat.box.text.length()
		"report":
			ask_reason(target)
		"ban", "boot", "worldban":
			var list = window("Are you sure?")
			list.add_child(make_label("%s: %s" % [{"ban": "Ban for 24 hours", "boot": "Disconnect",
				"worldban": "Ban from this world for 1 hour"}[action], target]))
			list.add_child(make_button("Yes", func():
				close()
				send(action, target)))
			list.add_child(make_button("No", close))
		_:
			close()
			send(action, target)

func ask_reason(target):
	var list = window("Report " + target)
	list.add_child(make_label("What happened?"))
	input = LineEdit.new()
	input.max_length = 120
	list.add_child(input)
	var box = input
	var submit = func():
		if box.text.strip_edges() == "":
			return
		send("report", target, box.text)
		close()
	input.text_submitted.connect(func(_text): submit.call())
	list.add_child(make_button("Send report", submit))

func name_button(account, suffix = ""):
	return make_button(account + suffix, func(): send("card", account))

func show_friends(data):
	var list = window("Friends")
	input = LineEdit.new()
	input.placeholder_text = "Player name"
	input.max_length = 16
	var row = HBoxContainer.new()
	list.add_child(row)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	var box = input
	var find = make_button("Find", func(): send("card", box.text.strip_edges()))
	find.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(find)
	if not data.requests.is_empty():
		list.add_child(make_label("Requests", 16))
		for account in data.requests:
			list.add_child(name_button(account, "  wants to be your friend"))
	list.add_child(make_label("Friends %d" % data.friends.size(), 16))
	for entry in data.friends:
		list.add_child(name_button(entry[0], "  -  " + entry[1]))

func show_tools(data):
	var list = window("Mod Tools")
	list.add_child(make_button("Turn invisibility " + ("off" if invisible else "on"), func():
		close()
		send("invis")))
	list.add_child(make_label("Reports %d" % data.reports.size(), 16))
	for r in data.reports:
		var said = "" if r.said.is_empty() else "\nRecent chat: " + " | ".join(r.said)
		list.add_child(make_label("#%d  %s reported %s: %s%s" % [int(r.id), r.from, r.about, r.reason, said], 12))
		var row = HBoxContainer.new()
		list.add_child(row)
		row.add_child(name_button(r.about))
		row.add_child(make_button("Resolve", func(): send("resolve", "", str(int(r.id)))))
	list.add_child(make_label("Online %d" % data.players.size(), 16))
	for entry in data.players:
		list.add_child(name_button(entry[0], "" if entry[1] == "" else "  -  " + str(entry[1]).to_upper()))
	list.add_child(make_label("Recent staff actions", 16))
	for line in data.log:
		list.add_child(make_label(line, 11))

# Used by hud.gd and touch_controls.gd
func is_open():
	return shade != null

func typing():
	return is_instance_valid(input) and input.has_focus()

func open_friends():
	if Save.online_world.is_empty():
		if Net.in_world():
			Save.world.hud.toast("Friends work in online worlds")
		return
	send("friends")

func _process(delta):
	if Net.mode == "server":
		watch_sessions()
		return
	var connected = Net.logged_in and Net.online()
	if not connected:
		my_rank = PLAYER
		invisible = false
		go_to = ""
	var world = Net.in_world()
	friends_button.visible = connected and not world
	if world:     # faded while invisible
		var player = Save.world.get_node("Player")
		player.modulate.a = 0.4 if invisible else 1.0
	if go_to != "" and not world:
		go_wait -= delta
		if go_wait <= 0.0:
			Net.enter_world(go_to)
			go_to = ""
