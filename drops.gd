extends Node2D
# Items lying in the world, kept as stacks on each tile

const Items = preload("res://items.gd")

const MAX_STACK = 999          # of the same item in one stack
const MAX_STACKS = 20          # stacks on one tile
const CURRENCY = ["gem", "diamond_block"]   # a tile with one gets no new gems
const PICKUP_DELAY = 0.4       # lets you see it before it is collected
const PICKUP_RANGE = 24.0      # pixels from the player
const FALL_GRAVITY = 600.0
const SPREAD = [0, -8, 8, -4, 4]   # so stacks on one tile don't hide each other
const FLOAT_HEIGHT = 3.0       # pixels a resting drop rises above its spot
const FLOAT_TIME = 2.0         # seconds for one up and down (higher = slower)

var world
var tiles = {}   # cell -> list of stacks

func solid(cell):
	return not world.is_empty(world.ground, cell)

# Where something dropped at this cell ends up
func rest_cell(cell):
	while cell.y < world.HEIGHT - 1 and not solid(cell + Vector2i.DOWN):
		cell.y += 1
	return cell

# How many more of this item fit on the tile
func room(cell, item):
	var stacks = tiles.get(cell, [])
	var space = (MAX_STACKS - stacks.size()) * MAX_STACK
	for stack in stacks:
		if stack.item == item:
			space += MAX_STACK - stack.count
	return space

# Drops items at a cell. Returns how many fit
# held = the player dropped it, so it waits until they step away
# stay = from breaking: it never falls or moves
func add(cell, item, amount, held = false, stay = false):
	var at = cell if stay else rest_cell(cell)
	return put(at, item, amount, held, world.ground.map_to_local(cell), stay)

func has_currency(cell):
	return tiles.get(cell, []).any(func(stack): return CURRENCY.has(stack.item))

func put(cell, item, amount, held, from, stay = false):
	var left = amount
	var stacks = tiles.get(cell, [])
	for stack in stacks:       # top up matching stacks first
		if left > 0 and stack.item == item and stack.count < MAX_STACK:
			var moved = min(left, MAX_STACK - stack.count)
			set_count(stack, stack.count + moved)
			left -= moved
			stack.stay = stack.stay or stay
			if held:
				stack.held = true
				stack.age = 0.0
	while left > 0 and stacks.size() < MAX_STACKS:
		var moved = min(left, MAX_STACK)
		stacks.append(new_stack(item, moved, held, from))
		stacks[-1].stay = stay
		left -= moved
	if not stacks.is_empty():
		tiles[cell] = stacks
	if left < amount:
		Save.changed()
	return amount - left

func new_stack(item, count, held, from):
	var node = Node2D.new()
	node.position = from
	var art = Node2D.new()      # everything you see, so it can float inside the node
	art.name = "art"
	node.add_child(art)
	if item.ends_with("_seed"):
		art.add_child(world.drop_picture(load("res://sprites/seed.png"), world.DROP_SIZE))
		var mini = world.drop_picture(world.texture_for(item.trim_suffix("_seed")), world.DROP_MINI_SIZE)
		mini.position = Vector2(4, 4)
		art.add_child(mini)
	elif item != "gem":
		var texture = world.texture_for(item)
		art.add_child(world.drop_picture(texture, world.DROP_SIZE))
	var label = Label.new()
	label.name = "count"
	label.position = Vector2(1, -1)
	label.scale = Vector2(0.35, 0.35)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.visible = item != "gem"
	art.add_child(label)
	add_child(node)
	var stack = {"node": node, "item": item, "count": 0, "art": art, "age": 0.0,
		"speed": -120.0, "held": held, "warned": false, "stay": false, "float": 0.0}
	set_count(stack, count)
	return stack

func set_count(stack, count):
	stack.count = count
	stack.art.get_node("count").text = str(count) if count > 1 else ""
	if stack.item == "gem":
		show_gems(stack.art, count)

# value, width in pixels, tint
const GEM_SIZES = [[50, 16.0, Color("ffd23f")], [10, 13.0, Color("ff7ad9")],
	[5, 10.0, Color("7dff8a")], [1, 7.0, Color.WHITE]]
const MAX_GEMS_SHOWN = 8
const GEM_SPOTS = [Vector2(0, 0), Vector2(-7, 2), Vector2(7, 2), Vector2(-3, -5),
	Vector2(4, -5), Vector2(-10, -3), Vector2(10, -3), Vector2(0, -9)]

# Splits the value into separate gems: bigger gem = worth more
func show_gems(art, value):
	for child in art.get_children():
		if child is Sprite2D:
			art.remove_child(child)
			child.queue_free()
	var shown = 0
	for size in GEM_SIZES:
		while value >= size[0] and shown < MAX_GEMS_SHOWN:
			var gem = world.drop_picture(load("res://sprites/gem.png"), size[1])
			gem.position = GEM_SPOTS[shown]
			gem.modulate = size[2]
			art.add_child(gem)
			value -= size[0]
			shown += 1

# The place on the floor of a tile for the stack at this position in the list
func spot(cell, index):
	return world.ground.map_to_local(cell) + Vector2(SPREAD[index % SPREAD.size()],
		(world.TILE - world.DROP_SIZE) / 2.0 - 4 * (index / SPREAD.size()))

func _process(delta):
	if Save.online_world.is_empty():     # online: the server moves drops
		for cell in tiles.keys():
			settle(cell)
	for cell in tiles.keys():
		var stacks = tiles[cell]
		var index = 0
		for stack in stacks.duplicate():
			move(stack, spot(cell, index), delta)
			try_pickup(stack, spot(cell, index), delta)
			if stack.count <= 0:
				stack.node.queue_free()
				stacks.erase(stack)
			else:
				index += 1
		if stacks.is_empty():
			tiles.erase(cell)

# Falls if the floor is gone, pops up if a block was placed on it
func settle(cell):
	if not tiles.has(cell):
		return
	var to = cell
	if solid(cell):
		to += Vector2i.UP
	elif cell.y < world.HEIGHT - 1 and not solid(cell + Vector2i.DOWN):
		to += Vector2i.DOWN
	if to == cell or to.y < 0:
		return
	var stacks = tiles[cell]
	for stack in stacks.duplicate():
		if stack.stay:
			continue
		transfer(stack, to)
		if stack.count <= 0:
			stack.node.queue_free()
			stacks.erase(stack)
		elif tiles.get(to, []).has(stack):
			stacks.erase(stack)
	if stacks.is_empty():
		tiles.erase(cell)

# Moves a stack to another tile, as much as fits
func transfer(stack, to):
	var target = tiles.get(to, [])
	for other in target:
		if other.item == stack.item and other.count < MAX_STACK:
			var moved = min(stack.count, MAX_STACK - other.count)
			set_count(other, other.count + moved)
			set_count(stack, stack.count - moved)
	if stack.count > 0 and target.size() < MAX_STACKS:
		target.append(stack)
		tiles[to] = target

# A little hop, then down onto its spot
func move(stack, target, delta):
	var node = stack.node
	stack.speed = min(stack.speed + FALL_GRAVITY * delta, 300.0)
	node.position.x = move_toward(node.position.x, target.x, 80.0 * delta)
	node.position.y += stack.speed * delta
	if stack.speed > 0 and node.position.y >= target.y:
		node.position.y = target.y
		stack.speed = 0.0
	bob(stack, delta)

# Floats slowly up and down once it has landed
func bob(stack, delta):
	var lift = 0.0
	if stack.speed == 0.0:
		stack.float += delta
		lift = -FLOAT_HEIGHT * (1.0 - cos(stack.float * TAU / FLOAT_TIME)) / 2.0
	else:
		stack.float = 0.0
	var art = stack.node.get_node("art")
	art.position.y = move_toward(art.position.y, lift, 12.0 * delta)

func try_pickup(stack, resting_at, delta):
	stack.age += delta
	var player = world.get_node("Player")
	if stack.held:
		if resting_at.distance_to(player.position) < PICKUP_RANGE:
			return
		stack.held = false
	if Net.social.pickup_off:      # switched off in the staff tools
		return
	if player.is_dead or stack.age < PICKUP_DELAY \
			or stack.node.position.distance_to(player.position) >= PICKUP_RANGE:
		return
	if not Save.online_world.is_empty():
		Net.actions.pickup(world, stack)
		return
	var added = stack.count
	if stack.item == "gem":
		Save.add_gems(added)
	else:
		added = Save.add_item(stack.item, stack.count)
	if added > 0:
		set_count(stack, stack.count - added)
		world.hud.refresh()
	if stack.count > 0 and not stack.warned:     # the rest stays on the ground
		stack.warned = true
		world.hud.toast("%s is full (%d)" % [Items.title(stack.item), Save.max_stack()])

# ---------- SAVING ----------

func data():
	var list = []
	for cell in tiles:
		for stack in tiles[cell]:
			list.append([cell.x, cell.y, stack.item, stack.count, stack.stay])
	return list

func load_data(list):
	for entry in list:
		if entry.size() >= 4:
			var cell = Vector2i(int(entry[0]), int(entry[1]))
			put(cell, Save.current_id(entry[2]), int(entry[3]), false, world.ground.map_to_local(cell),
				entry.size() > 4 and entry[4])
		else:      # older saves stored one item at a pixel position
			var cell = world.ground.local_to_map(Vector2(entry[0], entry[1]))
			put(cell, Save.current_id(entry[2]), 1, false, world.ground.map_to_local(cell))
	for cell in tiles:
		for i in tiles[cell].size():
			tiles[cell][i].node.position = spot(cell, i)
			tiles[cell][i].speed = 0.0
