extends Node
# Server-owned player data (inventory, gems, XP, skills, shop, fishing) and the movement check.
# A child of Net named "Bags". The server keeps every account's record in the database.
# On the server, Save is only a work table: load a record into it, change it, store it.

const Items = preload("res://items.gd")
const Skills = preload("res://skills.gd")
const Blocks = preload("res://block_db.gd")
const Fishing = preload("res://fishing.gd")

const TEST_FISHING = true      # TEMPORARY: keep the same as world.gd
const FIELDS = ["gems", "inventory", "equipped", "xp", "skills", "hotbar", "locked"]

# server
var looks = {}       # account -> what they wear, sent to other players
var known = {}       # peer id -> account
var fisher           # fishing.gd, used only for its math
var last_bite = {}   # peer id -> time
var hooked = {}      # peer id -> catch being reeled in
var landed = {}      # peer id -> catch waiting for Sell or Keep
var moves = {}       # peer id -> {"at", "time", "world", "told"}
var pulls = {}       # peer id -> where staff or an owner pulled them
var loaded = ""      # the record as read, to skip pointless writes
var sent = {}        # peer id -> what that game was last told

# ---------- SERVER: RECORDS ----------

func account_of(id):
	return Net.sessions[id].name.to_lower()

func open(account):
	var saved = Net.db.load_value("player:" + account, {})
	var fresh = saved.is_empty()
	Save.account = true      # never writes the server PC's own save file
	Save.gems = int(saved.get("gems", 0))
	Save.inventory = whole(saved.get("inventory", {}))
	Save.equipped = saved.get("equipped", {})
	Save.xp = whole(saved.get("xp", {}))
	Save.skills = whole(saved.get("skills", {}))
	Save.hotbar = saved.get("hotbar", [])
	Save.locked = saved.get("locked", [])
	if Net.social.rank_of(account) < Net.social.DEVELOPER:
		for slot in Save.equipped.keys():
			if Items.DEV_ONLY.has(Save.equipped[slot]):
				Save.equipped.erase(slot)
	looks[account] = Save.equipped.duplicate()
	loaded = "" if fresh else JSON.stringify(record())
	if fresh:
		if Net.config.test_kit:     # TEMPORARY test items for new accounts
			var kit = load("res://world.gd").new()
			kit.give_test_items()
			kit.free()
		close(account)

# JSON turns whole numbers into decimals
func whole(data):
	for key in data:
		data[key] = int(data[key])
	return data

func record():
	var out = {}
	for field in FIELDS:
		out[field] = Save.get(field)
	return out

func close(account):
	looks[account] = Save.equipped.duplicate()
	var now = JSON.stringify(record())
	if now != loaded:      # write only real changes
		Net.db.store_value("player:" + account, record())
		loaded = now

func sync(id, force = false):
	open(account_of(id))
	var now = JSON.stringify(record())
	if force or sent.get(id, "") != now:      # send only real changes
		sent[id] = now
		got.rpc_id(id, "sync", record())

# ---------- SERVER: WORLD ACTIONS (called by online.gd) ----------

# Takes the items first. False = the player doesn't have them
func prepare_action(id, data):
	open(account_of(id))
	var kind = str(data.get("kind", ""))
	var item = str(data.get("item", ""))
	data.skills = Save.skills.duplicate()      # never trust the game's own numbers
	data.envs = Items.ENVIRONMENTS.duplicate() if TEST_FISHING else Skills.environments()
	if kind == "place":
		if item == "" or not Save.remove_item(item):
			sync(id, true)
			return false
	elif kind == "drop":
		var amount = int(data.get("amount", 0))
		if amount <= 0 or Items.DEV_ONLY.has(item) or not Save.remove_item(item, amount):
			sync(id, true)
			return false
		for slot in Save.equipped.keys():
			if Save.equipped[slot] == item and Save.inventory.get(item, 0) == 0:
				Save.equipped.erase(slot)
	elif kind == "pickup" and item != "gem":
		data.want = mini(int(data.get("want", 0)), Save.room(item))
	close(account_of(id))
	return true

func finish_action(id, grant):
	open(account_of(id))
	var items = grant.get("items", {})
	for item in items:
		if not (item.begins_with("world_key_") and Save.inventory.get(item, 0) > 0):
			Save.add_item(item, items[item])
	if grant.has("gems"):
		Save.add_gems(grant.gems)
	if grant.has("remove_key"):
		Save.inventory.erase(grant.remove_key)
	if grant.has("xp"):
		Skills.gain("farming", grant.xp)
	close(account_of(id))

# Global broadcast fee. The developer is checked by chat.gd
func charge(id, price):
	open(account_of(id))
	if not Save.spend_gems(price):
		return false
	close(account_of(id))
	sync(id)
	return true

# ---------- SERVER: OTHER REQUESTS ----------

@rpc("any_peer", "call_remote", "reliable")
func ask(kind: String, info: Dictionary):
	var id = multiplayer.get_remote_sender_id()
	if Net.mode != "server" or not Net.sessions.has(id):
		return
	open(account_of(id))
	match kind:
		"buy":
			for entry in Items.SHOP:
				if entry.item == str(info.get("item", "")):
					var problem = Save.buy(entry)
					if problem != "":
						Net.social.tell(id, problem)
					break
		"equip":
			var slot = str(info.get("slot", ""))
			var item = str(info.get("id", ""))
			if item == "":
				Save.equipped.erase(slot)
			elif Items.WEARABLE.get(item, "") == slot and Save.inventory.get(item, 0) > 0 \
					and (not Items.DEV_ONLY.has(item) or Net.social.rank_of(account_of(id)) >= Net.social.DEVELOPER):
				Save.equipped[slot] = item
		"skill":
			var skill = str(info.get("id", ""))
			var all = Skills.fishing_list()
			for key in Skills.FARMING:
				all.append(Skills.FARMING[key].merged({"id": key}))
			for entry in all:
				if entry.id == skill:
					Skills.buy(skill, entry.max)
		"hotbar":
			var items = info.get("items")
			var locks = info.get("locks")
			if items is Array and locks is Array and items.size() == 5 and locks.size() == 5:
				Save.hotbar = items
				Save.locked = locks
		"bite":
			bite(id, info)
		"land":
			land(id, info)
		"sell":
			var fish = landed.get(id, {})
			if not fish.is_empty() and not fish.get("material", false) \
					and (not fish.stored or Save.remove_item(fish.species)):
				Save.add_gems(fish.value)
			landed.erase(id)
		"dev":
			dev(id, str(info.get("command", "")), info.get("args", []))
	close(account_of(id))
	if kind != "hotbar":
		sync(id, true)

# The server checks the cast and rolls both the bite and the catch
func bite(id, info):
	var cell = info.get("cell")
	var world_name = Net.sessions[id].world
	if not cell is Vector2i or not Net.players.has(id) or not Net.actions.worlds.has(world_name):
		return
	var layers = Net.actions.worlds[world_name].layers
	var water = str(layers.decoration.get(cell, ""))
	if not Items.WATERS.has(water):
		water = "lava" if layers.ground.get(cell, "") == "lava" else ""
	var env = Items.WATER_ENV.get(water, "")
	var bait = str(info.get("bait", ""))
	var here = Vector2i((Net.players[id].at / 32.0).floor())
	var gap = (cell - here).abs()
	if env == "" or gap.x > 4 or gap.y > 4 or bait not in ["worm_bait", env + "_bait"] \
			or Save.inventory.get(bait, 0) <= 0 or not Items.RODS.has(Save.equipped.get("hand", "")):
		return
	if not (TEST_FISHING or Skills.environments().has(env)):
		return
	if fisher == null:
		fisher = Fishing.new()
	fisher.bait = bait
	fisher.env = env
	var now = Time.get_ticks_msec()
	var wait = int(fisher.bait_stats().wait[0] * fisher.rod_stats().wait * 1000) - 500
	if now - last_bite.get(id, -wait) < wait:
		return
	last_bite[id] = now
	if randf() >= fisher.bite_chance():
		return
	Save.remove_item(bait)
	var fish
	if randf() < Items.MATERIAL_CHANCE:
		fish = fisher.make_material(fisher.pick_material())
	else:
		var size = fisher.pick_size()
		fish = fisher.make_fish(env, fisher.pick_species(), size)
	hooked[id] = {"catch": fish, "env": env, "bait": bait, "time": now}
	got.rpc_id(id, "hooked", fish)

func land(id, info):
	var line = hooked.get(id)
	hooked.erase(id)
	# the minigame can't be won faster than this
	if line == null or Time.get_ticks_msec() - line.time < 4500:
		got.rpc_id(id, "landed", {})
		return
	fisher.env = line.env
	fisher.bait = line.bait
	fisher.catch = line.catch
	fisher.settle(clampi(int(info.get("gems", 0)), 0, 2 * fisher.pickup_gems()),
		clampf(float(info.get("combo", 1.0)), 1.0, 2.0), maxi(int(info.get("hits", 1)), 0))
	Skills.gain("fishing", fisher.catch.xp)
	landed[id] = fisher.catch
	got.rpc_id(id, "landed", fisher.catch)

# Developer test commands (same as the STAFF panel)
func dev(id, command, args):
	if Net.social.rank_of(account_of(id)) < Net.social.DEVELOPER or not args is Array or args.is_empty():
		return
	args = args.map(func(a): return str(a))
	if command == "give":
		var amount = 1
		if args.size() > 1 and args[-1].is_valid_int():
			amount = int(args.pop_back())
		var item = "_".join(PackedStringArray(args))
		var base = item.trim_suffix("_seed")
		if amount > 0 and (Blocks.has(base) or Items.WEARABLE.has(item) or Items.BOXES.has(item) \
				or Items.MATERIALS.has(item) or Items.is_bait(item) or Items.is_fish(item) \
				or item in ["door_mover", "diamond_block", "weather_sunset", "weather_night"]):
			Save.add_item(item, amount)
	elif command == "gems" and args[0].is_valid_int():
		Save.add_gems(maxi(int(args[0]), -Save.gems))
	elif command == "level" and args.size() == 2 and args[0] in ["farming", "fishing"]:
		var level = clampi(int(args[1]), 1, Skills.MAX_LEVEL[args[0]])
		var total = 0
		for n in range(1, level):
			total += 50 + 10 * n
		Save.add_xp(args[0], total - int(Save.xp.get(args[0], 0)))
	elif command == "skills" and args[0] == "reset":
		Save.skills.clear()
		Save.xp.erase("farming_spent")
	elif command == "skills" and args[0] == "max":
		var all = Skills.fishing_list()
		for key in Skills.FARMING:
			all.append(Skills.FARMING[key].merged({"id": key}))
		for skill in all:
			Save.skills[skill.id] = skill.max

# ---------- SERVER: MOVEMENT CHECK ----------

# Staff "pull" moves a player on purpose
func allowed(id, at):
	pulls[id] = at
	return at

func allow_move(id, at, inside):
	var world_name = Net.sessions[id].world
	if not inside or not Net.actions.worlds.has(world_name):
		moves.erase(id)
		return true
	var state = Net.actions.worlds[world_name]
	var door = Vector2(state.door) * 32.0 + Vector2(16, 16)
	var now = Time.get_ticks_msec()
	if not moves.has(id) or moves[id].world != world_name:      # everyone starts at the door
		moves[id] = {"at": door, "time": now - 500, "world": world_name, "told": 0}
	var last = moves[id]
	var time = clampf((now - last.time) / 1000.0, 0.07, 1.0)
	var step = at - last.at
	var ok = absf(step.x) <= 240.0 * time + 40.0 and step.y >= -(340.0 * time + 40.0) \
		and step.y <= 1800.0 * time + 64.0 and not in_wall(state, at)
	if at.distance_to(door) < 64.0:      # respawn or kicked to the door
		ok = true
	if pulls.has(id) and at.distance_to(pulls[id]) < 64.0:
		pulls.erase(id)
		ok = true
	if ok or Net.social.rank_of(account_of(id)) >= Net.social.MODERATOR:     # staff may fly and noclip
		last.at = at
		last.time = now
		return true
	if now - last.told > 500:
		last.told = now
		Net.social.order.rpc_id(id, "move", last.at)      # snap back
		print("MOVE rejected: " + account_of(id))
	return false

func in_wall(state, at):
	var block = state.layers.ground.get(Vector2i((at / 32.0).floor()), "")
	return block != "" and Blocks.kind(block) != "platform"

# ---------- GAME ----------

func send(kind, info):
	if Net.logged_in and Net.online():
		ask.rpc_id(1, kind, info)

@rpc("authority", "call_remote", "reliable")
func got(kind: String, info: Dictionary):
	var world = Save.world if Net.in_world() else null
	if kind == "sync":
		if not Save.account:      # first time: keep the offline save safe, then switch
			Save.save_now()
			Save.account = true
			Save.hotbar = info.hotbar
			Save.locked = info.locked
		Save.gems = info.gems
		Save.inventory.clear()
		Save.inventory.merge(info.inventory)
		Save.equipped = info.equipped
		Save.xp = info.xp
		Save.skills = info.skills
		Save.kit = 999      # the server hands out test items, not the game
		if world and world.hud:
			world.hud.refresh()
		return
	if world == null:
		return
	var fishing = world.fishing
	if kind == "hooked" and fishing.state == "wait":
		fishing.catch = info
		world.hud.close_menu()
		world.hud.close_window()
		fishing.state = "game"
		fishing.reel.start()
	elif kind == "landed":
		fishing.catch.merge(info, true)
		fishing.waiting = false
		world.hud.refresh()

func go_offline():
	Save.account = false
	Save.gems = 0
	Save.inventory.clear()
	Save.hotbar = []
	Save.locked = []
	Save.equipped = {}
	Save.xp = {}
	Save.skills = {}
	Save.kit = 0
	Save.load_player()

func _process(_delta):
	if Net.mode == "server":
		Save.account = true
		for id in known.keys():
			if not Net.sessions.has(id):
				known.erase(id)
				for table in [last_bite, hooked, landed, moves, pulls, sent]:
					table.erase(id)
		for id in Net.sessions:
			if not known.has(id):
				known[id] = account_of(id)
				sync(id)
	elif Save.account and not (Net.logged_in and Net.online()):
		go_offline()
