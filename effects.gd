extends Node2D
# Punch shake and zoom, particles, and the fly-in when you place something.
# Change the numbers below to tune how it feels.

const Blocks = preload("res://block_db.gd")

const BUMP_TIME = 0.18     # length of one punch wobble, in seconds
const ZOOM = 0.15          # 0.15 = grows 15% and back
const SHAKE = 2.0          # pixels side to side
const FLY_TIME = 0.18      # how long a placed block takes to arrive
const HIT_BITS = 6         # particles per hit
const BREAK_BITS = 16      # particles when it breaks
const PLACE_BITS = 5       # dust when a placed block lands

var world
var bumps = {}      # key -> a block that is wobbling
var flights = {}    # key -> a block on its way from the player

# Keys match the damage keys in world.gd: tiles use their layer's depth
static func key(cell, depth):
	return Vector3i(cell.x, cell.y, depth)

func color_of(id):
	return Color(Blocks.info(id).get("color", "#cccccc"))

# ---------- tiles ----------

# Alternative tile 1 is an invisible copy that still collides (made in world.gd)
func set_tile_hidden(layer, cell, hide_it):
	var id = layer.get_cell_source_id(cell)
	if id != -1:
		layer.set_cell(cell, id, layer.get_cell_atlas_coords(cell), 1 if hide_it else 0)

# The picture of the tile exactly as it looks now (merged edges, leaf shape)
func tile_texture(layer, cell):
	var source = layer.tile_set.get_source(layer.get_cell_source_id(cell))
	var picture = AtlasTexture.new()
	picture.atlas = source.texture
	picture.region = source.get_tile_texture_region(layer.get_cell_atlas_coords(cell))
	return picture

func make_sprite(texture, cell, depth):
	var sprite = Sprite2D.new()
	sprite.texture = texture
	sprite.position = world.ground.map_to_local(cell)
	sprite.z_index = depth
	add_child(sprite)
	return sprite

# ---------- punching ----------

func start_bump(id, cell, nodes, finish):
	bumps[id] = {"time": 0.0, "cell": cell, "nodes": nodes, "finish": finish}
	pose(bumps[id])

# A tile can't move by itself, so hide it and wobble a copy
func bump_tile(layer, cell, mark):
	var id = key(cell, layer.z_index)
	stop(id)
	var copy = make_sprite(tile_texture(layer, cell), cell, layer.z_index)
	set_tile_hidden(layer, cell, true)
	start_bump(id, cell, [copy, mark], func():
		copy.queue_free()
		set_tile_hidden(layer, cell, false))

func bump_box(cell, mark = null):
	var id = key(cell, 1)
	stop(id)
	start_bump(id, cell, [world.boxes.pictures[cell], mark], Callable())

# Trees are drawn by farming.gd, which asks tree_pose() how to draw them
func bump_tree(cell, mark):
	var id = key(cell, 0)
	stop(id)
	start_bump(id, cell, [mark], Callable())

func offset_at(time):
	if not Save.setting("wobble"):
		return Vector2.ZERO
	var t = time / BUMP_TIME
	return Vector2(sin(t * TAU * 3.0) * SHAKE * (1.0 - t), 0)

func zoom_at(time):
	if not Save.setting("wobble"):
		return 1.0
	return 1.0 + sin(time / BUMP_TIME * PI) * ZOOM

func tree_pose(cell):
	var id = key(cell, 0)
	if not bumps.has(id):
		return {"offset": Vector2.ZERO, "zoom": 1.0}
	return {"offset": offset_at(bumps[id].time), "zoom": zoom_at(bumps[id].time)}

func pose(bump):
	for node in bump.nodes:
		if is_instance_valid(node):     # crack marks can be gone already
			node.position = world.ground.map_to_local(bump.cell) + offset_at(bump.time)
			node.scale = Vector2.ONE * zoom_at(bump.time)

func end_bump(id):
	var bump = bumps[id]
	bumps.erase(id)
	bump.time = BUMP_TIME     # puts everything back in place
	pose(bump)
	if bump.finish.is_valid():
		bump.finish.call()

# Ends any effect on this spot. Call before removing what is there
func stop(id):
	if flights.has(id):
		land(id, false)
	if bumps.has(id):
		end_bump(id)

# ---------- particles ----------

func burst(cell, color, amount):
	if not Save.setting("particles"):
		return
	var bits = CPUParticles2D.new()
	bits.position = world.ground.map_to_local(cell)
	bits.z_index = 4
	bits.one_shot = true
	bits.explosiveness = 1.0
	bits.amount = amount
	bits.lifetime = 0.45
	bits.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	bits.emission_rect_extents = Vector2(10, 10)
	bits.direction = Vector2.UP
	bits.spread = 70.0
	bits.initial_velocity_min = 40.0
	bits.initial_velocity_max = 110.0
	bits.gravity = Vector2(0, 400)
	bits.scale_amount_min = 2.0
	bits.scale_amount_max = 4.0
	bits.color = color
	bits.finished.connect(bits.queue_free)
	add_child(bits)
	bits.emitting = true

# ---------- placing ----------

# A copy slides from the player to the spot, then the real thing appears
func fly(id, texture, cell, color, reveal, end_scale = 1.0):
	var ghost = make_sprite(texture, cell, 5)
	ghost.position = world.get_node("Player").position
	ghost.scale = Vector2.ONE * 0.3
	flights[id] = {"ghost": ghost, "time": 0.0, "from": ghost.position, "cell": cell,
		"color": color, "reveal": reveal, "scale": end_scale}

func fly_tile(layer, cell, block):
	var id = key(cell, layer.z_index)
	stop(id)
	var texture = tile_texture(layer, cell)
	set_tile_hidden(layer, cell, true)
	fly(id, texture, cell, color_of(block), set_tile_hidden.bind(layer, cell, false))

func fly_box(cell, type):
	var id = key(cell, 1)
	stop(id)
	var picture = world.boxes.pictures[cell]
	picture.visible = false
	fly(id, world.texture_for(type), cell, Color("b9803f"), picture.set_visible.bind(true))

# A new tree stays hidden until the seed lands. When splicing it stays visible
func fly_seed(cell, block, new_tree):
	var id = key(cell, 0)
	stop(id)
	if new_tree:
		world.farm.in_flight[cell] = true
	fly(id, load("res://sprites/seed.png"), cell, color_of(block),
		world.farm.show_tree.bind(cell), 0.75)

func land(id, dust = true):
	var flight = flights[id]
	flights.erase(id)
	flight.ghost.queue_free()
	flight.reveal.call()
	if dust:
		burst(flight.cell, flight.color, PLACE_BITS)

func _process(delta):
	for id in bumps.keys():
		bumps[id].time += delta
		if bumps[id].time >= BUMP_TIME:
			end_bump(id)
		else:
			pose(bumps[id])
	for id in flights.keys():
		var flight = flights[id]
		flight.time += delta
		var t = min(flight.time / FLY_TIME, 1.0)
		var smooth = 1.0 - pow(1.0 - t, 3.0)     # fast start, soft landing
		flight.ghost.position = flight.from.lerp(world.ground.map_to_local(flight.cell), smooth)
		flight.ghost.scale = Vector2.ONE * lerp(0.3, flight.scale, smooth)
		if t >= 1.0:
			land(id)
