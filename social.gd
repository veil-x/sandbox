extends Node
# Friends, the player menu, world kick and ban, reports, mod tools and invisibility.
# A child of Net. The SERVER decides what each person may do; the game only shows it.

const UI = preload("res://ui_style.gd")
const Titles = preload("res://titles.gd")
const Skills = preload("res://skills.gd")

enum {PLAYER = 0, MODERATOR = 1, DEVELOPER = 3}
const PERMANENT = -1
const MAX_BAN_SECONDS = 315360000      # 10 years; longer means permanent
const MAX_FRIENDS = 100
const MAX_REPORTS = 100
const MAX_LOG = 300
const ACTION_GAP_MSEC = 250
const REPORT_GAP_MSEC = 30000

# server
var seen = {}          # peer id -> account name, for online and offline notices
var hidden = {}        # account (lowercase) -> true while invisible
var disguises = {}     # account (lowercase) -> {"name", "level"} while undercover
var last_action = {}
var last_report = {}
# game
var my_rank = PLAYER
var trusted = false    # a moderator the developer allows to take items
var my_disguise = ""   # the name others see, "" = your own
var pickup_off = false # staff switch: leave dropped items where they are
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

func is_trusted(account):
	return Net.db.load_value("trusted", []).has(account.to_lower())

# What the server's world rules need to know about someone
func powers(account):
	return {"rank": rank_of(account), "trusted": is_trusted(account)}

# ---------- SERVER: UNDERCOVER ----------

func disguise_of(id):
	return disguises.get(Net.sessions[id].name.to_lower(), {}) if Net.sessions.has(id) else {}

# The name and title everyone else sees
func shown_name(id):
	return disguise_of(id).get("name", Net.sessions[id].name)

func shown_rank(id):
	return PLAYER if not disguise_of(id).is_empty() else rank_of(Net.sessions[id].name)

# The account behind a disguise name, or ""
func disguised_account(name):
	for account in disguises:
		if disguises[account].name.to_lower() == name.to_lower():
			return account
	return ""

# Disguise can only change while invisible, so nobody watches a name turn into another
func set_disguise(id, fake, level):
	var me = Net.sessions[id].name
	var who = me.to_lower()
	if rank_of(who) < MODERATOR:
		tell(id, "Only staff can use a disguise")
		return
	if not hidden.has(who):
		tell(id, "Turn invisible first, then change your disguise")
		return
	if fake == "":
		disguises.erase(who)
		note(me, "removed their disguise")
		tell(id, "Disguise removed")
	else:
		if fake != Net.clean(fake, "") or fake.length() < 3:
			tell(id, "Names are 3-16 letters or numbers")
			return
		var other = disguised_account(fake)
		if Net.db.has_account(fake) or (other != "" and other != who):
			tell(id, "That name is taken")
			return
		disguises[who] = {"name": fake, "level": clampi(level, 1, Skills.MAX_LEVEL.character)}
		note(me, "disguised as %s (level %d)" % [fake, disguises[who].level])
		tell(id, "You are now %s. Turn visible when ready" % fake)
	order.rpc_id(id, "disguise", fake)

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

# A ban is {"until", "reason", "by"}; until 0 = permanent. Older bans were just a time
func ban_info(list, key):
	var entry = Net.db.load_value(list, {}).get(key)
	if entry == null:
		return {}
	if not entry is Dictionary:
		entry = {"until": int(entry), "reason": "", "by": ""}
	return entry if int(entry.until) == 0 or int(entry.until) > now() else {}

# seconds 0 removes it, PERMANENT never ends
func set_ban(list, key, seconds, reason = "", by = ""):
	var data = Net.db.load_value(list, {})
	if seconds == 0:
		data.erase(key)
	else:
		data[key] = {"until": 0 if seconds == PERMANENT else now() + seconds, "reason": reason, "by": by}
	Net.db.store_value(list, data)

static func length_text(seconds):
	if seconds == PERMANENT:
		return "permanently"
	for unit in [[86400, "day"], [3600, "hour"], [60, "minute"]]:
		if seconds >= unit[0] and seconds % unit[0] == 0:
			var amount = seconds / unit[0]
			return "for %d %s%s" % [amount, unit[1], "" if amount == 1 else "s"]
	return "for %d minutes" % ceili(seconds / 60.0)

func ban_text(info):
	var left = "permanently" if int(info.until) == 0 else "for %d more minutes" % ceili((int(info.until) - now()) / 60.0)
	return left + ("" if info.reason == "" else ". Reason: " + info.reason)

# Called by net.gd at sign in
func account_ban(account):
	var info = ban_info("bans", account.to_lower())
	return "" if info.is_empty() else "This account is banned " + ban_text(info)

# Called by net.gd before sending a world
func refuse_entry(id, world_name):
	var account = Net.sessions[id].name.to_lower()
	var info = ban_info("worldbans", world_name + "/" + account)
	if info.is_empty() or rank_of(account) >= MODERATOR:
		return false
	order.rpc_id(id, "refused", "You are banned from %s %s" % [world_name.to_upper(), ban_text(info)])
	return true

# "seconds|reason" from the ban window. {} when it makes no sense
func read_ban(extra):
	var parts = extra.split("|", true, 1)
	if parts.size() < 2 or not parts[0].is_valid_int():
		return {}
	var seconds = int(parts[0])
	var reason = Net.chat.clean(parts[1])
	if reason == "" or (seconds != PERMANENT and seconds < 60):
		return {}
	return {"seconds": PERMANENT if seconds > MAX_BAN_SECONDS else seconds, "reason": reason}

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
			if not hidden.has(account.to_lower()) and not disguises.has(account.to_lower()):
				tell_friends(account, "Your friend %s went offline" % account)
			hidden.erase(account.to_lower())
			disguises.erase(account.to_lower())
	for id in Net.sessions:
		if seen.has(id):
			continue
		var account = Net.sessions[id].name
		seen[id] = account
		order.rpc_id(id, "rank", powers(account))
		tell_friends(account, "Your friend %s is online" % account)
		var data = friend_data(account)
		for other in data.friends:
			var peer = find_peer(other)
			if peer != 0 and not is_hidden(peer) and disguise_of(peer).is_empty():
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
	var same = other != 0 and here != "" and world_of(other) == here and not is_hidden(other) \
		and disguise_of(other).is_empty()
	var staff = mine >= MODERATOR and mine > theirs
	var local = same and theirs == PLAYER and has_rights(who, here) and not is_owner(target, here)
	if same:
		list.append(["trade", "Trade"])
	if same and (staff or local):
		list.append_array([["pull", "Pull to me"], ["kick", "Kick to door"]])
		if staff or is_owner(who, here):
			list.append(["worldban", "World ban"])
	if staff:
		if other != 0 and not same and world_of(other) != "" and world_of(other) != here:
			list.append(["goto", "Go to them"])
		list.append(["unmute", "Unmute"] if muted_for(target) > 0 else ["mute", "Mute 1 h"])
		if other != 0:
			list.append(["boot", "Disconnect"])
		list.append(["unban", "Unban"] if not ban_info("bans", target).is_empty() else ["ban", "Ban"])
	if mine == DEVELOPER and theirs == MODERATOR:
		list.append(["untrust", "Remove trust"] if is_trusted(target) else ["trust", "Trust: take items"])
	list.append(["report", "Report"])
	return list

func send_card(id, target):
	var other = find_peer(target)
	var mine = rank_of(Net.sessions[id].name)
	var where = "Offline"
	var level = int(Net.players[other].get("level", 1)) if Net.players.has(other) else 0
	if other != 0 and ((not is_hidden(other) and disguise_of(other).is_empty()) or mine >= MODERATOR):
		var world_name = world_of(other)
		where = "Online" if world_name == "" else "In " + world_name.to_upper()
	else:
		level = 0
	order.rpc_id(id, "card", {"name": target, "where": where, "rank": rank_of(target),
		"level": level, "note": "", "options": options(id, target)})

# The card of a disguised staff member: looks like any player. Staff are told who it is
func send_disguise_card(id, account):
	var other = find_peer(account)
	var fake = disguises[account]
	var who = Net.sessions[id].name.to_lower()
	var here = world_of(id)
	var same = here != "" and world_of(other) == here and not is_hidden(other)
	var list = [["friend", "Add friend"], ["message", "Private message"]]
	if same and has_rights(who, here):
		list.append_array([["pull", "Pull to me"], ["kick", "Kick to door"]])
		if rank_of(who) >= MODERATOR or is_owner(who, here):
			list.append(["worldban", "World ban"])
	list.append(["report", "Report"])
	var secret = "Disguised staff: " + account if rank_of(who) >= MODERATOR else ""
	order.rpc_id(id, "card", {"name": fake.name, "where": "In " + here.to_upper() if same else "Online",
		"rank": PLAYER, "level": fake.level, "note": secret, "options": list})

func send_friends(id):
	var account = Net.sessions[id].name
	var data = friend_data(account)
	var list = []
	for other in data.friends:
		var peer = find_peer(other)
		var where = "offline"
		if peer != 0 and not is_hidden(peer) and disguise_of(peer).is_empty():
			where = "online" if world_of(peer) == "" else "in " + world_of(peer).to_upper()
		list.append([other, where])
	order.rpc_id(id, "friends", {"friends": list, "requests": data.requests})

func send_tools(id):
	var online = []
	for other in Net.sessions:
		online.append([Net.sessions[other].name, world_of(other), disguise_of(other).get("name", "")])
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
	target = Net.chat.clean(target).to_lower().trim_prefix("@").left(16)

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
			if not disguises.has(who):
				tell_friends(me, "Your friend %s went offline" % me)
		else:
			hidden.erase(who)
			if not disguises.has(who):
				tell_friends(me, "Your friend %s is online" % me)
		note(me, "invisible " + ("on" if on else "off"))
		order.rpc_id(id, "hidden", on)
		return
	if action == "disguise":
		var parts = extra.split("|")
		set_disguise(id, parts[0].left(17), int(parts[1]) if parts.size() > 1 and parts[1].is_valid_int() else 1)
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

	var fake_of = disguised_account(target)
	if fake_of != "" and fake_of != who:
		act_on_disguise(id, action, fake_of, extra)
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
			order.rpc_id(other, "move", Net.bags.allowed(other, Net.players[id].at))
			tell(other, me + " pulled you")
			note(me, "pulled %s in %s" % [target, here])
		"kick":
			order.rpc_id(other, "respawn", null)
			tell(other, me + " kicked you to the door")
			note(me, "kicked %s in %s" % [target, here])
		"worldban":
			var ban = read_ban(extra) if rank_of(who) >= MODERATOR else {"seconds": 3600, "reason": "Banned by the world owner"}
			if ban.is_empty():
				tell(id, "A ban needs a length and a reason")
				return
			set_ban("worldbans", here + "/" + target, ban.seconds, ban.reason, me)
			remove_from_world(other, "%s banned you from %s %s. Reason: %s"
				% [shown_name(id), here.to_upper(), length_text(ban.seconds), ban.reason])
			tell(id, "%s is banned from this world %s" % [target, length_text(ban.seconds)])
			note(me, "world banned %s from %s %s: %s" % [target, here, length_text(ban.seconds), ban.reason])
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
			var ban = read_ban(extra)
			if ban.is_empty():
				tell(id, "A ban needs a length and a reason")
				return
			var length = length_text(ban.seconds)
			set_ban("bans", target, ban.seconds, ban.reason, me)
			if other != 0:
				disconnect_player(other, "You are banned %s. Reason: %s" % [length, ban.reason])
			# everyone hears about it
			for peer in Net.sessions:
				Net.chat.tell(peer, "system", "", "%s was banned for breaking the rules." % target)
			note(me, "banned %s %s: %s" % [target, length, ban.reason])
		"unban":
			set_ban("bans", target, 0)
			tell(id, target + " unbanned")
			note(me, "unbanned " + target)
		"trust", "untrust":
			var list = Net.db.load_value("trusted", [])
			list.erase(target)
			if action == "trust":
				list.append(target)
			Net.db.store_value("trusted", list)
			tell(id, "%s %s take items from locked worlds now" % [target, "can" if action == "trust" else "can't"])
			if other != 0:
				order.rpc_id(other, "rank", powers(target))
				tell(other, "You can now take items from locked worlds" if action == "trust" else "You can no longer take items from locked worlds")
			note(me, action + "ed " + target)

# What players can do to someone in disguise without learning who it is
func act_on_disguise(id, action, account, extra):
	var other = find_peer(account)
	var fake = disguises[account].name
	var me = Net.sessions[id].name
	var here = world_of(id)
	var allowed = here != "" and world_of(other) == here and not is_hidden(other) and has_rights(me.to_lower(), here)
	match action:
		"card":
			send_disguise_card(id, account)
		"friend":
			tell(id, "Friend request sent to " + fake)
		"report":
			report(id, fake.to_lower(), Net.chat.clean(extra), account)
		"pull":
			if allowed:
				order.rpc_id(other, "move", Net.bags.allowed(other, Net.players[id].at))
				tell(other, me + " pulled you")
		"kick":
			if allowed:
				order.rpc_id(other, "respawn", null)
				tell(other, me + " kicked you to the door")
		"worldban":
			var staff = rank_of(me) >= MODERATOR
			var ban = read_ban(extra) if staff else {"seconds": 3600}
			if allowed and (staff or is_owner(me.to_lower(), here)) and not ban.is_empty():
				remove_from_world(other, "%s removed you from %s" % [me, here.to_upper()])
				tell(id, "%s is banned from this world %s" % [fake, length_text(ban.seconds)])
		_:
			tell(id, "You can't do that to " + fake)

func remove_from_world(id, message):
	Net.sessions[id].world = ""
	Net.players[id].world = ""
	order.rpc_id(id, "leave", message)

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

func report(id, target, reason, real = ""):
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
		"world": world_of(id), "real": real, "said": Net.chat.recent.get(real if real != "" else target, [])})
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
	elif word == "/disguise" and parts.size() >= 2:
		send("disguise", "", "%s|%s" % [parts[1], parts[2] if parts.size() > 2 else "1"])
	elif word == "/pickup" and my_rank >= MODERATOR:
		toggle_pickup()
	elif word == "/undisguise":
		send("disguise", "", "")
	elif word in ["/ban", "/worldban"] and parts.size() >= 2:
		# /ban name 7d reason   (30m, 12h, 7d or perm). Without them the window opens
		var seconds = parse_length(parts[2]) if parts.size() > 3 else 0
		if seconds == 0:
			ask_ban(word.substr(1), parts[1])
		else:
			send(word.substr(1), parts[1], "%d|%s" % [seconds, " ".join(parts.slice(3))])
	elif parts.size() >= 2 and word in ["/who", "/mute", "/unmute", "/kick", "/pull", "/unban", "/goto", "/trust", "/untrust"]:
		send("card" if word == "/who" else word.substr(1), parts[1], parts[2] if parts.size() > 2 else "")
	else:
		return false
	return true

# "30m", "12h", "7d" or "perm" -> seconds, 0 = not understood
static func parse_length(text):
	if text.to_lower() in ["perm", "permanent"]:
		return PERMANENT
	var unit = {"m": 60, "h": 3600, "d": 86400}.get(text.right(1).to_lower(), 0)
	var amount = text.left(-1)
	return int(amount) * unit if amount.is_valid_int() and int(amount) > 0 else 0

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
			my_rank = data.rank
			trusted = data.trusted
		"disguise":
			my_disguise = data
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
			show_message("Removed", data)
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
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(360, 230)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.frame(shade, title, close).add_child(view)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(list)
	return list

func show_message(title, text):
	window(title).add_child(make_label(text))

func show_card(data):
	var list = window(Titles.shown(data.name, data.rank))
	var facts = [{MODERATOR: "Moderator", DEVELOPER: "Developer"}.get(data.rank, ""),
		"Level %d" % data.level if data.level > 0 else "", data.where]
	var about = make_label("  -  ".join(facts.filter(func(f): return f != "")))
	about.add_theme_color_override("font_color", Color(Titles.style(data.rank).color))
	list.add_child(about)
	if data.note != "":
		list.add_child(make_label(data.note, 12))
	var grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_child(grid)
	for option in data.options:
		grid.add_child(make_button(option[1], choose.bind(option[0], data.name)))

func choose(action, target):
	match action:
		"trade":
			close()
			Net.trade.send("request", {"name": target})
		"message":
			close()
			Net.chat.open_strip()
			Net.chat.box.text = "/w %s " % target
			Net.chat.box.caret_column = Net.chat.box.text.length()
		"report":
			ask_reason(target)
		"ban", "worldban":
			ask_ban(action, target)
		"boot":
			var list = window("Are you sure?")
			list.add_child(make_label("Disconnect: " + target))
			list.add_child(make_button("Yes", func():
				close()
				send(action, target)))
			list.add_child(make_button("No", close))
		_:
			close()
			send(action, target)

func text_box(list, hint, text = "", length = 120):
	var box = LineEdit.new()
	box.placeholder_text = hint
	box.text = text
	box.max_length = length
	box.focus_entered.connect(func(): input = box)
	list.add_child(box)
	return box

# Length and reason for a ban
func ask_ban(action, target):
	if action == "worldban" and my_rank < MODERATOR:     # owners: always 1 hour
		var confirm = window("World ban " + target)
		confirm.add_child(make_label("Ban %s from this world for 1 hour?" % target))
		confirm.add_child(make_button("Ban for 1 hour", func():
			send("worldban", target)
			close()))
		confirm.add_child(make_button("Cancel", close))
		return
	var list = window(("Ban " if action == "ban" else "World ban ") + target)
	list.add_child(make_label("Reason (the player sees it)"))
	var reason = text_box(list, "Why?")
	list.add_child(make_label("Length"))
	var choice = OptionButton.new()
	choice.focus_mode = Control.FOCUS_NONE
	var lengths = [86400, 604800, 2592000, PERMANENT, 0]
	for text in ["1 day", "7 days", "30 days", "Permanent", "Custom"]:
		choice.add_item(text)
	list.add_child(choice)
	var custom = HBoxContainer.new()
	custom.visible = false
	list.add_child(custom)
	var amount = text_box(custom, "Number", "3", 5)
	amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unit = OptionButton.new()
	unit.focus_mode = Control.FOCUS_NONE
	for text in ["minutes", "hours", "days"]:
		unit.add_item(text)
	unit.select(2)
	custom.add_child(unit)
	choice.item_selected.connect(func(i): custom.visible = lengths[i] == 0)
	var problem = make_label("", 12)
	list.add_child(make_button("Ban", func():
		var seconds = lengths[choice.selected]
		if seconds == 0:
			seconds = int(amount.text) * [60, 3600, 86400][unit.selected] if amount.text.is_valid_int() else 0
		if reason.text.strip_edges() == "" or (seconds != PERMANENT and seconds <= 0):
			problem.text = "Enter a reason and a length"
			return
		send(action, target, "%d|%s" % [seconds, reason.text])
		close()))
	list.add_child(problem)

func toggle_pickup():
	pickup_off = not pickup_off
	Net.chat.add_line("system", "Item pickup is " + ("off" if pickup_off else "on"))

func ask_disguise():
	var list = window("Disguise")
	list.add_child(make_label("Turn invisible first. Others see this name and level, with no staff title.", 12))
	var name_box = text_box(list, "Name", my_disguise, 16)
	var level_box = text_box(list, "Level", "1", 3)
	list.add_child(make_button("Use disguise", func():
		if name_box.text.strip_edges() != "":
			send("disguise", "", "%s|%s" % [name_box.text.strip_edges(), level_box.text])
			close()))
	list.add_child(make_button("Remove disguise", func():
		send("disguise", "", "")
		close()))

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
	list.add_child(make_button("Turn item pickup " + ("on" if pickup_off else "off"), func():
		close()
		toggle_pickup()))
	list.add_child(make_button("Disguise" + ("" if my_disguise == "" else ": " + my_disguise), ask_disguise))
	list.add_child(make_label("Reports %d" % data.reports.size(), 16))
	for r in data.reports:
		var said = "" if r.said.is_empty() else "\nRecent chat: " + " | ".join(r.said)
		var about = r.about if r.get("real", "") == "" else "%s (really %s)" % [r.about, r.real]
		list.add_child(make_label("#%d  %s reported %s: %s%s" % [int(r.id), r.from, about, r.reason, said], 12))
		var row = HBoxContainer.new()
		list.add_child(row)
		row.add_child(name_button(r.about if r.get("real", "") == "" else r.real))
		row.add_child(make_button("Resolve", func(): send("resolve", "", str(int(r.id)))))
	list.add_child(make_label("Online %d" % data.players.size(), 16))
	for entry in data.players:
		var extra = "" if entry[2] == "" else "  (as %s)" % entry[2]
		list.add_child(name_button(entry[0], extra + ("" if entry[1] == "" else "  -  " + str(entry[1]).to_upper())))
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
		trusted = false
		my_disguise = ""
		invisible = false
		go_to = ""
	var world = Net.in_world()
	friends_button.visible = false
	if world:     # faded while invisible
		var player = Save.world.get_node("Player")
		player.modulate.a = 0.4 if invisible else 1.0
	if go_to != "" and not world:
		go_wait -= delta
		if go_wait <= 0.0:
			Net.enter_world(go_to)
			go_to = ""
