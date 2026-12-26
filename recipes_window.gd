extends ColorRect
# Full-screen Recipe Book: item grid on the left, the picked item on the right.

const Items = preload("res://items.gd")
const UI = preload("res://ui_style.gd")
const Blocks = preload("res://block_db.gd")

const SLOT = 44
# name shown -> block kinds in it (an empty list means everything)
const CATEGORIES = [["All items", []], ["Blocks", ["solid", "platform"]],
	["Backgrounds", ["background"]], ["Props", ["decor"]], ["Liquids", ["liquid"]]]
const KINDS = {"solid": "Block", "platform": "Platform", "background": "Background",
	"decor": "Prop", "liquid": "Liquid"}

var hud
var search: LineEdit
var sort: OptionButton
var category: OptionButton
var grid: GridContainer
var view: ScrollContainer
var detail: VBoxContainer
var detail_view: ScrollContainer
var empty: Label
var slots = {}               # block id -> its button
var picked = ""
var made_from = {}           # result -> [[a, b], ...]
var used_in = {}             # ingredient -> [result, ...]

func _ready():
	color = Color("10263f")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for pair in Blocks.recipes():
		var parts = pair.split("+")
		var result = Blocks.recipes()[pair]
		made_from.get_or_add(result, []).append([parts[0], parts[1]])
		for part in [parts[0], parts[1]]:
			if not used_in.get_or_add(part, []).has(result):
				used_in[part].append(result)

	var page = VBoxContainer.new()
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
	add_child(page)

	var top = HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	page.add_child(top)
	top.add_child(hud.make_label("Recipes", 20))
	search = LineEdit.new()
	search.placeholder_text = "Search items..."
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	search.text_changed.connect(func(_text): filter())
	top.add_child(search)
	sort = dropdown(top, ["A - Z", "Rarity"])
	sort.item_selected.connect(func(_i): arrange())
	var names = CATEGORIES.map(func(c): return "%s (%d)" % [c[0],
		Blocks.ids().filter(func(id): return Blocks.farmable(id) and in_category(id, c)).size()])
	category = dropdown(top, names)
	category.item_selected.connect(func(_i): filter())
	var close = hud.make_button("X", hud.close_window)
	close.custom_minimum_size.x = 34
	close.add_theme_stylebox_override("normal", UI.box(Color("d9434f")))
	top.add_child(close)

	var body = HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	page.add_child(body)
	view = scroller(body)
	view.size_flags_horizontal = SIZE_EXPAND_FILL
	view.resized.connect(fit_columns)
	var holder = VBoxContainer.new()
	holder.size_flags_horizontal = SIZE_EXPAND_FILL
	view.add_child(holder)
	empty = hud.make_label("Nothing found.", 13)
	holder.add_child(empty)
	grid = GridContainer.new()
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	holder.add_child(grid)

	var side = PanelContainer.new()
	side.custom_minimum_size.x = 240
	body.add_child(side)
	detail_view = scroller(side)
	detail = VBoxContainer.new()
	detail.size_flags_horizontal = SIZE_EXPAND_FILL
	detail_view.add_child(detail)

	for id in Blocks.ids():
		if Blocks.farmable(id):
			slots[id] = make_slot(id)
			grid.add_child(slots[id])
	arrange()
	filter()
	show_detail()

func scroller(parent):
	var box = ScrollContainer.new()
	box.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(box)
	return box

func dropdown(parent, names):
	var button = OptionButton.new()
	button.focus_mode = FOCUS_NONE
	for text in names:
		button.add_item(text)
	button.get_popup().max_size = Vector2i(400, 300)
	parent.add_child(button)
	return button

func rarity(id):
	return int(Blocks.info(id).get("rarity", 0))

func rarity_color(id):
	for band in [[50, "ffb02e"], [20, "b06bff"], [10, "4aa3ff"], [4, "5ee06a"]]:
		if rarity(id) >= band[0]:
			return Color(band[1])
	return Color("9aa7b8")

func make_slot(id):
	var button = Button.new()
	button.custom_minimum_size = Vector2(SLOT, SLOT)
	button.focus_mode = FOCUS_NONE
	button.mouse_filter = MOUSE_FILTER_PASS     # lets a finger drag scroll the grid
	style_slot(button, id, false)
	button.pressed.connect(pick.bind(id))
	var picture = hud.make_picture(Vector2(7, 5), Vector2(30, 30))
	picture.texture = hud.sprite(id)
	button.add_child(picture)
	var bar = ColorRect.new()
	bar.color = rarity_color(id)
	bar.position = Vector2(8, SLOT - 6)
	bar.size = Vector2(SLOT - 16, 2)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(bar)
	if made_from.has(id):            # green dot: you can splice it
		var dot = ColorRect.new()
		dot.color = UI.GREEN
		dot.position = Vector2(SLOT - 9, 4)
		dot.size = Vector2(5, 5)
		dot.mouse_filter = MOUSE_FILTER_IGNORE
		button.add_child(dot)
	return button

func style_slot(button, id, on):
	var style = UI.box(UI.SLOT, UI.YELLOW if on else UI.BORDER, 8, 2)
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, style)

func fit_columns():
	grid.columns = max(1, int((view.size.x - 8) / (SLOT + 4)))

func in_category(id, entry):
	return entry[1].is_empty() or entry[1].has(Blocks.kind(id))

func filter():
	var text = search.text.strip_edges().to_lower()
	var entry = CATEGORIES[category.selected]
	var shown = 0
	for id in slots:
		slots[id].visible = in_category(id, entry) and (text == "" or Items.title(id).to_lower().contains(text))
		shown += 1 if slots[id].visible else 0
	empty.visible = shown == 0
	view.scroll_vertical = 0

func arrange():
	var ids = slots.keys()
	ids.sort_custom(func(a, b):
		if sort.selected == 1 and rarity(a) != rarity(b):
			return rarity(a) < rarity(b)
		return Items.title(a).naturalnocasecmp_to(Items.title(b)) < 0)
	for i in ids.size():
		grid.move_child(slots[ids[i]], i)
	view.scroll_vertical = 0

func pick(id):
	if slots.has(picked):
		style_slot(slots[picked], picked, false)
	picked = id
	if slots.has(id):
		style_slot(slots[id], id, true)
	show_detail.call_deferred()

func text_line(text, size = 12):
	var label = hud.make_label(text, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(label)
	return label

# A tappable item: jumps to it
func link(parent, id):
	var button = hud.make_button(Items.title(id), pick.bind(id))
	button.icon = hud.sprite(id)
	button.expand_icon = true
	button.mouse_filter = MOUSE_FILTER_PASS
	button.add_theme_font_size_override("font_size", 12)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.clip_text = true
	parent.add_child(button)

func show_detail():
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	detail_view.scroll_vertical = 0
	if picked == "":
		text_line("Tap an item to see how to make it.\n\nA green dot means it comes from splicing.", 13)
		return
	var info = Blocks.info(picked)
	var head = HBoxContainer.new()
	detail.add_child(head)
	var picture = hud.make_picture(Vector2.ZERO, Vector2(48, 48))
	picture.texture = hud.sprite(picked)
	head.add_child(picture)
	var name = hud.make_label(Items.title(picked), 16)
	name.size_flags_horizontal = SIZE_EXPAND_FILL
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(name)
	var facts = "%s  -  Rarity %d" % [KINDS.get(info.kind, info.kind.capitalize()), rarity(picked)]
	if info.has("grow"):
		facts += "\nGrows in " + duration(int(info.grow))
	text_line(facts).add_theme_color_override("font_color", rarity_color(picked))

	text_line("HOW TO MAKE", 10)
	if not made_from.has(picked):
		text_line("Not made by splicing.")
	for recipe in made_from.get(picked, []):
		text_line("Splice these two seeds:")
		for part in recipe:
			link(detail, part)
	if used_in.has(picked):
		text_line("USED IN", 10)
		for result in used_in[picked]:
			link(detail, result)

func duration(seconds):
	var parts = []
	for unit in [[86400, "d"], [3600, "h"], [60, "m"], [1, "s"]]:
		if seconds >= unit[0] and parts.size() < 2:
			parts.append("%d%s" % [seconds / unit[0], unit[1]])
			seconds %= unit[0]
	return " ".join(parts)
