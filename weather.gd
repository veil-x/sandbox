extends Node2D
# The sky behind every world, and the weather machines that change it

# One machine = one background. Add a line to add a weather.
# Optional art: sprites/bg_<id>.png, sprites/bg_default.png, sprites/<id>.png
const WEATHERS = {
	"weather_sunset": {"top": "5b3a8e", "bottom": "ffa45c", "hills": "6b3f5e", "dots": "ffd9a0"},
	"weather_night": {"top": "070b24", "bottom": "24386b", "hills": "101a30", "dots": "ffffff"},
}
const DEFAULT = {"top": "4a98e0", "bottom": "bfe6ff", "hills": "6fae6a", "dots": "ffffff"}
var world
var machines = {}   # cell -> id
var pictures = {}
var active = null   # cell of the machine that is on
var sky: Control

func _ready():
	var layer = CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	sky = Control.new()
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.draw.connect(draw_sky)
	sky.resized.connect(sky.queue_redraw)
	layer.add_child(sky)
	Save.settings_changed.connect(sky.queue_redraw)

func draw_sky():
	var id = "default" if active == null else machines[active]
	var area = sky.size
	var path = "res://sprites/bg_" + id + ".png"
	if ResourceLoader.exists(path):
		sky.draw_texture_rect(load(path), Rect2(Vector2.ZERO, area), false)
		return
	var look = WEATHERS.get(id, DEFAULT)
	var top = Color(look.top)
	var bottom = Color(look.bottom)
	sky.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(area.x, 0), area, Vector2(0, area.y)]),
		PackedColorArray([top, top, bottom, bottom]))
	for i in (24 if Save.setting("sky_details") else 0):    # clouds by day, stars at night
		var at = Vector2(fmod(i * 197.0, area.x), fmod(i * 83.0, area.y * 0.45))
		if id == "weather_night":
			sky.draw_circle(at, 1.5, Color(look.dots))
		elif i % 4 == 0:
			for puff in 3:
				sky.draw_circle(at + Vector2(puff * 18, -8 if puff == 1 else 0), 16, Color(Color(look.dots), 0.6))
	for i in 6:
		sky.draw_circle(Vector2(area.x * i / 5.0, area.y * 1.15), area.y * (0.4 if i % 2 else 0.5), Color(look.hills))

func add(cell, id):
	machines[cell] = id
	var picture = Sprite2D.new()
	picture.position = world.ground.map_to_local(cell)
	picture.texture = world.texture_for(id)
	add_child(picture)
	pictures[cell] = picture
	Save.changed()

# Punching: on if it was off, off if it was on. Only one is on at a time
func toggle(cell):
	active = null if active == cell else cell
	sky.queue_redraw()
	Save.changed()

# Wrench: put it back in the inventory
func pick_up(cell):
	if Save.add_item(machines[cell]) == 0:
		return false
	if active == cell:
		active = null
		sky.queue_redraw()
	pictures[cell].queue_free()
	pictures.erase(cell)
	machines.erase(cell)
	return true

func data():
	return machines.keys().map(func(c): return [c.x, c.y, machines[c], c == active])

func load_data(list):
	for m in list:
		if WEATHERS.has(m[2]):
			var cell = Vector2i(int(m[0]), int(m[1]))
			add(cell, m[2])
			if m[3]:
				toggle(cell)
