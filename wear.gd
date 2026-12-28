extends Node2D
# Dresses a character. A child of a body Sprite2D (yours and other players').
# Real art: sprites/char/<item id>.png, 12 frames of 96x96, same layout as base_body.png.
# It follows every frame exactly. Items without a sheet (hats, masks, necklaces,
# wings, pets) show their icon at a fixed point on the character.

const Items = preload("res://items.gd")

# back to front
const ORDER = ["back", "pet", "pants", "shoes", "body", "jacket", "necklace", "mask", "hair", "head"]
const DEFAULT_HAIR = "hair_messy_brown"    # worn when no hair item is equipped

# Points are art pixels from the middle of the 96x96 frame, facing right
const HANDS = [Vector2(-11, 30), Vector2(-11, 31), Vector2(-14, 27), Vector2(-11, 29),
	Vector2(8, 27), Vector2(-11, 29), Vector2(-14, 24), Vector2(-17, 9),
	Vector2(7, 28), Vector2(-17, 9), Vector2(8, 22), Vector2(10, 18)]
# How far the head moves in each frame (up and down)
const HEAD_Y = [0, 1, 0, 0, 0, 0, -3, 0, 0, -3, 0, 0]
# Where a held rod points, from the hand
const REACH = {4: Vector2(23, -13), 7: Vector2(-14, -22), 8: Vector2(27, -19),
	10: Vector2(22, -25), 11: Vector2(19, -33)}
const CARRY = Vector2(-20, -23)
# Icon items: [x, y, scale]
const SPOTS = {"head": [0.0, -12.0, 1.3], "mask": [4.0, 7.0, 0.85], "necklace": [2.0, 22.0, 0.6],
	"back": [-11.0, 20.0, 1.4], "pet": [0.0, 0.0, 1.0]}

var player           # only your own character
var outfit = null    # other players: set by net.gd. null = your own equipment
var layers = {}
var held             # the rod
var pet_at = null

static var pictures = {}

static func tip_point(frame):
	return HANDS[frame] + REACH.get(frame, CARRY)

static func picture(id):
	if not pictures.has(id):
		pictures[id] = Save.world.texture_for(id)
	return pictures[id]

func _ready():
	for slot in ORDER:
		var sprite = Sprite2D.new()
		sprite.show_behind_parent = slot in ["back", "pet"]
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		get_parent().add_child.call_deferred(sprite)
		layers[slot] = sprite
	held = Node2D.new()
	held.draw.connect(draw_held)
	get_parent().add_child.call_deferred(held)

func worn():
	return Save.equipped if outfit == null else outfit

func _process(delta):
	var body = get_parent()
	if Save.world == null or body.texture == null:
		return
	var frame = body.frame
	var side = -1.0 if body.flip_h else 1.0
	var time = Time.get_ticks_msec() / 1000.0
	for slot in ORDER:
		var sprite = layers[slot]
		var id = str(worn().get(slot, ""))
		if slot == "hair" and id == "":
			id = DEFAULT_HAIR
		sprite.visible = id != ""
		if not sprite.visible:
			continue
		sprite.flip_h = body.flip_h
		sprite.scale = Vector2.ONE
		sprite.position = Vector2.ZERO
		sprite.frame = 0
		var path = "res://sprites/char/" + id + ".png"
		if ResourceLoader.exists(path):
			sprite.texture = load(path)
			sprite.hframes = body.hframes
			sprite.frame = frame
			continue
		if not SPOTS.has(slot):     # clothing without art yet
			sprite.visible = false
			continue
		sprite.hframes = 1
		sprite.texture = picture(id)
		var spot = SPOTS[slot]
		sprite.scale = Vector2.ONE * spot[2] * 32.0 / sprite.texture.get_width()
		if slot == "pet":
			follow(sprite, body, side, delta, time)
			continue
		var lift = HEAD_Y[frame] if slot in ["head", "mask", "necklace"] else 0
		sprite.position = Vector2(spot[0] * side, spot[1] + lift)
		if slot == "back" and Items.WINGS.has(id):
			var flap = absf(sin(time * (14.0 if frame in [6, 9] else 3.0)))
			sprite.scale.x *= 1.0 - 0.35 * flap
	held.queue_redraw()

# Stand-in rod, coloured per rod, until each has its own picture
func draw_held():
	var id = str(worn().get("hand", ""))
	if not Items.RODS.has(id):
		return
	var body = get_parent()
	var side = Vector2(-1 if body.flip_h else 1, 1)
	var hand = HANDS[body.frame]
	var reach = REACH.get(body.frame, CARRY)
	var from = (hand - reach * 0.12) * side
	var tip = (hand + reach) * side
	held.draw_line(from, tip, Color("3e2012"), 4.0)
	held.draw_line(from, tip, Color(Items.RODS[id].color), 2.0)

# The pet floats behind you and catches up smoothly
func follow(sprite, body, side, delta, time):
	var goal = body.global_position + Vector2(-26 * side, 44.0 * body.global_scale.y - 9)
	if pet_at == null or pet_at.distance_to(goal) > 96.0:
		pet_at = goal
	pet_at = pet_at.lerp(goal, minf(delta * 6.0, 1.0))
	sprite.position = body.to_local(pet_at + Vector2(0, sin(time * 4.0) * 3.0))
