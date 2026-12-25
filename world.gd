extends Node2D

const Items = preload("res://items.gd")
const Skills = preload("res://skills.gd")
const Blocks = preload("res://block_db.gd")
const Balance = preload("res://balance.gd")
const Effects = preload("res://effects.gd")

const TILE = 32
const WIDTH = 100
const HEIGHT = 60
const SURFACE = 25   # the top row of dirt (0 is the top of the world)
const LAVA_TOP = 50  # lava only appears from this row down
var BLOCKS = Blocks.ids()     # every block, from blocks.json

# Blocks listed here merge with neighbours in the same group.
# Any block NOT listed keeps its own border.
const MERGE = {
	"dirt": "soil",
	"dirt_background": "wall",
	"stone": "stone",
	"lava": "lava",
	"bedrock": "bedrock",
}
const TEST_STACK = 200  # TEMPORARY free blocks, seeds and baits
const TEST_KIT = 4      # given once per save; raise it to hand out test items again
const TEST_ALL_BLOCKS = false   # TEMPORARY: true also gives every block and seed (raise TEST_KIT too)
const TEST_FISHING = true   # TEMPORARY: all waters unlocked, water can be punched away
const SIDES = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var farm
var grid: Node2D
var boxes
var weather
var fishing
var effects
var door_cell = Vector2i(WIDTH / 2, SURFACE - 1)
const EDGE = 3   # thickness of a block's border in pixels

var tile_set: TileSet
var background: TileMapLayer
var decoration: TileMapLayer
var ground: TileMapLayer

func _ready():
	RenderingServer.set_default_clear_color(Color("5aa9e6"))
	make_tile_set()
	background = make_layer(-3, false)
	decoration = make_layer(-2, false)
	ground = make_layer(-1, true)
	make_farm()
	make_boxes_and_fishing()
	make_effects()
	make_drops()
	weather = load("res://weather.gd").new()
	weather.world = self
	weather.z_index = -2
	add_child(weather)
	var saved = Save.load_world()
	if saved.is_empty():
		generate_world()
	else:
		load_world(saved)
	add_wall(-16)
	add_wall(WIDTH * TILE + 16)
	setup_player()
	make_hud()
	Save.world = self      # everything is built, so saving is safe now
	Save.changed()
	Save.save_now()

# Turns each picture into a tile with a square collision box
func make_tile_set():
	tile_set = TileSet.new()
	tile_set.tile_size = Vector2i(TILE, TILE)
	tile_set.add_physics_layer()
	for i in BLOCKS.size():
		var source = TileSetAtlasSource.new()
		source.texture = texture_for(BLOCKS[i])
		source.texture_region_size = Vector2i(TILE, TILE)
		var shapes = 1
		if BLOCKS[i] == "leaves":     # leaves have 16 rounded shapes
			source.texture = load("res://sprites/leaves_round.png")
			shapes = 16
		elif MERGE.has(BLOCKS[i]):
			source.texture = make_merge_shapes(source.texture, BLOCKS[i])
			shapes = 16
		for n in shapes:
			source.create_tile(Vector2i(n, 0))
		tile_set.add_source(source, i)
		for n in shapes:
			var at = Vector2i(n, 0)
			source.create_alternative_tile(at, 1)     # invisible copy, used by effects.gd
			source.get_tile_data(at, 1).modulate = Color(1, 1, 1, 0)
			for alternative in 2:
				var data = source.get_tile_data(at, alternative)
				data.add_collision_polygon(0)
				var bottom = 16
				if Blocks.kind(BLOCKS[i]) == "platform":    # thin top you can jump up through
					bottom = -8
					data.set_collision_polygon_one_way(0, 0, true)
				data.set_collision_polygon_points(0, 0, PackedVector2Array([
					Vector2(-16, -16), Vector2(16, -16), Vector2(16, bottom), Vector2(-16, bottom)]))

func make_layer(depth, solid):
	var layer = TileMapLayer.new()
	layer.tile_set = tile_set
	layer.z_index = depth
	layer.collision_enabled = solid
	add_child(layer)
	return layer

func place(layer, x, y, block):
	layer.set_cell(Vector2i(x, y), BLOCKS.find(block), Vector2i.ZERO)

func generate_world():
	var noise = FastNoiseLite.new()   # smooth randomness, makes clumps
	noise.seed = randi()
	noise.frequency = 0.12

	for x in WIDTH:
		place(ground, x, SURFACE, "dirt")
		var stone_top = 44 + int(noise.get_noise_2d(x, 200) * 6)
		for y in range(SURFACE + 1, HEIGHT - 2):
			place(background, x, y, "dirt_background")
			if y >= LAVA_TOP and noise.get_noise_2d(x, y) > 0.1:
				place(ground, x, y, "lava")
			elif y >= stone_top:
				place(ground, x, y, "stone")
			else:
				place(ground, x, y, "dirt")
		place(ground, x, HEIGHT - 2, "bedrock")
		place(ground, x, HEIGHT - 1, "bedrock")

	make_ponds()

	# trees and flowers (you can walk past them)
	var x = 3
	while x < WIDTH - 3:
		if abs(x - door_cell.x) <= 3:
			pass    # keep the spawn door clear
		elif is_empty(ground, Vector2i(x, SURFACE)):
			pass    # a pond
		elif randf() < 0.5:
			make_tree(x)
		else:
			place(decoration, x, SURFACE - 1, "flower")
		x += randi_range(6, 9)
	# grass plants in some of the free spots
	for gx in WIDTH:
		if is_empty(decoration, Vector2i(gx, SURFACE - 1)) and not is_empty(ground, Vector2i(gx, SURFACE)) and gx != door_cell.x and randf() < 0.35:
			place(decoration, gx, SURFACE - 1, "grass")
	place(decoration, door_cell.x, door_cell.y, "door")
	update_all_shapes()

# Two ponds, one on each side of the door, with stepped sides so you can climb out
func make_ponds():
	for left in [randi_range(8, door_cell.x - 18), randi_range(door_cell.x + 10, WIDTH - 18)]:
		var width = randi_range(5, 8)
		var depth = 2 if width < 6 else randi_range(2, 3)
		for row in depth:
			for x in range(left + row, left + width - row):
				ground.erase_cell(Vector2i(x, SURFACE + row))
				place(background, x, SURFACE + row, "dirt_background")
				place(decoration, x, SURFACE + row, "water")

func water_at(cell):
	var block = block_at(decoration, cell)
	if Items.WATERS.has(block):
		return block
	return "lava" if block_at(ground, cell) == "lava" else ""

func unlocked_environments():
	return Items.ENVIRONMENTS.duplicate() if TEST_FISHING else Skills.environments()

func update_all_shapes():
	for layer in [ground, decoration, background]:
		for cell in layer.get_used_cells():
			update_shape(layer, cell)

func make_tree(x):
	for y in range(SURFACE - 3, SURFACE):
		place(decoration, x, y, "tree_trunk")
	# canopy rows from top to bottom: 3, 5, 5, 3 blocks wide
	var widths = [1, 2, 2, 1]
	for row in 4:
		for dx in range(-widths[row], widths[row] + 1):
			place(decoration, x + dx, SURFACE - 7 + row, "leaves")

# Draws 16 versions of a block, one for each mix of connected sides
# (1 = up, 2 = down, 4 = left, 8 = right)
# The border stays on open sides. Everywhere else uses the seamless
# "_fill" picture if there is one, for example dirt_fill.png
func make_merge_shapes(texture, block):
	var original = read_image(texture)
	var fill = null
	var fill_path = "res://sprites/" + block + "_fill.png"
	if ResourceLoader.exists(fill_path):
		fill = read_image(load(fill_path))
	var top = null
	if block == "dirt":
		top = read_image(load("res://sprites/dirt_top.png"))
	var sheet = Image.create_empty(TILE * 16, TILE, false, Image.FORMAT_RGBA8)
	for shape in 16:
		for x in TILE:
			for y in TILE:
				var up = y < EDGE
				var down = y >= TILE - EDGE
				var left = x < EDGE
				var right = x >= TILE - EDGE
				var open_border = (up and not shape & 1) or (down and not shape & 2) \
					or (left and not shape & 4) or (right and not shape & 8)
				var color: Color
				if open_border:
					# slide inward along sides that are connected
					var from = Vector2i(x, y)
					if (up and shape & 1) or (down and shape & 2):
						from.y = 16
					if (left and shape & 4) or (right and shape & 8):
						from.x = 16
					color = original.get_pixelv(from)
				elif fill:
					color = fill.get_pixel(x, y)
				else:
					var from = Vector2i(clampi(x, EDGE, TILE - EDGE - 1), clampi(y, EDGE, TILE - EDGE - 1))
					color = original.get_pixelv(from) if up or down or left or right else original.get_pixel(x, y)
				# uncovered dirt: add only the green part of dirt_top.png
				if top and not shape & 1 and y < 16:
					var green = top.get_pixel(clampi(x, 2, TILE - 3), y)
					if green.a > 0 and green.g > green.r:
						color = green
				sheet.set_pixel(shape * TILE + x, y, color)
	return ImageTexture.create_from_image(sheet)

func read_image(texture):
	var image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image

# Picks the right version of a block based on its neighbours
func update_shape(layer, cell):
	var id = layer.get_cell_source_id(cell)
	if id == -1:
		return
	var block = BLOCKS[id]
	if block == "leaves":
		shape_leaf(cell)
		return
	if not MERGE.has(block):
		return
	var shape = 0
	var sides = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for i in 4:
		var other = layer.get_cell_source_id(cell + sides[i])
		if other != -1 and MERGE.get(BLOCKS[other]) == MERGE[block]:
			shape += 1 << i
	if block == "dirt" and (not is_empty(ground, cell + Vector2i.UP) or water_at(cell + Vector2i.UP) != ""):
		shape |= 1    # covered, so no grass on top
	layer.set_cell(cell, id, Vector2i(shape, 0))

func is_leaf(cell):
	return decoration.get_cell_source_id(cell) == BLOCKS.find("leaves")

# Rounds any corner of a leaf block that has no leaves beside it
func shape_leaf(cell):
	if not is_leaf(cell):
		return
	var up = is_leaf(cell + Vector2i.UP)
	var down = is_leaf(cell + Vector2i.DOWN)
	var left = is_leaf(cell + Vector2i.LEFT)
	var right = is_leaf(cell + Vector2i.RIGHT)
	var shape = 0
	if not up and not left:
		shape += 1
	if not up and not right:
		shape += 2
	if not down and not left:
		shape += 4
	if not down and not right:
		shape += 8
	decoration.set_cell(cell, BLOCKS.find("leaves"), Vector2i(shape, 0))

# Invisible wall so you cannot walk off the world
func add_wall(x):
	var wall = StaticBody2D.new()
	var shape = CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = Vector2(32, HEIGHT * TILE)
	wall.position = Vector2(x, HEIGHT * TILE / 2.0)
	wall.add_child(shape)
	add_child(wall)

func setup_player():
	$Player.position = spawn_point()
	var camera = $Player/Camera2D
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = WIDTH * TILE
	camera.limit_bottom = HEIGHT * TILE
	camera.reset_smoothing()

# ---------- BREAKING BLOCKS ----------

const HITS_TO_BREAK = 3
const PUNCH_DELAY = 0.25      # seconds between hits while holding
const REACH = 2               # how many blocks away you can hit
const HEAL_TIME = 4.0         # damage disappears after this

var gems:                      # stored in save.gd
	get:
		return Save.gems
var inventory:                 # item name -> how many you have
	get:
		return Save.inventory
var mouse_held = false
var instant_break = false      # staff power
var far_reach = false          # staff power
var click_punching = false     # player.gd reads this to animate
var damaged = {}
var cooldown = 0.0
var drops                      # items lying in the world (drops.gd)
var hud
var touch                      # on-screen buttons, only on touchscreens

# Pinch to zoom: two fingers on the world
const TAP_DELAY = 0.09         # a touch waits this long in case a second finger lands
var fingers = {}               # finger number -> screen position (world touches only)
var pinching = false           # stays true until every finger is lifted
var pending_tap = null         # {"point", "time"}

func _process(delta):
	update_pending_tap(delta)
	heal_blocks(delta)
	update_farm_ui()
	cooldown -= delta
	if $Player.is_dead:
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		mouse_held = false
	click_punching = mouse_held and hud.selected_item() == "punch"
	if fishing.busy() or hud.typing():
		if not hud.typing() and Input.is_action_just_pressed("punch"):
			punch_while_fishing()
		return
	# a new punch while standing in the door leaves (hold down to dig under it)
	if Input.is_action_just_pressed("punch") and at_door() \
			and not aiming_down():
		leave_world()
		return
	if cooldown > 0.0:
		return
	if Input.is_action_pressed("punch"):
		punch_facing()
		cooldown = max(cooldown, PUNCH_DELAY)
	elif mouse_held and pending_tap == null:
		use_selected(get_global_mouse_position())

# Clicks and touches that did NOT land on the hotbar or inventory
func _unhandled_input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		mouse_held = event.pressed and not pinching
		if mouse_held:
			if touch:
				queue_tap(get_global_mouse_position())
			else:
				tap_world(get_global_mouse_position())
	elif event is InputEventScreenTouch and event.pressed:
		if touch and touch.action_at(event.position) != "":
			return
		fingers[event.index] = event.position
		if fingers.size() >= 2 and Save.setting("pinch_zoom"):
			pinching = true
			pending_tap = null
			mouse_held = false
		# Android only turns the first finger into a mouse click. This handles the others
		elif event.index > 0 and not pinching:
			queue_tap(get_viewport().get_canvas_transform().affine_inverse() * event.position)

# Lifting and moving fingers, wherever they are
func _input(event):
	if event is InputEventScreenTouch and not event.pressed:
		fingers.erase(event.index)
		if fingers.is_empty():
			pinching = false
	elif event is InputEventScreenDrag and fingers.has(event.index):
		var before = finger_gap()
		fingers[event.index] = event.position
		if pinching and before > 10.0 and finger_gap() > 10.0:
			$Player.change_zoom(finger_gap() / before)

func _notification(what):
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		fingers.clear()
		pinching = false
		pending_tap = null

func finger_gap():
	if fingers.size() < 2:
		return 0.0
	var spots = fingers.values()
	return spots[0].distance_to(spots[1])

func queue_tap(point):
	pending_tap = {"point": point, "time": TAP_DELAY}

func update_pending_tap(delta):
	if pending_tap == null:
		return
	pending_tap.time -= delta
	if pending_tap.time <= 0.0:
		var point = pending_tap.point
		pending_tap = null
		tap_world(point)

func tap_world(point):
	if $Player.is_dead:
		return
	if hud.menu_open():    # a tap outside only closes the menu
		hud.close_menu()
		mouse_held = false
		return
	hud.close_popup()
	# while waiting, a tap with the Fist stops fishing
	if fishing.state == "wait" and hud.selected_item() == "punch":
		punch_while_fishing()
		return
	# Fist on the door while standing in it
	if hud.selected_item() == "punch" and at_door() and ground.local_to_map(point) == door_cell:
		leave_world()
		return
	if cooldown <= 0.0:
		use_selected(point)

# A punch stops fishing while waiting. During the minigame it does nothing
func punch_while_fishing():
	mouse_held = false      # this punch must not also hit a block
	if fishing.state == "wait":
		fishing.cancel("Fishing cancelled")
		cooldown = 0.5

func use_selected(point):
	if $Player.is_dead or fishing.busy():
		return
	var item = hud.selected_item()
	var cell = ground.local_to_map(point)
	if Items.is_bait(item):
		fishing.try_cast(cell)
		mouse_held = false
	elif item == "punch":
		punch(point)
	elif item == "wrench":
		if in_reach(cell) and weather.machines.has(cell):
			if not weather.pick_up(cell):
				hud.toast("You can't carry more of these")
			hud.refresh()
			mouse_held = false
	elif is_placeable(item) and can_place(item, cell):
		if item.ends_with("_seed"):
			plant(item, cell)
		elif item == "door_mover":
			move_door(cell)
		elif weather.WEATHERS.has(item):
			weather.add(cell, item)
			Sound.play("place")
			use_up(item)
			mouse_held = false
		elif Items.BOXES.has(item):
			boxes.place(cell, item)
			effects.fly_box(cell, item)
			Sound.play("place")
			use_up(item)
			mouse_held = false
		else:
			place_block(item, cell)
	cooldown = max(cooldown, PUNCH_DELAY)

# ---------- PLACING BLOCKS ----------

func layer_for(block):
	match Blocks.kind(block):
		"background":
			return background
		"decor", "liquid":    # you walk through these
			return decoration
	return ground

func in_reach(cell):
	var gap = (cell - ground.local_to_map($Player.position)).abs()
	var limit = WIDTH if far_reach else REACH
	return gap.x <= limit and gap.y <= limit

func is_empty(layer, cell):
	return layer.get_cell_source_id(cell) == -1

func is_placeable(item):
	return inventory.get(item, 0) > 0 and (BLOCKS.has(item) or item == "door_mover" or item.ends_with("_seed") or Items.BOXES.has(item) or weather.WEATHERS.has(item))

func can_place(item, cell):
	if not in_reach(cell):
		return false
	if cell.x < 0 or cell.x >= WIDTH or cell.y < 0 or cell.y >= HEIGHT - 2:
		return false
	var free = is_empty(ground, cell) and is_empty(decoration, cell) and not farm.trees.has(cell) and not boxes.placed.has(cell) and not weather.machines.has(cell)
	var floor_below = not is_empty(ground, cell + Vector2i.DOWN)
	if item.ends_with("_seed"):
		var id = item.trim_suffix("_seed")
		return farm.splice_result(cell, id) != "" or (free and floor_below and Blocks.farmable(id))
	if item == "door_mover":
		return free and floor_below and not is_hazard(block_at(ground, cell + Vector2i.DOWN))
	if Items.BOXES.has(item) or weather.WEATHERS.has(item):
		return free
	var layer = layer_for(item)
	if layer == background:
		return is_empty(background, cell) and is_empty(ground, cell)
	if not free:
		return false
	# never place a solid block on top of yourself
	return layer != ground or not $Player.body_rect().intersects(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)))

func place_block(block, cell):
	var layer = layer_for(block)
	place(layer, cell.x, cell.y, block)
	Sound.play("place")
	update_around(layer, cell)
	effects.fly_tile(layer, cell, block)
	use_up(block)

func update_around(layer, cell):
	Save.changed()
	update_shape(layer, cell)
	update_shape(ground, cell + Vector2i.DOWN)    # water above dirt hides its grass
	for side in SIDES:
		update_shape(layer, cell + side)

func use_up(item):
	Save.remove_item(item)
	hud.refresh()

func aiming_down():
	return Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) \
		or (touch != null and touch.held.has("touch_down"))

# Punches the nearest block in the direction you are facing
func punch_facing():
	var here = ground.local_to_map($Player.position)
	var direction = Vector2i.RIGHT
	if $Player/Sprite2D.flip_h:
		direction = Vector2i.LEFT
	if aiming_down():
		direction = Vector2i.DOWN

	for step in range(1, REACH + 1):
		var cell = here + direction * step
		if farm.trees.has(cell) or boxes.placed.has(cell) or weather.machines.has(cell) or ground.get_cell_source_id(cell) != -1 or decoration.get_cell_source_id(cell) != -1:
			punch(ground.map_to_local(cell))
			return
	punch(ground.map_to_local(here + direction))   # only background left

# Finds the front-most block where you clicked
func punch(point):
	var cell = ground.local_to_map(point)
	if not in_reach(cell):
		return
	if farm.trees.has(cell):
		if farm.growth(cell) >= 1.0:    # ripe: one punch
			var key = Vector3i(cell.x, cell.y, 0)
			if damaged.has(key):
				remove_damage(key)
			harvest_tree(cell)
		else:
			hit_block(null, cell, "")
		return
	if weather.machines.has(cell):
		weather.toggle(cell)
		effects.burst(cell, Color.GOLD, Effects.HIT_BITS)
		Sound.play("punch")
		mouse_held = false
		cooldown = 1.0
		return
	if boxes.placed.has(cell):
		hit_box(cell)
		return
	for layer in [ground, decoration, background]:
		var block = block_at(layer, cell)
		if block == "" or (Items.WATERS.has(block) and not TEST_FISHING):
			continue
		if block not in ["bedrock", "door"]:
			hit_block(layer, cell, block)
		return

func hit_block(layer, cell, block):
	var depth = layer.z_index if layer else 0    # no layer = a tree
	var key = Vector3i(cell.x, cell.y, depth)
	if not damaged.has(key):
		var mark = Sprite2D.new()     # the crack picture
		mark.position = ground.map_to_local(cell)
		mark.z_index = depth if layer else -2
		add_child(mark)
		damaged[key] = {"hits": 0, "timer": 0.0, "mark": mark}
	var info = damaged[key]
	info.hits += 1
	info.timer = HEAL_TIME
	if info.hits < (1 if instant_break else HITS_TO_BREAK):
		Sound.play("punch")
		info.mark.texture = load("res://sprites/crack_" + str(info.hits) + ".png")
		if layer:
			effects.bump_tile(layer, cell, info.mark)
			effects.burst(cell, effects.color_of(block), Effects.HIT_BITS)
		else:
			effects.bump_tree(cell, info.mark)
			effects.burst(cell, effects.color_of("leaves"), Effects.HIT_BITS)
	else:
		remove_damage(key)
		if layer == null:
			harvest_tree(cell)
		else:
			Sound.play("break")
			effects.stop(key)
			effects.burst(cell, effects.color_of(block), Effects.BREAK_BITS)
			layer.erase_cell(cell)
			update_around(layer, cell)
			if Items.WATERS.has(block):
				Save.add_item(block)     # test water comes back to you
				hud.refresh()
			else:
				roll_drops(block, cell)
				gain_xp("farming", Skills.block_xp(Blocks.info(block).get("rarity", 0)))

# A ready box gives its bait in one punch. A waiting box takes 3 hits to pick up
func hit_box(cell):
	if boxes.is_ready(cell):
		hud.toast(boxes.collect(cell))
		effects.bump_box(cell)
		effects.burst(cell, Color("b9803f"), Effects.HIT_BITS)
		hud.refresh()
		mouse_held = false
		cooldown = 1.0
		return
	var key = Vector3i(cell.x, cell.y, 1)
	if not damaged.has(key):
		var mark = Sprite2D.new()
		mark.position = ground.map_to_local(cell)
		add_child(mark)
		damaged[key] = {"hits": 0, "timer": 0.0, "mark": mark}
	var info = damaged[key]
	info.hits += 1
	info.timer = HEAL_TIME
	if info.hits < boxes.HITS_TO_PICK_UP:
		Sound.play("punch")
		info.mark.texture = load("res://sprites/crack_" + str(info.hits) + ".png")
		effects.bump_box(cell, info.mark)
		effects.burst(cell, Color("b9803f"), Effects.HIT_BITS)
	else:
		remove_damage(key)
		Sound.play("break")
		effects.stop(key)
		effects.burst(cell, Color("b9803f"), Effects.BREAK_BITS)
		if not boxes.pick_up(cell):
			hud.toast("You can't carry more of these")
		hud.refresh()
		mouse_held = false

func heal_blocks(delta):
	for key in damaged.keys():
		damaged[key].timer -= delta
		if damaged[key].timer <= 0.0:
			remove_damage(key)

func remove_damage(key):
	damaged[key].mark.queue_free()
	damaged.erase(key)

# Gems and seeds are rolled separately
func roll_drops(block, cell):
	var result = Balance.roll_break(Blocks.info(block))
	# gems never pile up: a tile that already has some gets no more
	if result.gems > 0 and not drops.has_currency(cell):
		drops.add(cell, "gem", result.gems, false, true)
	if result.seed:
		spawn_drop(block + "_seed", cell)

# ---------- ITEMS YOU CAN PICK UP ----------

const DROP_SIZE = 14.0         # width of a dropped item in pixels (a tile is 32)
const DROP_MINI_SIZE = 8.0     # the small picture on a dropped seed

func make_drops():
	drops = load("res://drops.gd").new()
	drops.world = self
	add_child(drops)

# Scales any picture to the same size on screen, whatever size the PNG is
func drop_picture(texture, size):
	var picture = Sprite2D.new()
	picture.texture = texture
	picture.scale = Vector2.ONE * (size / max(texture.get_width(), texture.get_height()))
	return picture

# Blocks and seeds from breaking and harvesting stay on that tile
func spawn_drop(item, cell, amount = 1):
	drops.add(cell, item, amount, false, true)

# The player throws items on the tile in front of them
func drop_item(item, amount):
	if $Player.is_dead or fishing.busy():
		return
	amount = min(amount, inventory.get(item, 0))
	if amount <= 0:
		return
	var here = ground.local_to_map($Player.position)
	var cell = here + (Vector2i.LEFT if $Player/Sprite2D.flip_h else Vector2i.RIGHT)
	if cell.x < 0 or cell.x >= WIDTH or not is_empty(ground, cell):
		cell = here     # facing a wall: drop at your feet
	var dropped = drops.add(cell, item, amount, true)
	if dropped == 0:
		hud.toast("That tile is full")
		return
	Save.remove_item(item, dropped)
	for slot in Save.equipped.keys():     # dropping your last one takes it off
		if Save.equipped[slot] == item and inventory.get(item, 0) == 0:
			Save.toggle_equip(slot, item)
	Sound.play("place")
	hud.refresh()

# TEMPORARY test items: fills your stacks up once, then never again
func give_test_items():
	var stacks = ["worm_bait", "water", "swamp_water", "frost_water", "abyss_water", "cloud_water",
		"dirt", "dirt_background", "stone", "lava", "grass", "flower", "tree_trunk", "leaves"]
	for env in Items.ENVIRONMENTS:
		stacks.append(env + "_bait")
	# seeds for every block that no splice makes, so all recipes can be tested
	for id in Blocks.base_blocks():
		stacks.append(id + "_seed")
	if TEST_ALL_BLOCKS:
		for id in BLOCKS:
			if Blocks.farmable(id):
				for item in [id, id + "_seed"]:
					if not stacks.has(item):
						stacks.append(item)
	for id in stacks:
		var missing = TEST_STACK - Save.inventory.get(id, 0)
		if missing > 0:
			Save.add_item(id, missing)
	for id in Items.RODS.keys() + ["door_mover", "basic_box", "pro_box", "test_wings",
			"weather_sunset", "weather_night"]:
		if Save.inventory.get(id, 0) == 0:
			Save.add_item(id)

func make_hud():
	if Save.kit < TEST_KIT:
		give_test_items()
		Save.kit = TEST_KIT
	hud = load("res://hud.gd").new()
	hud.world = self
	add_child(hud)
	if DisplayServer.is_touchscreen_available():
		touch = load("res://touch_controls.gd").new()
		touch.world = self
		add_child(touch)

func make_boxes_and_fishing():
	boxes = load("res://boxes.gd").new()
	boxes.world = self
	boxes.z_index = -2
	add_child(boxes)
	fishing = load("res://fishing.gd").new()
	fishing.world = self
	fishing.z_index = 6
	add_child(fishing)
	var reel = load("res://reel.gd").new()
	reel.world = self
	reel.fishing = fishing
	fishing.reel = reel
	add_child(reel)

# ---------- EFFECTS ----------

func make_effects():
	effects = Effects.new()
	effects.world = self
	add_child(effects)
	farm.effects = effects

# ---------- FARMING AND THE PLACING GRID ----------

func make_farm():
	farm = load("res://farming.gd").new()
	farm.z_index = -2
	add_child(farm)
	grid = Node2D.new()
	grid.z_index = 5
	grid.draw.connect(draw_grid)
	add_child(grid)

func plant(item, cell):
	var floor_below = not is_empty(ground, cell + Vector2i.DOWN)
	var free = is_empty(ground, cell) and is_empty(decoration, cell)
	var new_tree = not farm.trees.has(cell)
	if farm.try_plant(cell, item.trim_suffix("_seed"), free, floor_below):
		effects.fly_seed(cell, item.trim_suffix("_seed"), new_tree)
		Sound.play("place")
		use_up(item)

func harvest_tree(cell):
	effects.stop(Effects.key(cell, 0))
	effects.burst(cell, effects.color_of("leaves"), Effects.BREAK_BITS)
	Sound.play("break")
	Save.changed()
	if farm.growth(cell) >= 1.0:
		gain_xp("farming", Skills.HARVEST_XP)
	var result = farm.harvest(cell)
	if result.blocks > 0:
		spawn_drop(result.id, cell, result.blocks)
	if result.seed:
		spawn_drop(result.id + "_seed", cell)

func gain_xp(track, amount):
	var message = Skills.gain(track, amount)
	if message != "":
		hud.toast(message)

# Shows the card for the tree or tackle box you are standing at
func update_farm_ui():
	grid.queue_redraw()
	var here = ground.local_to_map($Player.position)
	for cell in [here, here + Vector2i.DOWN]:
		if boxes.placed.has(cell):
			var type = boxes.placed[cell].type
			var is_box_ready = boxes.is_ready(cell)
			var waited = 1.0 - (boxes.placed[cell].ready_at - boxes.now()) / Items.BOXES[type].seconds
			hud.show_card(cell, {"icon": type, "title": Items.title(type),
				"status": "Punch to collect!" if is_box_ready else "Ready in " + boxes.time_left(cell),
				"growth": 1.0 if is_box_ready else waited,
				"reward": "worm_bait" if type == "basic_box" else "normal_bait",
				"amount": "x%d" % Items.BOXES[type].amount})
			return
		if farm.trees.has(cell):
			var info = farm.info(cell)
			info.icon = info.id + "_seed"
			info.reward = info.id
			hud.show_card(cell, info)
			return
	hud.hide_card()

func draw_grid():
	var item = hud.selected_item()
	if not is_placeable(item) or $Player.is_dead:
		return
	var here = ground.local_to_map($Player.position)
	var mouse = ground.local_to_map(get_global_mouse_position())
	for dx in range(-REACH, REACH + 1):
		for dy in range(-REACH, REACH + 1):
			var cell = here + Vector2i(dx, dy)
			var box = Rect2(Vector2(cell * TILE), Vector2(TILE, TILE))
			var allowed = can_place(item, cell)
			if allowed:
				grid.draw_rect(box, Color(0.3, 1.0, 0.4, 0.2))
			grid.draw_rect(box, Color(1, 1, 1, 0.3), false, 1.0)
			if cell == mouse:
				grid.draw_rect(box, Color.GREEN if allowed else Color.RED, false, 2.0)

# ---------- SPAWN DOOR ----------

func spawn_point():
	return Vector2(door_cell * TILE) + Vector2(TILE, TILE) / 2.0

func move_door(cell):
	effects.stop(Effects.key(door_cell, decoration.z_index))
	decoration.erase_cell(door_cell)
	door_cell = cell
	place(decoration, cell.x, cell.y, "door")
	effects.fly_tile(decoration, cell, "door")
	Sound.play("place")
	use_up("door_mover")

func at_door():
	return ground.local_to_map($Player.position) == door_cell

func leave_world():
	if not Save.leave_world():
		hud.toast("Could not save, staying here")
		return
	set_process(false)
	set_process_unhandled_input(false)
	get_tree().change_scene_to_file.call_deferred("res://main_menu.tscn")

# ---------- SAVING ----------

# Everything about this world, in a form that can be written to a file
func world_data():
	var data = {"door": [door_cell.x, door_cell.y], "trees": [], "drops": drops.data(), "boxes": boxes.data(), "weather": weather.data()}
	var layers = {"ground": ground, "decoration": decoration, "background": background}
	for layer_name in layers:
		var tiles = []
		for cell in layers[layer_name].get_used_cells():
			tiles.append([cell.x, cell.y, block_at(layers[layer_name], cell)])
		data[layer_name] = tiles
	for cell in farm.trees:
		var tree = farm.trees[cell]
		data.trees.append({"x": cell.x, "y": cell.y, "id": tree.id,
			"start": tree.start, "spliced": tree.spliced, "grow": tree.grow})
	return data

func load_world(data):
	var layers = {"ground": ground, "decoration": decoration, "background": background}
	for layer_name in layers:
		for tile in data[layer_name]:
			place(layers[layer_name], int(tile[0]), int(tile[1]), Save.current_id(tile[2]))
	update_all_shapes()
	door_cell = Vector2i(int(data.door[0]), int(data.door[1]))
	for tree in data.trees:
		var id = Save.current_id(tree.id)
		if not Blocks.farmable(id):
			continue
		farm.trees[Vector2i(int(tree.x), int(tree.y))] = {
			"id": id, "start": tree.start, "spliced": tree.spliced,
			"grow": tree.get("grow", Blocks.info(id).grow)}
	boxes.load_data(data.get("boxes", []))
	drops.load_data(data.drops)
	weather.load_data(data.get("weather", []))

# ---------- BLOCK HELPERS ----------

# Stand-in picture: the block's color, shaped by its kind
func draw_block(image, id):
	var color = Color(Blocks.info(id).get("color", "#ff00ff"))
	match Blocks.kind(id):
		"platform":
			image.fill_rect(Rect2i(0, 0, 32, 8), color.darkened(0.4))
			image.fill_rect(Rect2i(0, 1, 32, 4), color)
		"decor":
			image.fill_rect(Rect2i(7, 7, 18, 25), color.darkened(0.4))
			image.fill_rect(Rect2i(9, 9, 14, 21), color)
		"background":
			image.fill(color.darkened(0.45))
			image.fill_rect(Rect2i(15, 0, 2, 32), color.darkened(0.6))
			image.fill_rect(Rect2i(0, 15, 32, 2), color.darkened(0.6))
		"liquid":
			image.fill(Color(color, 0.8))
		_:
			image.fill(color.darkened(0.4))
			image.fill_rect(Rect2i(2, 2, 28, 28), color)

func block_at(layer, cell):
	var id = layer.get_cell_source_id(cell)
	return "" if id == -1 else BLOCKS[id]

func is_hazard(block):
	return $Player.DAMAGE_BLOCKS.has(block) or $Player.DEADLY_BLOCKS.has(block)

# Uses the picture in res://sprites if there is one, otherwise draws a stand-in
func texture_for(item):
	var path = "res://sprites/" + item + ".png"
	if ResourceLoader.exists(path):
		return load(path)
	var drawn = Items.stand_in(item)
	if drawn:
		return drawn
	var image = Image.create_empty(TILE, TILE, false, Image.FORMAT_RGBA8)
	if item == "door":
		image.fill_rect(Rect2i(4, 0, 24, 32), Color("5a3418"))
		image.fill_rect(Rect2i(7, 3, 18, 29), Color("7b4fd6"))
	elif item == "door_mover":
		image.fill_rect(Rect2i(6, 4, 14, 24), Color("7b4fd6"))
		image.fill_rect(Rect2i(14, 14, 16, 5), Color.GOLD)
	else:
		draw_block(image, item)
	return ImageTexture.create_from_image(image)
