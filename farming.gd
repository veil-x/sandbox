extends Node2D
class_name Farming

const Skills = preload("res://skills.gd")
const Blocks = preload("res://block_db.gd")
const Balance = preload("res://balance.gd")

const TILE = 32
const SPLICE_SEED_CHANCE = 0.5    # from destroying a growing spliced tree
# Grow times, yields and recipes are in blocks.json

var trees = {}   # cell -> tree
var effects      # filled in by world.gd
var in_flight = {}  # trees whose seed is still flying in

func show_tree(cell):
	in_flight.erase(cell)

func now():
	return Time.get_unix_time_from_system()

# Seconds a tree planted right now would take (Grow Time skill included)
func grow_time(id):
	return float(Blocks.info(id).grow) * (1.0 - Skills.bonus("grow_time"))

# "2d 03h", "1h 05m", "4m 10s" or "30s"
func clock(seconds):
	if seconds >= 86400:
		return "%dd %02dh" % [seconds / 86400, seconds % 86400 / 3600]
	if seconds >= 3600:
		return "%dh %02dm" % [seconds / 3600, seconds % 3600 / 60]
	if seconds >= 60:
		return "%dm %02ds" % [seconds / 60, seconds % 60]
	return "%ds" % seconds

func growth(cell):
	var tree = trees[cell]
	return clamp((now() - tree.start) / tree.grow, 0.0, 1.0)

# Grow time is fixed when the seed goes in, so learning the skill later doesn't change it
func new_tree(id, spliced):
	return {"id": id, "start": now(), "spliced": spliced, "grow": grow_time(id)}

# Plants or splices. Returns true if the seed was used up
func try_plant(cell, id, free, floor_below):
	if not Blocks.farmable(id):
		return false
	if not trees.has(cell):
		if not (free and floor_below):
			return false
		trees[cell] = new_tree(id, false)
		return true
	var result = splice_result(cell, id)
	if result == "":
		return false
	trees[cell] = new_tree(result, true)
	return true

# What this seed would turn the tree into ("" if it can't be spliced)
func splice_result(cell, id):
	if not trees.has(cell) or trees[cell].spliced or growth(cell) >= 1.0:
		return ""
	return Blocks.splice(trees[cell].id, id)

# What the tree card shows
func info(cell):
	var id = trees[cell].id
	var grown = growth(cell)
	var status = "Ready to harvest!"
	if grown < 1.0:
		status = "Ready in " + clock(int(ceil(trees[cell].grow * (1.0 - grown))))
	return {"id": id, "title": Blocks.info(id).name + " Tree", "status": status, "growth": grown,
		"amount": "x%d-%d" % [Blocks.info(id)["yield"][0], Blocks.info(id)["yield"][1]]}

# Removes the tree and says what it gives
func harvest(cell):
	var ripe = growth(cell) >= 1.0
	var result = {"id": trees[cell].id, "blocks": 0, "seed": false}
	if ripe:
		var rolled = Balance.roll_harvest(Blocks.info(result.id),
			Skills.bonus("seed_saver"), Skills.bonus("extra_harvest"))
		result.blocks = rolled.blocks
		result.seed = rolled.seed
	elif trees[cell].spliced:
		result.seed = randf() < SPLICE_SEED_CHANCE
	else:
		result.seed = true    # a single planted seed always comes back
	trees.erase(cell)
	return result

func _process(_delta):
	queue_redraw()

func _draw():
	for cell in trees:
		if in_flight.has(cell):
			continue
		var p = max(growth(cell), 0.15)
		var base = Vector2(cell.x * TILE + TILE / 2.0, (cell.y + 1) * TILE)
		var top = base - Vector2(0, 22 * p)
		var color = Color.GOLD if p >= 1.0 else Color.GREEN
		var pose = effects.tree_pose(cell)     # punch wobble, around the trunk's base
		draw_set_transform(base * (1.0 - pose.zoom) + pose.offset, 0.0, Vector2.ONE * pose.zoom)
		draw_rect(Rect2(base.x - 2, top.y, 4, 22 * p), Color.SADDLE_BROWN)
		draw_circle(top, 3 + 7 * p, color)
	draw_set_transform(Vector2.ZERO)
