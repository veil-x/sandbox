extends RefCounted
# SERVER RULES: one online world as plain data. Every change is checked and made here.
# Each action returns {"ops": what everyone sees, "grant": what the player gets, "toast": message}

const Blocks = preload("res://block_db.gd")
const Items = preload("res://items.gd")
const Skills = preload("res://skills.gd")
const Balance = preload("res://balance.gd")

const TILE = 32
const WIDTH = 100
const HEIGHT = 60
const REACH = 3               # 1 more than the game's, to allow for lag
const HEAL_MSEC = 4000
const MAX_STACK = 999
const MAX_STACKS = 20
const LAYERS = ["ground", "decoration", "background"]

var world_name = ""
var layers = {"ground": {}, "decoration": {}, "background": {}}
var trees = {}
var boxes = {}
var weather = {}              # cell -> [id, is_on]
var drops = {}                # cell -> [[item, count, stay], ...]
var door = Vector2i(50, 24)
var lock = {}                 # {"x", "y", "owner", "access": []}
var damage = {}
var dirty = false

var ops = []
var grant = {}
var toast = ""
var rank_now = 0              # staff rank of whoever is asking
var trusted_now = false

const MODERATOR = 1
const DEVELOPER = 3

func now():
	return Time.get_unix_time_from_system()

# ---------- LOADING AND SAVING (same format as a saved world) ----------

func load_data(data):
	for layer in LAYERS:
		for t in data.get(layer, []):
			layers[layer][Vector2i(int(t[0]), int(t[1]))] = t[2]
	door = Vector2i(int(data.door[0]), int(data.door[1]))
	for t in data.get("trees", []):
		trees[Vector2i(int(t.x), int(t.y))] = {"id": t.id, "start": t.start, "spliced": t.spliced, "grow": t.grow}
	for b in data.get("boxes", []):
		boxes[Vector2i(int(b.x), int(b.y))] = {"type": b.type, "ready_at": b.ready_at}
	for w in data.get("weather", []):
		weather[Vector2i(int(w[0]), int(w[1]))] = [w[2], w[3]]
	for d in data.get("drops", []):
		var cell = Vector2i(int(d[0]), int(d[1]))
		if not drops.has(cell):
			drops[cell] = []
		drops[cell].append([d[2], int(d[3]), bool(d[4])])
	lock = data.get("lock", {})
	if not lock.is_empty():     # older locks were walk-through: make them solid
		var at = Vector2i(int(lock.x), int(lock.y))
		if layers.decoration.get(at, "") == "world_lock" and not layers.ground.has(at):
			layers.decoration.erase(at)
			layers.ground[at] = "world_lock"
			dirty = true

func to_data():
	var data = {"door": [door.x, door.y], "trees": [], "boxes": [], "drops": [], "lock": lock,
		"weather": weather_list()}
	for layer in LAYERS:
		data[layer] = layers[layer].keys().map(func(c): return [c.x, c.y, layers[layer][c]])
	for c in trees:
		var t = trees[c].duplicate()
		t.x = c.x
		t.y = c.y
		data.trees.append(t)
	for c in boxes:
		data.boxes.append({"x": c.x, "y": c.y, "type": boxes[c].type, "ready_at": boxes[c].ready_at})
	for c in drops:
		for s in drops[c]:
			data.drops.append([c.x, c.y, s[0], s[1], s[2]])
	return data

func weather_list():
	return weather.keys().map(func(c): return [c.x, c.y, weather[c][0], weather[c][1]])

# ---------- PERMISSIONS ----------

func owner_name():
	return lock.get("owner", "")

func can_build(who):
	return lock.is_empty() or owner_name() == who or lock.access.has(who)

# Staff may build in any world
func may_build(who):
	return rank_now >= MODERATOR or can_build(who)

# The owner's powers. The developer has them everywhere
func is_boss(who):
	return rank_now >= DEVELOPER or owner_name() == who

# Taking things into your bag. An untrusted moderator can't in a world locked by someone else
func may_keep(who):
	if rank_now != MODERATOR or trusted_now or can_build(who):
		return true
	toast = "Only trusted moderators can take items from locked worlds"
	return false

func denied():
	toast = "This world is locked by " + owner_name().to_upper()

# ---------- ONE REQUEST ----------

# who = account name in lowercase, at = where the server last saw them,
# others = positions of everyone in the world
func act(who, request, at, others, powers = {}):
	rank_now = powers.get("rank", 0)
	trusted_now = powers.get("trusted", false)
	ops = []
	grant = {}
	toast = ""
	var kind = str(request.get("kind", ""))
	var cell = request.get("cell")
	if kind in ["lock_add", "lock_remove", "lock_key"]:
		lock_change(who, kind, str(request.get("who", "")).to_lower(), others)
	elif cell is Vector2i and inside(cell):
		var here = Vector2i((at / TILE).floor())
		var gap = (cell - here).abs()
		var near = rank_now >= DEVELOPER or (gap.x <= REACH and gap.y <= REACH)
		match kind:
			"punch":
				if near:
					punch(who, cell, request)
			"wrench":
				if near:
					wrench(who, cell)
			"place":
				place(who, cell, str(request.get("item", "")), near, request, others)
			"drop":
				throw_item(cell, str(request.get("item", "")), int(request.get("amount", 0)), near)
			"pickup":
				if near:
					pickup(who, cell, str(request.get("item", "")), int(request.get("want", 0)))
	if not ops.is_empty():
		dirty = true
	return {"ops": ops, "grant": grant, "toast": toast}

func inside(cell):
	return cell.x >= 0 and cell.x < WIDTH and cell.y >= 0 and cell.y < HEIGHT

func give(item, amount = 1):
	if not grant.has("items"):
		grant.items = {}
	grant.items[item] = grant.items.get(item, 0) + amount

func give_xp(amount):
	grant.xp = grant.get("xp", 0) + amount

func rank(request, id):
	var ranks = request.get("skills", {})
	if not ranks is Dictionary:
		return 0
	return clampi(int(ranks.get(id, 0)), 0, Skills.FARMING[id].max)

# ---------- PUNCHING ----------

# Counts a hit. True when it has had enough
func hit(layer, cell, block, needed):
	var key = [layer, cell]
	var time = Time.get_ticks_msec()
	if not damage.has(key) or time - damage[key].time > HEAL_MSEC:
		damage[key] = {"hits": 0, "time": time}
	damage[key].hits += 1
	damage[key].time = time
	if damage[key].hits < needed:
		ops.append(["hit", layer, cell, block, damage[key].hits])
		return false
	damage.erase(key)
	return true

func punch(who, cell, request):
	if not may_build(who):
		denied()
		return
	if trees.has(cell):
		var ripe = now() - trees[cell].start >= trees[cell].grow
		if ripe or hit("tree", cell, "leaves", 3):
			harvest(cell, ripe, request)
		return
	if weather.has(cell):
		var on = not weather[cell][1]
		for c in weather:
			weather[c][1] = false
		weather[cell][1] = on
		ops.append(["weather", weather_list()])
		return
	if boxes.has(cell):
		punch_box(who, cell, request)
		return
	for layer in LAYERS:
		var block = layers[layer].get(cell, "")
		if block == "" or Items.WATERS.has(block):
			continue
		if block in ["bedrock", "door"]:
			return
		if block == "world_lock" and not is_boss(who):
			toast = "Only the owner can break the World Lock"
			return
		if not hit(layer, cell, block, 3):
			return
		layers[layer].erase(cell)
		ops.append(["break", layer, cell, block])
		if block == "world_lock":
			lock = {}
			give("world_lock")
			grant.remove_key = "world_key_" + world_name
			toast = "World unlocked"
		else:
			roll_drops(block, cell)
			give_xp(Skills.block_xp(Blocks.info(block).get("rarity", 0)))
		settle(cell + Vector2i.UP)
		return

func roll_drops(block, cell):
	var result = Balance.roll_break(Blocks.info(block))
	var has_money = drops.get(cell, []).any(func(s): return s[0] in ["gem", "diamond_block"])
	if result.gems > 0 and not has_money:
		add_drop(cell, "gem", result.gems, true)
	if result.seed:
		add_drop(cell, block + "_seed", 1, true)

func harvest(cell, ripe, request):
	var tree = trees[cell]
	trees.erase(cell)
	ops.append(["tree", cell, null])
	ops.append(["burst", cell, "leaves"])
	if ripe:
		var result = Balance.roll_harvest(Blocks.info(tree.id),
			rank(request, "seed_saver") * Skills.PER_LEVEL, rank(request, "extra_harvest") * Skills.PER_LEVEL)
		add_drop(cell, tree.id, result.blocks, true)
		if result.seed:
			add_drop(cell, tree.id + "_seed", 1, true)
		give_xp(Skills.HARVEST_XP)
	elif not tree.spliced or randf() < 0.5:
		add_drop(cell, tree.id + "_seed", 1, true)

func punch_box(who, cell, request):
	var box = boxes[cell]
	if now() < box.ready_at:
		if may_keep(who) and hit("box", cell, "", 3):
			boxes.erase(cell)
			ops.append(["box", cell, null])
			give(box.type)
		return
	var envs = []
	var sent = request.get("envs", [])
	if sent is Array:
		envs = sent.filter(func(e): return Items.ENVIRONMENTS.has(e))
	if envs.is_empty():
		envs = ["normal"]
	var info = Items.BOXES[box.type]
	var got = {}
	for i in info.amount:
		var bait = "worm_bait" if box.type == "basic_box" else envs.pick_random() + "_bait"
		got[bait] = got.get(bait, 0) + 1
	for bait in got:
		if room(cell, bait) < got[bait]:
			toast = "This tile is full. Pick some items up first"
			return
	for bait in got:
		add_drop(cell, bait, got[bait], true)
	box.ready_at = now() + info.seconds
	ops.append(["box", cell, box.duplicate()])
	toast = "Bait dropped"

func wrench(who, cell):
	if "world_lock" in [layers.decoration.get(cell, ""), layers.ground.get(cell, "")]:
		if is_boss(who):
			grant.lock_menu = true
		else:
			toast = "World owned by " + owner_name().to_upper()
	elif weather.has(cell):
		if not may_build(who):
			denied()
			return
		if not may_keep(who):
			return
		give(weather[cell][0])
		weather.erase(cell)
		ops.append(["weather", weather_list()])

# ---------- PLACING ----------

func is_free(cell):
	return not layers.ground.has(cell) and not layers.decoration.has(cell) \
		and not trees.has(cell) and not boxes.has(cell) and not weather.has(cell)

# The player already took the item out of their bag, so give it back if refused
func place(who, cell, item, near, request, others):
	if not near or not try_place(who, cell, item, request, others):
		give(item)

func try_place(who, cell, item, request, others):
	if cell.y >= HEIGHT - 2:
		return false
	if not may_build(who):
		denied()
		return false
	var below = layers.ground.has(cell + Vector2i.DOWN)
	if item.ends_with("_seed"):
		var id = item.trim_suffix("_seed")
		if not Blocks.farmable(id):
			return false
		var spliced = false
		if trees.has(cell):
			var tree = trees[cell]
			if tree.spliced or now() - tree.start >= tree.grow:
				return false
			id = Blocks.splice(tree.id, id)
			if id == "":
				return false
			spliced = true
		elif not (is_free(cell) and below):
			return false
		var grow = float(Blocks.info(id).grow) * (1.0 - rank(request, "grow_time") * Skills.PER_LEVEL)
		trees[cell] = {"id": id, "start": now(), "spliced": spliced, "grow": grow}
		ops.append(["tree", cell, trees[cell].duplicate()])
		return true
	if item == "door_mover":
		var floor_block = layers.ground.get(cell + Vector2i.DOWN, "")
		if not (is_free(cell) and below) or floor_block in ["lava", "spikes"]:
			return false
		layers.decoration.erase(door)
		ops.append(["tile", "decoration", door, ""])
		door = cell
		layers.decoration[cell] = "door"
		ops.append(["door", cell])
		return true
	if Items.BOXES.has(item):
		if not is_free(cell):
			return false
		boxes[cell] = {"type": item, "ready_at": now() + Items.BOXES[item].seconds}
		ops.append(["box", cell, boxes[cell].duplicate()])
		return true
	if item.begins_with("weather_"):
		if not is_free(cell) or not item in ["weather_sunset", "weather_night"]:
			return false
		weather[cell] = [item, false]
		ops.append(["weather", weather_list()])
		return true
	if not Blocks.has(item) or item in ["bedrock", "door"]:
		return false
	var layer = "ground"
	if Blocks.kind(item) == "background":
		layer = "background"
	elif Blocks.kind(item) in ["decor", "liquid"]:
		layer = "decoration"
	if layer == "background":
		if layers.background.has(cell) or layers.ground.has(cell):
			return false
	elif not is_free(cell):
		return false
	if layer == "ground":     # never trap a player inside a block
		var square = Rect2(Vector2(cell * TILE), Vector2(TILE, TILE))
		for at in others:
			if square.intersects(Rect2(at + Vector2(-10, -14), Vector2(20, 30))):
				return false
	if item == "world_lock":
		if not lock.is_empty():
			toast = "This world already has a World Lock"
			return false
		lock = {"x": cell.x, "y": cell.y, "owner": who, "access": []}
		toast = "You now own this world"
	layers[layer][cell] = item
	ops.append(["tile", layer, cell, item])
	if layer == "ground":
		settle(cell)
	return true

# ---------- WORLD LOCK SETTINGS (owner only) ----------

func lock_change(who, kind, target, others_names):
	if lock.is_empty() or not is_boss(who):
		return
	if kind == "lock_key":
		give("world_key_" + world_name)
		return
	if kind == "lock_add":
		if target != owner_name() and not lock.access.has(target) and others_names.has(target):
			lock.access.append(target)
	else:
		lock.access.erase(target)
	dirty = true
	grant.lock_menu = true

# ---------- DROPPED ITEMS ----------

func room(cell, item):
	var stacks = drops.get(cell, [])
	var space = (MAX_STACKS - stacks.size()) * MAX_STACK
	for s in stacks:
		if s[0] == item:
			space += MAX_STACK - s[1]
	return space

# Returns how many fit
func add_drop(cell, item, amount, stay):
	var left = amount
	var stacks = drops.get(cell, [])
	for s in stacks:
		if left > 0 and s[0] == item and s[1] < MAX_STACK:
			var moved = mini(left, MAX_STACK - s[1])
			s[1] += moved
			s[2] = s[2] or stay
			left -= moved
	while left > 0 and stacks.size() < MAX_STACKS:
		var moved = mini(left, MAX_STACK)
		stacks.append([item, moved, stay])
		left -= moved
	if not stacks.is_empty():
		drops[cell] = stacks
		ops.append(["drops", cell, stacks.duplicate(true)])
	return amount - left

func rest_cell(cell):
	while cell.y < HEIGHT - 1 and not layers.ground.has(cell + Vector2i.DOWN):
		cell.y += 1
	return cell

func throw_item(cell, item, amount, near):
	if amount <= 0:
		return
	var added = 0
	if near and not item.begins_with("world_key_") and item not in ["gem", ""]:
		added = add_drop(rest_cell(cell), item, amount, false)
	if added < amount:
		give(item, amount - added)

# Thrown items fall, or pop up if a block was placed on them
func settle(cell):
	if not drops.has(cell):
		return
	var to = cell + Vector2i.UP if layers.ground.has(cell) else rest_cell(cell)
	if to == cell or to.y < 0:
		return
	var staying = drops[cell].filter(func(s): return s[2])
	var moving = drops[cell].filter(func(s): return not s[2])
	if moving.is_empty():
		return
	drops[cell] = staying
	ops.append(["drops", cell, staying.duplicate(true)])
	if staying.is_empty():
		drops.erase(cell)
	for s in moving:
		add_drop(to, s[0], s[1], false)

func pickup(who, cell, item, want):
	if not may_keep(who):
		return
	var stacks = drops.get(cell, [])
	for s in stacks:
		if s[0] != item:
			continue
		var taken = s[1] if item == "gem" else clampi(want, 0, s[1])
		if taken <= 0:
			return
		s[1] -= taken
		if item == "gem":
			grant.gems = taken
		else:
			give(item, taken)
		if s[1] <= 0:
			stacks.erase(s)
		ops.append(["drops", cell, stacks.duplicate(true)])
		if stacks.is_empty():
			drops.erase(cell)
		return
