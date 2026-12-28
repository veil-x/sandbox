extends RefCounted
# Builds a new world as plain data, in the same form as a saved world.
# Used by offline play (world.gd) and by the server (online.gd).

const Blocks = preload("res://block_db.gd")

const WIDTH = 100
const HEIGHT = 60
const SURFACE = 25
const STONE_TOP = 48       # no stone above about this row
const LAVA_TOP = 50

static func generate():
	var ground = {}
	var decoration = {}
	var background = {}
	var door = Vector2i(WIDTH / 2, SURFACE - 1)
	var stone = make_noise(0.11)
	var lava = make_noise(0.07)     # lower number = bigger pools

	for x in WIDTH:
		ground[Vector2i(x, SURFACE)] = "dirt"
		for y in range(SURFACE + 1, HEIGHT - 2):
			var cell = Vector2i(x, y)
			background[cell] = "dirt_background"
			if y >= LAVA_TOP and lava.get_noise_2d(x, y) > 0.22:
				ground[cell] = "lava"
			elif y >= STONE_TOP and stone.get_noise_2d(x, y) > 0.08:
				ground[cell] = "stone"
			else:
				ground[cell] = "dirt"
		ground[Vector2i(x, HEIGHT - 2)] = "bedrock"
		ground[Vector2i(x, HEIGHT - 1)] = "bedrock"

	# two ponds, one on each side of the door, with stepped sides
	for left in [randi_range(8, door.x - 18), randi_range(door.x + 10, WIDTH - 18)]:
		var width = randi_range(5, 8)
		var depth = 2 if width < 6 else randi_range(2, 3)
		for row in depth:
			for x in range(left + row, left + width - row):
				ground.erase(Vector2i(x, SURFACE + row))
				background[Vector2i(x, SURFACE + row)] = "dirt_background"
				decoration[Vector2i(x, SURFACE + row)] = "water"

	# trees and flowers
	var canopies = ["leaves", "apple_leaves", "autumn_leaves"]
	canopies.shuffle()
	var tree_count = 0
	var x = 3
	while x < WIDTH - 3:
		if abs(x - door.x) <= 4 or not ground.has(Vector2i(x, SURFACE)):
			pass
		elif randf() < 0.6 or tree_count < 3:
			add_tree(ground, decoration, x, canopies[tree_count % 3])
			tree_count += 1
		x += randi_range(6, 9)

	add_base_blocks(ground, decoration, background, door)

	for gx in WIDTH:
		var at = Vector2i(gx, SURFACE - 1)
		if not decoration.has(at) and not ground.has(at) and ground.get(at + Vector2i.DOWN) == "dirt" \
				and gx != door.x and randf() < 0.35:
			decoration[at] = "grass"
	decoration[door] = "door"

	return {"door": [door.x, door.y], "trees": [], "drops": [], "boxes": [], "weather": [],
		"ground": tiles(ground), "decoration": tiles(decoration), "background": tiles(background)}

static func make_noise(frequency):
	var noise = FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = frequency
	return noise

# Base blocks = no splice makes them, but some recipe needs them
static func natural_blocks():
	var needed = {}
	for pair in Blocks.recipes():
		for id in pair.split("+"):
			needed[id] = true
	return Blocks.base_blocks().filter(func(id): return needed.has(id))

# Makes sure every one of them is somewhere in the world
static func add_base_blocks(ground, decoration, background, door):
	var present = {}
	for layer in [ground, decoration, background]:
		for id in layer.values():
			present[id] = true
	var surface_spots = []
	for x in range(2, WIDTH - 2):
		var at = Vector2i(x, SURFACE - 1)
		if abs(x - door.x) > 2 and not ground.has(at) and not decoration.has(at) \
				and ground.has(at + Vector2i.DOWN):
			surface_spots.append(at)
	surface_spots.shuffle()

	for id in natural_blocks():
		if id == "grass":     # only placed on surface dirt
			continue
		if present.has(id) and not (id.begins_with("flower") or id == "mushroom"):
			continue
		match Blocks.kind(id):
			"background":
				for n in 3:
					clump(background, id, ground, 12)
			"decor":
				if id.begins_with("flower") or id == "mushroom":
					for n in 3:
						if not surface_spots.is_empty():
							decoration[surface_spots.pop_back()] = id
				else:     # cave things: small pockets underground
					for n in 6:
						var cell = random_dirt(ground)
						ground.erase(cell)
						decoration[cell] = id
			"liquid":
				pass      # water comes from the ponds
			_:
				for n in 3:
					clump(ground, id, ground, 8)

static func random_dirt(ground):
	while true:
		var cell = Vector2i(randi_range(1, WIDTH - 2), randi_range(SURFACE + 3, HEIGHT - 4))
		if ground.get(cell) == "dirt":
			return cell

# A small vein that only replaces dirt (backgrounds go behind any underground tile)
static func clump(layer, id, ground, size):
	var cell = random_dirt(ground)
	for n in size:
		if layer == ground:
			if ground.get(cell) == "dirt":
				ground[cell] = id
		else:
			layer[cell] = id
		cell += [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN].pick_random()
		cell.x = clampi(cell.x, 0, WIDTH - 1)
		cell.y = clampi(cell.y, SURFACE + 2, HEIGHT - 3)

static func add_tree(ground, decoration, x, canopy):
	for y in range(SURFACE - 3, SURFACE):
		decoration[Vector2i(x, y)] = "tree_trunk"
	var widths = [1, 2, 2, 1]     # canopy rows from top to bottom
	for row in 4:
		for dx in range(-widths[row], widths[row] + 1):
			var cell = Vector2i(x + dx, SURFACE - 7 + row)
			# apple and autumn leaves are solid blocks, normal leaves are not
			if Blocks.kind(canopy) == "solid":
				ground[cell] = canopy
			else:
				decoration[cell] = canopy

static func tiles(layer):
	return layer.keys().map(func(cell): return [cell.x, cell.y, layer[cell]])
