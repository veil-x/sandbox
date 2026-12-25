extends Node2D
# Placed tackle boxes. Timers are clock times, so they run while the game is closed.

const Items = preload("res://items.gd")
const HITS_TO_PICK_UP = 3

var world
var placed = {}      # cell -> {"type", "ready_at"}
var pictures = {}    # cell -> Sprite2D

func now():
	return Time.get_unix_time_from_system()

func is_ready(cell):
	return now() >= placed[cell].ready_at

func add(cell, type, ready_at):
	placed[cell] = {"type": type, "ready_at": ready_at}
	var picture = Sprite2D.new()
	picture.position = world.ground.map_to_local(cell)
	add_child(picture)
	pictures[cell] = picture

# Every placed box is new: its timer starts from the beginning
func place(cell, type):
	add(cell, type, now() + Items.BOXES[type].seconds)

func pick_up(cell):
	if Save.add_item(placed[cell].type) == 0:
		return false
	pictures[cell].queue_free()
	pictures.erase(cell)
	placed.erase(cell)
	return true

# Drops the harvest on the box's tile and starts the timer again
# (it drops even if your bag is full, so a box can always be harvested and moved)
func collect(cell):
	var box = placed[cell]
	var info = Items.BOXES[box.type]
	var got = {}
	for i in info.amount:
		var bait = "worm_bait"
		if box.type == "pro_box":
			bait = world.unlocked_environments().pick_random() + "_bait"
		got[bait] = got.get(bait, 0) + 1
	for bait in got:
		if world.drops.room(cell, bait) < got[bait]:
			return "This tile is full. Pick some items up first"
	var parts = []
	for bait in got:
		world.spawn_drop(bait, cell, got[bait])
		parts.append("%d %s" % [got[bait], Items.title(bait)])
	box.ready_at = now() + info.seconds
	Save.changed()
	return "Dropped " + ", ".join(parts)

func time_left(cell):
	var seconds = int(ceil(max(placed[cell].ready_at - now(), 0)))
	if seconds >= 3600:
		return "%dh %02dm" % [seconds / 3600, seconds % 3600 / 60]
	return "%dm %02ds" % [seconds / 60, seconds % 60]

func _process(_delta):
	for cell in placed:
		var id = placed[cell].type + ("_open" if is_ready(cell) else "")
		if pictures[cell].get_meta("id", "") != id:
			pictures[cell].texture = world.texture_for(id)
			pictures[cell].set_meta("id", id)

func data():
	var list = []
	for cell in placed:
		list.append({"x": cell.x, "y": cell.y, "type": placed[cell].type, "ready_at": placed[cell].ready_at})
	return list

func load_data(list):
	for box in list:
		add(Vector2i(int(box.x), int(box.y)), box.type, box.ready_at)
