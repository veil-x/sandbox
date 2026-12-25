extends Node2D
# Draws equipped items on the character. Child of the player's Sprite2D.
# Best art: sprites/wear/<id>.png, a 9-frame sheet the same size as character_sheet.png
# Without it, the item's icon is shown near the right body part.

const Items = preload("res://items.gd")

# back to front
const ORDER = ["back", "pants", "shoes", "body", "necklace", "mask", "head", "hand", "pet"]
# icon position and size as a part of one frame: x, y (from the center), width
const SPOTS = {"back": [-0.2, 0.05, 0.8], "pants": [0.0, 0.28, 0.35], "shoes": [0.0, 0.43, 0.35],
	"body": [0.0, 0.12, 0.4], "necklace": [0.0, 0.03, 0.22], "mask": [0.05, -0.13, 0.3],
	"head": [0.0, -0.36, 0.45], "hand": [0.3, 0.12, 0.45], "pet": [-0.6, 0.3, 0.4]}

var player
var layers = {}   # slot -> Sprite2D

func _ready():
	show_behind_parent = false
	for slot in ORDER:
		var sprite = Sprite2D.new()
		sprite.show_behind_parent = slot in ["back", "pet"]
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		get_parent().add_child.call_deferred(sprite)
		layers[slot] = sprite

func _process(_delta):
	var body = get_parent()
	var frame_size = Vector2(body.texture.get_width() / float(body.hframes), body.texture.get_height())
	for slot in ORDER:
		var sprite = layers[slot]
		var id = Save.equipped.get(slot, "")
		# the fishing picture has its own rod
		sprite.visible = id != "" and not (slot == "hand" and player.showing_fishing)
		if not sprite.visible:
			continue
		var path = "res://sprites/wear/" + id + (".png" if not player.showing_fishing else "_fishing.png")
		sprite.flip_h = body.flip_h
		if ResourceLoader.exists(path):
			sprite.texture = load(path)
			sprite.hframes = body.hframes
			sprite.frame = body.frame
			sprite.position = Vector2.ZERO
			sprite.scale = Vector2.ONE
		else:
			sprite.hframes = 1
			sprite.texture = player.get_parent().hud.sprite(id)
			var spot = SPOTS[slot]
			var side = -1.0 if body.flip_h else 1.0
			sprite.position = Vector2(spot[0] * side, spot[1]) * frame_size
			sprite.scale = Vector2.ONE * (spot[2] * frame_size.x / sprite.texture.get_width())
