extends Node2D
# The name above a head. Staff get an "@" title with their own colors and effect.
# Change how a rank looks in STYLES. Numbers match the ranks in social.gd and staff.gd.

const SIZE = 20
const STYLES = {
	0: {"color": "ffffff", "shade": "ffffff", "edge": "101010", "effect": ""},
	1: {"color": "4fd8ff", "shade": "2f8fe0", "edge": "06233f", "effect": "pulse"},     # moderator
	2: {"color": "d9a0ff", "shade": "9b4fe0", "edge": "260a40", "effect": "wave"},      # admin
	3: {"color": "ffe36b", "shade": "ff9a1f", "edge": "4a1d00", "effect": "shine"},     # developer
}

static var _font: FontVariation

var text = ""          # the name without "@"
var rank = 0

static func style(of_rank):
	return STYLES.get(of_rank, STYLES[0])

static func shown(name, of_rank):
	return ("@" if of_rank > 0 else "") + name

static func font():
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 0.8     # thicker letters
	return _font

func setup(name, of_rank):
	if name == text and of_rank == rank:
		return
	text = name
	rank = of_rank
	set_process(style(rank).effect != "")
	queue_redraw()

func _ready():
	set_process(style(rank).effect != "")

func _process(_delta):
	queue_redraw()

func _draw():
	var look = style(rank)
	var word = shown(text, rank)
	var face = font() if rank > 0 else ThemeDB.fallback_font
	var width = face.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	var start = Vector2(-width / 2.0, 21)
	var edge = Color(look.edge)
	var time = Time.get_ticks_msec() / 1000.0
	if rank == 0:
		draw_string_outline(face, start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 6, edge)
		draw_string(face, start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE)
		return
	if look.effect == "pulse":      # soft glow that breathes
		var glow = Color(look.color, 0.2 + 0.2 * sin(time * 3.0))
		draw_string_outline(face, start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 14, glow)
	draw_string_outline(face, start + Vector2(2, 3), word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 8, Color(0, 0, 0, 0.55))
	draw_string_outline(face, start, word, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, 8, edge)
	var x = start.x
	for i in word.length():
		var letter = word[i]
		var lift = sin(time * 4.0 - i * 0.6) * 2.0 if look.effect == "wave" else 0.0
		var at = Vector2(x, start.y + lift)
		var color = Color(look.color).lerp(Color(look.shade), float(i) / maxi(word.length() - 1, 1))
		if look.effect == "shine":      # a bright band sweeps across
			var band = fmod(time * 12.0, word.length() + 14.0) - 3.0
			color = color.lerp(Color.WHITE, clampf(1.0 - absf(i - band) / 2.0, 0.0, 1.0))
		# highlight: a pale copy peeks out above each letter
		draw_string(face, at + Vector2(0, -1.5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, color.lightened(0.75))
		draw_string(face, at + Vector2(0, 0.5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE, color)
		x += face.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x
	if look.effect == "shine":          # two twinkles for the developer
		for i in 2:
			var size = maxf(sin(time * 3.0 + i * PI), 0.0) * 4.0
			var at = Vector2(start.x - 8 if i == 0 else -start.x + 8, 8.0 + i * 8.0)
			draw_line(at - Vector2(size, 0), at + Vector2(size, 0), Color.WHITE, 2.0)
			draw_line(at - Vector2(0, size), at + Vector2(0, size), Color.WHITE, 2.0)
