extends Node
# Player trading. A child of Net named "Trade".
# The SERVER holds both offers, checks them and swaps the items in one go.
# Steps: request -> both add items -> both Lock -> both Confirm.

const Items = preload("res://items.gd")

const MAX_KINDS = 8             # different things one side can offer
const REQUEST_SECONDS = 30
const CHANGE_WAIT_MSEC = 1500   # no locking right after an offer changes (anti-scam)
const MAX_LOG = 500

# server
var trades = {}      # peer id -> the trade both players share
var requests = {}    # "from>to" -> time
var last_ask = {}
# game
var view = {}        # what the server last sent, {} = not trading
var window_id = 0
var picking = ""     # item being added
var typed = "1"

# ---------- SERVER ----------

# "" when these two can trade right now
func blocker(a, b):
	if a == b or not Net.sessions.has(a) or not Net.sessions.has(b):
		return "That player is not online"
	var world_name = Net.social.world_of(a)
	if world_name == "" or Net.social.world_of(b) != world_name:
		return "You must be in the same world"
	for id in [a, b]:
		if Net.social.is_hidden(id) or not Net.social.disguise_of(id).is_empty():
			return "Trading is off while invisible or disguised"
	return ""

@rpc("any_peer", "call_remote", "reliable")
func ask(action: String, info: Dictionary):
	var id = multiplayer.get_remote_sender_id()
	if Net.mode != "server" or not Net.sessions.has(id):
		return
	var now = Time.get_ticks_msec()
	if now - last_ask.get(id, -150) < 150:
		return
	last_ask[id] = now
	if action == "request":
		request(id, str(info.get("name", "")))
		return
	if not trades.has(id):
		return
	var trade = trades[id]
	match action:
		"cancel":
			stop(trade, Net.sessions[id].name + " cancelled the trade")
			return
		"offer":
			if not trade.locked.is_empty():
				return
			offer(id, trade, str(info.get("item", "")), int(info.get("amount", 0)))
		"unlock":
			trade.locked.clear()
			trade.done.clear()
			trade.changed = now
		"lock":
			if now - trade.changed < CHANGE_WAIT_MSEC \
					or trade.ids.all(func(p): return trade.offer[p].is_empty()):
				return
			trade.locked[id] = true
		"confirm":
			if trade.locked.size() < 2:
				return
			trade.done[id] = true
			if trade.done.size() == 2:
				commit(trade)
				return
	show(trade)

func request(id, target):
	var other = Net.social.find_peer(target)
	var problem = blocker(id, other)
	if problem == "" and (trades.has(id) or trades.has(other)):
		problem = "One of you is already trading"
	if problem != "":
		Net.social.tell(id, problem)
		return
	var now = Time.get_ticks_msec()
	var mine = "%d>%d" % [id, other]
	var theirs = "%d>%d" % [other, id]
	if now - requests.get(theirs, -100000) < REQUEST_SECONDS * 1000:     # they asked first
		requests.erase(theirs)
		requests.erase(mine)
		var trade = {"ids": [id, other], "offer": {id: {}, other: {}},
			"locked": {}, "done": {}, "changed": now}
		trades[id] = trade
		trades[other] = trade
		show(trade)
	elif now - requests.get(mine, -100000) >= 5000:
		requests[mine] = now
		update.rpc_id(other, "request", {"name": Net.sessions[id].name})
		Net.social.tell(id, "Trade request sent")

# amount 0 takes the item back. "gem" means gems
func offer(id, trade, item, amount):
	Net.bags.open(Net.bags.account_of(id))
	var owned = Save.gems if item == "gem" else int(Save.inventory.get(item, 0))
	amount = mini(amount, owned)
	var list = trade.offer[id]
	if amount <= 0:
		list.erase(item)
	elif list.has(item) or list.size() < MAX_KINDS:
		list[item] = amount
	trade.done.clear()
	trade.changed = Time.get_ticks_msec()

func show(trade):
	for i in 2:
		var me = trade.ids[i]
		var them = trade.ids[1 - i]
		update.rpc_id(me, "state", {"with": Net.sessions[them].name,
			"mine": trade.offer[me], "theirs": trade.offer[them],
			"locked": trade.locked.has(me), "their_locked": trade.locked.has(them),
			"confirmed": trade.done.has(me), "their_confirmed": trade.done.has(them)})

func stop(trade, message):
	for id in trade.ids:
		trades.erase(id)
		if Net.sessions.has(id):
			update.rpc_id(id, "closed", {"message": message})

# The world this account may sign over with its key, or null
func owned_world(key, account):
	var world_name = key.trim_prefix("world_key_")
	if Net.db.load_world(world_name).is_empty():
		return null
	Net.actions.open_world(world_name, account)     # loads it if it isn't already
	var state = Net.actions.worlds[world_name]
	return state if state.owner_name() == account else null

# Moves one side's offer between two records. Returns why it can't, or ""
func move_items(list, from, to, who):
	for item in list:
		var amount = list[item]
		if item == "gem":
			if from.gems < amount:
				return who + " doesn't have enough gems"
			from.gems -= amount
			to.gems += amount
			continue
		if int(from.inventory.get(item, 0)) < amount:
			return who + " no longer has " + Items.title(item)
		from.inventory[item] -= amount
		to.inventory[item] = int(to.inventory.get(item, 0)) + amount
		for slot in from.equipped.keys():
			if from.equipped[slot] == item and from.inventory[item] == 0:
				from.equipped.erase(slot)
	return ""

func commit(trade):
	var a = trade.ids[0]
	var b = trade.ids[1]
	var problem = blocker(a, b)
	if problem != "":
		stop(trade, problem)
		return
	var accounts = [Net.bags.account_of(a), Net.bags.account_of(b)]
	var records = []
	for account in accounts:
		Net.bags.open(account)
		records.append(Net.bags.record())
	for i in 2:
		problem = move_items(trade.offer[trade.ids[i]], records[i], records[1 - i],
			Net.sessions[trade.ids[i]].name)
		if problem != "":
			stop(trade, problem)     # nothing was saved
			return
	# the receiver must have room, and World Keys must still be real
	var handover = []     # [world state, new owner]
	for i in 2:
		var receiver = records[1 - i]
		var limit = Save.BASE_STACK + Save.STACK_PER_RANK * int(receiver.skills.get("deep_pockets", 0))
		for item in trade.offer[trade.ids[i]]:
			if item != "gem" and receiver.inventory.get(item, 0) > limit:
				stop(trade, "%s can't carry more %s" % [Net.sessions[trade.ids[1 - i]].name, Items.title(item)])
				return
			if item.begins_with("world_key_"):
				var state = owned_world(item, accounts[i])
				if state == null:
					stop(trade, Net.sessions[trade.ids[i]].name + " doesn't own that world")
					return
				receiver.inventory[item] = 1
				handover.append([state, accounts[1 - i]])
	# everything is checked: save both players and the worlds together
	Net.db.rows("BEGIN")
	for i in 2:
		Net.db.store_value("player:" + accounts[i], records[i])
	for entry in handover:
		entry[0].lock.owner = entry[1]
		entry[0].lock.access = []
		Net.db.save_world(entry[0].world_name, entry[0].to_data())
	var log = Net.db.load_value("tradelog", [])
	log.append("%s  %s gave %s | %s gave %s" % [Time.get_datetime_string_from_system(false, true),
		accounts[0], JSON.stringify(trade.offer[a]), accounts[1], JSON.stringify(trade.offer[b])])
	while log.size() > MAX_LOG:
		log.pop_front()
	Net.db.store_value("tradelog", log)
	Net.db.rows("COMMIT")
	print("TRADE " + log[-1])
	Net.bags.sync(a)
	Net.bags.sync(b)
	stop(trade, "Trade complete")

# ---------- GAME ----------

func send(action, info = {}):
	if Net.logged_in and Net.online():
		ask.rpc_id(1, action, info)

func current_window():
	return Net.social.shade.get_instance_id() if Net.social.shade else 0

@rpc("authority", "call_remote", "reliable")
func update(kind: String, info: Dictionary):
	match kind:
		"request":
			var text = info.name + " wants to trade"
			if Net.in_world() and Save.world.fishing.busy():
				Net.chat.add_line("system", text + ". Wrench them and tap Trade")
				return
			var list = Net.social.window(text)
			list.add_child(Net.social.make_button("Accept", func():
				Net.social.close()
				send("request", {"name": info.name})))
			list.add_child(Net.social.make_button("Decline", Net.social.close))
		"state":
			if view.is_empty():
				picking = ""
			view = info
			render(not view.locked)
			# enable Lock again after the anti-scam wait
			if not view.locked:
				get_tree().create_timer(CHANGE_WAIT_MSEC / 1000.0 + 0.1).timeout.connect(func():
					if not view.is_empty() and picking == "":
						render(false))
		"closed":
			view = {}
			Net.chat.add_line("system", info.message)
			Net.social.show_message("Trade", info.message)

func amount_text(item, amount):
	return "%d x %s" % [amount, "Gems" if item == "gem" else Items.title(item)]

func render(fresh = true):
	if view.is_empty():
		return
	var social = Net.social
	var list = social.window("Trade with " + view.with)
	window_id = current_window()
	if picking != "":
		render_picker(list)
		return
	if view.locked:
		var waiting = not view.their_locked
		var confirm = social.make_button("Confirm trade" if not view.confirmed else "Confirmed, waiting...",
			func(): send("confirm"))
		confirm.disabled = waiting or view.confirmed
		if waiting:
			confirm.text = "Waiting for them to lock..."
		list.add_child(confirm)
		list.add_child(social.make_button("Unlock", func(): send("unlock")))
	else:
		var lock = social.make_button("Lock offer", func(): send("lock"))
		lock.disabled = fresh
		list.add_child(lock)
	list.add_child(social.make_button("Cancel trade", func(): send("cancel")))
	list.add_child(social.make_label("You give" + ("  (locked)" if view.locked else "  (tap to remove)"), 16))
	for item in view.mine:
		var button = social.make_button(amount_text(item, view.mine[item]),
			func(): send("offer", {"item": item, "amount": 0}))
		button.disabled = view.locked or view.their_locked
		list.add_child(button)
	list.add_child(social.make_label("You get" + ("  (locked)" if view.their_locked else ""), 16))
	for item in view.theirs:
		list.add_child(social.make_label(amount_text(item, view.theirs[item])))
	if view.theirs.is_empty():
		list.add_child(social.make_label("Nothing yet", 12))
	if view.their_confirmed:
		list.add_child(social.make_label(view.with + " has confirmed"))
	if view.locked or view.their_locked:
		return
	list.add_child(social.make_label("Add to your offer", 16))
	var owned = ["gem"] if Save.gems > 0 else []
	owned.append_array(Save.inventory.keys().filter(func(i): return Save.inventory[i] > 0))
	for item in owned:
		var have = Save.gems if item == "gem" else Save.inventory[item]
		list.add_child(social.make_button(amount_text(item, have), func():
			picking = item
			typed = "1"
			render()))

func render_picker(list):
	var social = Net.social
	var item = picking
	var have = Save.gems if item == "gem" else int(Save.inventory.get(item, 0))
	list.add_child(social.make_label("How many? You have " + amount_text(item, have)))
	var box = social.text_box(list, "Amount", typed, 9)
	box.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	box.text_changed.connect(func(text): typed = text)
	list.add_child(social.make_button("All", func():
		box.text = str(have)
		typed = box.text))
	list.add_child(social.make_button("Add", func():
		var amount = int(box.text)
		if amount > 0:
			picking = ""
			send("offer", {"item": item, "amount": amount})
			render()))
	list.add_child(social.make_button("Back", func():
		picking = ""
		render()))

func _process(_delta):
	if Net.mode == "server":
		for trade in trades.values():
			if trades.get(trade.ids[0]) == trade:
				var problem = blocker(trade.ids[0], trade.ids[1])
				if problem != "":
					stop(trade, "Trade cancelled. " + problem)
	elif not view.is_empty():
		if not (Net.logged_in and Net.online()):
			view = {}
		elif current_window() != window_id:     # the window was closed
			view = {}
			send("cancel")
