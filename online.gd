extends Node
# Actions in online worlds. A child of Net, so the same path exists on the game and the server.
# Game -> server: "please do this". Server -> game: "this changed" and "you got this".

const WorldState = preload("res://world_state.gd")
const WorldGen = preload("res://world_gen.gd")
const Skills = preload("res://skills.gd")
const Items = preload("res://items.gd")
const SAVE_SECONDS = 3.0

var worlds = {}          # server: name -> world_state
var save_timer = SAVE_SECONDS
var punch_times = {}     # server: peer id -> last punch
var clock_offset = 0.0   # game: my clock minus the server's
var waiting_ops = []     # game: changes that arrived while the world was loading
var held = {}            # game: items I just threw, not to be picked up right away
var asked = {}           # game: pickups already requested
var owner_note = ""

func online_world():
	return not Save.online_world.is_empty()

# ---------- SERVER ----------

# Called by Net when someone joins. Returns the world to send, or {}
func open_world(world_name, _player):
	if not worlds.has(world_name):
		var data = Net.db.load_world(world_name)
		if data.is_empty():
			if Net.db.world_count() >= int(Net.config.max_worlds):
				return {}
			data = WorldGen.generate()
			Net.db.save_world(world_name, data)
		var state = WorldState.new()
		state.world_name = world_name
		state.load_data(data)
		worlds[world_name] = state
	var out = worlds[world_name].to_data()
	out.now = Time.get_unix_time_from_system()
	return out

func _process(delta):
	if Net.mode == "server":
		save_timer -= delta
		if save_timer <= 0.0:
			save_timer = SAVE_SECONDS
			for world_name in worlds:
				if worlds[world_name].dirty:
					Net.db.save_world(world_name, worlds[world_name].to_data())
					worlds[world_name].dirty = false
	elif online_world() and Net.in_world():
		if owner_note != "":
			Save.world.hud.toast(owner_note)
			owner_note = ""
		for op in waiting_ops:
			apply(Save.world, op)
		waiting_ops.clear()

# Everyone signed in to this world: peer id -> account name
func members(world_name):
	var found = {}
	for id in Net.sessions:
		if Net.sessions[id].world == world_name and multiplayer.get_peers().has(id):
			found[id] = Net.sessions[id].name.to_lower()
	return found

@rpc("any_peer", "call_remote", "reliable")
func request(data: Dictionary):
	var id = multiplayer.get_remote_sender_id()
	if Net.mode != "server" or not Net.sessions.has(id):
		return
	var world_name = Net.sessions[id].world
	if not worlds.has(world_name) or not Net.players.has(id):
		return
	var kind = str(data.get("kind", ""))
	if kind == "punch":     # no faster than the game allows
		var time = Time.get_ticks_msec()
		if time - punch_times.get(id, 0) < 150:
			return
		punch_times[id] = time
	if kind == "punch" and Net.social.is_hidden(id):
		reward.rpc_id(id, {}, "You can't punch while invisible")
		return
	var state = worlds[world_name]
	var here = members(world_name)
	var others = []
	if kind.begins_with("lock_"):
		others = here.values()
	else:
		for other in here:
			if Net.players.has(other) and Net.players[other].world == world_name:
				others.append(Net.players[other].at)
	if not Net.bags.prepare_action(id, data):
		return
	var result = state.act(Net.sessions[id].name.to_lower(), data, Net.players[id].at, others,
		Net.social.powers(Net.sessions[id].name))
	Net.bags.finish_action(id, result.grant)
	if not result.ops.is_empty():
		for other in here:
			changes.rpc_id(other, world_name, result.ops, other == id)
	if result.grant.has("lock_menu"):
		result.grant.lock_menu = {"access": state.lock.get("access", []), "here": here.keys().filter(func(p): return not Net.social.is_hidden(p) and Net.social.disguise_of(p).is_empty()).map(func(p): return here[p]),
			"owner": state.owner_name()}
	if not result.grant.is_empty() or result.toast != "":
		reward.rpc_id(id, result.grant, result.toast)
	Net.bags.sync(id)

# ---------- GAME: ASKING ----------

func send(data):
	if Net.online() and Net.logged_in:
		request.rpc_id(1, data)

func ranks():
	var out = {}
	for id in Skills.FARMING:
		out[id] = Skills.rank(id)
	return out

func punch(world, cell):
	if world.in_reach(cell):
		send({"kind": "punch", "cell": cell, "skills": ranks(), "envs": world.unlocked_environments()})

# Any selected item except bait (fishing stays in the game)
func use(world, item, point):
	if not Net.online():
		return
	var cell = world.ground.local_to_map(point)
	if item == "punch":
		world.punch(point)
	elif item == "wrench":
		if world.in_reach(cell):
			send({"kind": "wrench", "cell": cell})
			world.mouse_held = false
	elif world.is_placeable(item) and world.can_place(item, cell):
		world.use_up(item)     # the server gives it back if it says no
		Sound.play("place")
		send({"kind": "place", "cell": cell, "item": item, "skills": ranks()})
		if not is_tile(world, item):
			world.mouse_held = false

func is_tile(world, item):
	return world.BLOCKS.has(item) and item != "world_lock"

func drop(world, item, cell, amount):
	if not Net.online() or not Save.remove_item(item, amount):
		return
	for slot in Save.equipped.keys():
		if Save.equipped[slot] == item and Save.inventory.get(item, 0) == 0:
			Save.toggle_equip(slot, item)
	held[[cell, item]] = true
	Sound.play("place")
	world.hud.refresh()
	send({"kind": "drop", "cell": cell, "item": item, "amount": amount})

func pickup(world, stack):
	for cell in world.drops.tiles:
		if world.drops.tiles[cell].has(stack):
			var key = [cell, stack.item]
			var time = Time.get_ticks_msec()
			# the server may refuse an untrusted moderator: ask (and be told) less often
			var wait = 4000 if Net.social.my_rank == Net.social.MODERATOR and not Net.social.trusted else 600
			if time - asked.get(key, -wait) < wait:
				return
			var want = stack.count if stack.item == "gem" else mini(stack.count, Save.room(stack.item))
			if want > 0:
				asked[key] = time
				send({"kind": "pickup", "cell": cell, "item": stack.item, "want": want})
			return

# ---------- GAME: RECEIVING ----------

# Called before the world is built: moves server times onto this device's clock
func prepare(data):
	clock_offset = Time.get_unix_time_from_system() - data.get("now", Time.get_unix_time_from_system())
	for tree in data.trees:
		tree.start += clock_offset
	for box in data.boxes:
		box.ready_at += clock_offset
	waiting_ops.clear()
	held.clear()
	asked.clear()
	var lock = data.get("lock", {})
	owner_note = "" if lock.is_empty() else "World owned by " + str(lock.owner).to_upper()

@rpc("authority", "call_remote", "reliable")
func changes(world_name: String, ops: Array, mine: bool):
	if not online_world() or world_name != Save.world_name:
		return
	for op in ops:
		if not mine and op[0] == "tile":
			op.append(false)     # someone else placed it: no fly-in from me
		waiting_ops.append(op)

func crack(world, key, depth, cell, hits):
	if not world.damaged.has(key):
		var mark = Sprite2D.new()
		mark.position = world.ground.map_to_local(cell)
		mark.z_index = depth
		world.add_child(mark)
		world.damaged[key] = {"hits": 0, "timer": 0.0, "mark": mark}
	var info = world.damaged[key]
	info.timer = world.HEAL_TIME
	info.mark.texture = load("res://sprites/crack_%d.png" % clampi(hits, 1, 2))
	return info.mark

func clear_cell(world, depth, cell):
	var key = Vector3i(cell.x, cell.y, depth)
	world.effects.stop(key)
	if world.damaged.has(key):
		world.remove_damage(key)

func apply(world, op):
	var layer_of = {"ground": world.ground, "decoration": world.decoration, "background": world.background}
	match op[0]:
		"hit":
			var cell = op[2]
			Sound.play("punch")
			if op[1] == "tree":
				world.effects.bump_tree(cell, crack(world, Vector3i(cell.x, cell.y, 0), -2, cell, op[4]))
			elif op[1] == "box":
				world.effects.bump_box(cell, crack(world, Vector3i(cell.x, cell.y, 1), 0, cell, op[4]))
			else:
				var layer = layer_of[op[1]]
				world.effects.bump_tile(layer, cell, crack(world, Vector3i(cell.x, cell.y, layer.z_index), layer.z_index, cell, op[4]))
				world.effects.burst(cell, world.effects.color_of(op[3]), world.effects.HIT_BITS)
		"break":
			var layer = layer_of[op[1]]
			clear_cell(world, layer.z_index, op[2])
			Sound.play("break")
			world.effects.burst(op[2], world.effects.color_of(op[3]), world.effects.BREAK_BITS)
			layer.erase_cell(op[2])
			world.update_around(layer, op[2])
		"tile":
			var layer = layer_of[op[1]]
			clear_cell(world, layer.z_index, op[2])
			if op[3] == "":
				layer.erase_cell(op[2])
			else:
				world.place(layer, op[2].x, op[2].y, op[3])
			world.update_around(layer, op[2])
			if op[3] != "" and op.size() == 4:
				world.effects.fly_tile(layer, op[2], op[3])
		"door":
			world.door_cell = op[1]
			world.place(world.decoration, op[1].x, op[1].y, "door")
		"tree":
			clear_cell(world, 0, op[1])
			world.farm.in_flight.erase(op[1])
			if op[2] == null:
				world.farm.trees.erase(op[1])
			else:
				var tree = op[2].duplicate()
				tree.start += clock_offset
				world.farm.trees[op[1]] = tree
		"burst":
			Sound.play("break")
			world.effects.burst(op[1], world.effects.color_of(op[2]), world.effects.BREAK_BITS)
		"box":
			clear_cell(world, 1, op[1])
			if world.boxes.placed.has(op[1]):
				world.boxes.pictures[op[1]].queue_free()
				world.boxes.pictures.erase(op[1])
				world.boxes.placed.erase(op[1])
			if op[2] != null:
				world.boxes.add(op[1], op[2].type, op[2].ready_at + clock_offset)
		"weather":
			for cell in world.weather.pictures:
				world.weather.pictures[cell].queue_free()
			world.weather.pictures.clear()
			world.weather.machines.clear()
			world.weather.active = null
			world.weather.load_data(op[1])
			world.weather.sky.queue_redraw()
		"drops":
			set_drops(world, op[1], op[2])

func set_drops(world, cell, stacks):
	for old in world.drops.tiles.get(cell, []):
		old.node.queue_free()
	world.drops.tiles.erase(cell)
	var made = []
	for s in stacks:
		var waiting = held.has([cell, s[0]])
		var stack = world.drops.new_stack(s[0], s[1], waiting, world.ground.map_to_local(cell))
		stack.stay = s[2]
		stack.speed = 0.0
		stack.node.position = world.drops.spot(cell, made.size())
		made.append(stack)
		asked.erase([cell, s[0]])
		held.erase([cell, s[0]])
	if not made.is_empty():
		world.drops.tiles[cell] = made

@rpc("authority", "call_remote", "reliable")
func reward(grant: Dictionary, message: String):
	var world = Save.world if Net.in_world() else null
	for item in grant.get("items", {}):
		if item.begins_with("world_key_") and Save.inventory.get(item, 0) > 0:
			continue
		Save.add_item(item, grant.items[item])
	if grant.has("gems"):
		Save.add_gems(grant.gems)
	if grant.has("remove_key") and Save.inventory.has(grant.remove_key):
		Save.remove_item(grant.remove_key, Save.inventory.get(grant.remove_key, 0))
	var level_up = ""
	if grant.has("xp"):
		level_up = Skills.gain("farming", grant.xp)
	Save.changed()
	if world == null:
		return
	world.hud.refresh()
	for text in [message, level_up]:
		if text != "":
			world.hud.toast(text)
	if grant.has("lock_menu"):
		lock_window(world, grant.lock_menu)

# ---------- WORLD LOCK WINDOW ----------

func lock_window(world, info):
	var hud = world.hud
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(300, 220)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hud.open_window("World Lock").add_child(view)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(list)
	list.add_child(hud.make_label("Owner: " + info.owner.to_upper()))
	var key = "world_key_" + Save.world_name
	if Save.inventory.get(key, 0) > 0:
		list.add_child(hud.make_label("You have the World Key"))
	else:
		list.add_child(hud.make_button("Get World Key", func():
			hud.close_window()
			send({"kind": "lock_key"})))
	list.add_child(hud.make_label("Players with access"))
	for who in info.access:
		list.add_child(hud.make_button("Remove " + who.to_upper(), func():
			send({"kind": "lock_remove", "who": who})))
	list.add_child(hud.make_label("Add a player who is here"))
	for who in info.here:
		if who != info.owner and not info.access.has(who):
			list.add_child(hud.make_button("Add " + who.to_upper(), func():
				send({"kind": "lock_add", "who": who})))
