extends ColorRect
# Full-screen Skills window: farming is a star of branches, fishing is a ring.
# Tap a skill to see it, then learn it from the card.

const Items = preload("res://items.gd")
const UI = preload("res://ui_style.gd")
const Skills = preload("res://skills.gd")

const NODE = 28.0
const RING_NODE = 22.0
const ROMAN = ["I", "II", "III", "IV", "V", "VI"]
# skill -> [first node, step to the next], measured from the center
const BRANCHES = {
	"seed_saver": [Vector2(48, 0), Vector2(34, 0)],
	"deep_pockets": [Vector2(-48, 0), Vector2(-34, 0)],
	"grow_time": [Vector2(-34, -30), Vector2(-28, -26)],
	"extra_harvest": [Vector2(34, -30), Vector2(28, -26)],
	"exp_boost": [Vector2(-34, 30), Vector2(-28, 26)],
}

var hud
var track = "farming"
var picked = {}              # {"skill", "level"} of the tapped node
var chart: Control           # lines and nodes
var card: PanelContainer
var header: HBoxContainer

func _ready():
	color = Color("10263f")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chart = Control.new()
	chart.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chart.draw.connect(draw_lines)
	add_child(chart)
	header = HBoxContainer.new()
	header.set_anchors_and_offsets_preset(PRESET_TOP_WIDE, PRESET_MODE_MINSIZE, 8)
	header.add_theme_constant_override("separation", 8)
	add_child(header)
	chart.resized.connect(rebuild)
	rebuild()

func middle():
	return Vector2(size.x / 2.0, size.y / 2.0 + 22)

func farming_skill(id):
	return Skills.FARMING[id].merged({"id": id})

# Every node on the chart: {"skill", "level", "at"}
func nodes():
	var out = []
	if track == "farming":
		for id in BRANCHES:
			var skill = farming_skill(id)
			for level in skill.max:
				out.append({"skill": skill, "level": level + 1,
					"at": middle() + BRANCHES[id][0] + BRANCHES[id][1] * level})
		return out
	for skill in Skills.fishing_list():
		for level in skill.max:
			out.append({"skill": skill, "level": level + 1})
	var spots = ring(out.size())
	for i in out.size():
		out[i].at = spots[i]
	return out

# Evenly spaced points around an oval, clockwise from just right of the top
func ring(count):
	var half = Vector2(min(size.x / 2.0 - 22, 290), size.y / 2.0 - 40)
	var points = []
	var lengths = [0.0]
	for i in 361:
		var angle = -PI / 2 + TAU * i / 360.0
		points.append(middle() + Vector2(cos(angle), sin(angle)) * half)
		if i > 0:
			lengths.append(lengths[i - 1] + points[i].distance_to(points[i - 1]))
	var out = []
	var step = 0
	for i in count:
		while lengths[step] < lengths[360] * (i + 0.5) / count:
			step += 1
		out.append(points[step])
	return out

func state(node):
	var rank = Skills.rank(node.skill.id)
	if rank >= node.level:
		return "learned"
	if rank == node.level - 1 and Skills.is_open(node.skill.id):
		return "open"
	return "locked"

func rebuild():
	for child in chart.get_children():
		child.queue_free()
	card = null
	for node in nodes():
		add_node(node)
	var player = hud.make_picture(Vector2.ZERO, Vector2(52, 52))
	player.texture = hud.sprite("character")
	player.position = middle() - player.size / 2
	player.visible = picked.is_empty() or track == "farming"
	chart.add_child(player)
	make_header()
	if not picked.is_empty():
		make_card()
	chart.queue_redraw()

func add_node(node):
	var side = NODE if track == "farming" else RING_NODE
	var status = state(node)
	var fill = {"learned": Color("2c6e3a"), "open": UI.BLUE, "locked": UI.DARK}[status]
	var edge = {"learned": UI.GREEN, "open": Color("7cc4ff"), "locked": UI.SLOT}[status]
	if not picked.is_empty() and picked.skill.id == node.skill.id and picked.level == node.level:
		edge = UI.YELLOW
	var button = Button.new()
	button.focus_mode = FOCUS_NONE
	button.position = node.at - Vector2(side, side) / 2
	button.size = Vector2(side, side)
	for style in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(style, UI.box(fill, edge, 6, 2))
	button.pressed.connect(pick.bind(node))
	chart.add_child(button)
	var picture = hud.make_picture(Vector2(3, 3), Vector2(side - 6, side - 6))
	picture.texture = icon(node.skill.id)
	picture.modulate.a = 0.4 if status == "locked" else 1.0
	button.add_child(picture)
	if node.skill.max > 1:
		var number = hud.make_label(ROMAN[node.level - 1], 8)
		number.position = Vector2(2, -2)
		button.add_child(number)

# sprites/skill_<name>.png replaces these (for example skill_bonus.png)
func icon(id):
	var kind = id if Skills.FARMING.has(id) else id.get_slice("_", 0)
	if ResourceLoader.exists("res://sprites/skill_" + kind + ".png"):
		return load("res://sprites/skill_" + kind + ".png")
	var env = id.get_slice("_", 1) if not Skills.FARMING.has(id) else ""
	match kind:
		"seed_saver": return hud.sprite("seed")
		"extra_harvest": return hud.sprite("dirt")
		"deep_pockets": return hud.sprite("basic_box")
		"grow_time": return sprout_icon()
		"exp_boost": return plus_icon()
		"bonus": return hud.sprite("gem")
		"water":
			for water in Items.WATER_ENV:
				if Items.WATER_ENV[water] == env:
					return hud.sprite(water)
		"large": return hud.sprite(Items.FISH[env][0])
	return hud.sprite(Items.FISH[env][2])      # huge: the rare fish

func plus_icon():
	var image = Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(6, 1, 4, 14), UI.YELLOW)
	image.fill_rect(Rect2i(1, 6, 14, 4), UI.YELLOW)
	return ImageTexture.create_from_image(image)

func sprout_icon():
	var image = Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(7, 6, 2, 8), UI.GREEN)
	image.fill_rect(Rect2i(2, 3, 5, 4), UI.GREEN)
	image.fill_rect(Rect2i(9, 3, 5, 4), UI.GREEN)
	image.fill_rect(Rect2i(3, 14, 10, 2), Color("8a5a32"))
	return ImageTexture.create_from_image(image)

func draw_lines():
	var last = {"at": middle(), "skill": {"id": ""}}
	for node in nodes():
		var from = last.at
		if track == "farming" and last.skill.id != node.skill.id:
			from = middle()
		var done = state(node) == "learned"
		chart.draw_line(from, node.at, Color("7cc4ff") if done else Color(1, 1, 1, 0.12), 2.0)
		last = node

func make_header():
	for child in header.get_children():
		header.remove_child(child)
		child.queue_free()
	header.add_child(hud.make_label("SKILLS", 22))
	for choice in ["farming", "fishing"]:
		var list = Skills.fishing_list() if choice == "fishing" \
			else Skills.FARMING.keys().map(farming_skill)
		var have = 0
		var total = 0
		for skill in list:
			have += Skills.rank(skill.id)
			total += skill.max
		var tab = hud.make_button("%s %d/%d" % [choice.to_upper(), have, total], switch.bind(choice))
		tab.add_theme_stylebox_override("normal",
			UI.box(UI.BLUE, UI.YELLOW) if choice == track else UI.box(UI.DARK))
		header.add_child(tab)
	var info = Skills.level_info(track)
	var spend = "XP to spend: %d" % Skills.spendable_xp() if track == "farming" \
		else "Points: %d" % Skills.fishing_points()
	var right = hud.make_label("%s\nLevel %d %s" % [spend, info.level, hud.xp_text(info)], 11)
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(right)
	var close = hud.make_button("X", hud.close_window)
	close.custom_minimum_size.x = 34
	close.add_theme_stylebox_override("normal", UI.box(Color("d9434f")))
	header.add_child(close)

func switch(choice):
	track = choice
	picked = {}
	rebuild()

func pick(node):
	picked = node
	rebuild.call_deferred()

func unpick():
	picked = {}
	rebuild.call_deferred()

# The card for the tapped skill: bottom right for farming, inside the ring for fishing
func make_card():
	var skill = picked.skill
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("1b1d3a")))
	chart.add_child(card)
	var list = VBoxContainer.new()
	card.add_child(list)
	var top = HBoxContainer.new()
	list.add_child(top)
	var picture = hud.make_picture(Vector2.ZERO, Vector2(28, 28))
	picture.texture = icon(skill.id)
	top.add_child(picture)
	var title = skill.name + (" " + ROMAN[picked.level - 1] if skill.max > 1 else "")
	var label = hud.make_label(title, 14)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(label)
	top.add_child(hud.make_button("X", unpick))
	var about = hud.make_label(skill.text + ".", 12)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(about)

	var status = state(picked)
	var text = "Learned"
	if status != "learned":
		var price = "%d XP" % Skills.FARMING_COSTS[picked.level - 1] if track == "farming" else "1 point"
		text = "Learn: " + price if status == "open" else "Locked: " + price
	var button = hud.make_button(text, learn)
	button.disabled = status != "open" or not Skills.can_afford(skill.id)
	list.add_child(button)

	card.custom_minimum_size.x = 210
	card.reset_size()
	place_card.call_deferred()

func place_card():
	if not is_instance_valid(card):
		return
	card.reset_size()
	if track == "farming":
		card.position = size - card.size - Vector2(8, 8)
	else:
		card.position = middle() - card.size / 2

func learn():
	if Skills.buy(picked.skill.id, picked.skill.max):
		hud.refresh()
		rebuild.call_deferred()
