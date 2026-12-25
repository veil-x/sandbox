extends RefCounted
# Builds a new world as plain data, in the same form as a saved world.
# Used by offline play (world.gd) and by the server (net.gd).

const WIDTH = 100
const HEIGHT = 60
const SURFACE = 25
const LAVA_TOP = 50

static func generate():
	var ground = {}
	var decoration = {}
	var background = {}
	var door = Vector2i(WIDTH / 2, SURFACE - 1)
	var noise = FastNoiseLite.new()
	noise.seed = randi()
	noise.frequency = 0.12

	for x in WIDTH:
		ground[Vector2i(x, SURFACE)] = "dirt"
		var stone_top = 44 + int(noise.get_noise_2d(x, 200) * 6)
		for y in range(SURFACE + 1, HEIGHT - 2):
			background[Vector2i(x, y)] = "dirt_background"
			if y >= LAVA_TOP and noise.get_noise_2d(x, y) > 0.1:
				ground[Vector2i(x, y)] = "lava"
			elif y >= stone_top:
				ground[Vector2i(x, y)] = "stone"
			else:
				ground[Vector2i(x, y)] = "dirt"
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
	var x = 3
	while x < WIDTH - 3:
		if abs(x - door.x) <= 3 or not ground.has(Vector2i(x, SURFACE)):
			pass
		elif randf() < 0.5:
			add_tree(decoration, x)
		else:
			decoration[Vector2i(x, SURFACE - 1)] = "flower"
		x += randi_range(6, 9)
	for gx in WIDTH:
		var at = Vector2i(gx, SURFACE - 1)
		if not decoration.has(at) and ground.has(at + Vector2i.DOWN) and gx != door.x and randf() < 0.35:
			decoration[at] = "grass"
	decoration[door] = "door"

	return {"door": [door.x, door.y], "trees": [], "drops": [], "boxes": [], "weather": [],
		"ground": tiles(ground), "decoration": tiles(decoration), "background": tiles(background)}

static func add_tree(decoration, x):
	for y in range(SURFACE - 3, SURFACE):
		decoration[Vector2i(x, y)] = "tree_trunk"
	var widths = [1, 2, 2, 1]     # canopy rows from top to bottom
	for row in 4:
		for dx in range(-widths[row], widths[row] + 1):
			decoration[Vector2i(x + dx, SURFACE - 7 + row)] = "leaves"

static func tiles(layer):
	return layer.keys().map(func(cell): return [cell.x, cell.y, layer[cell]])
